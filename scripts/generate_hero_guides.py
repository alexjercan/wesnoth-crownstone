#!/usr/bin/env python3
"""Check data/hero-guides.json and generate the AI guide table and the handbook Guides section.

Outputs:
- lua/hero_guides.lua: conditions, guide-pick trees, skill orders and item steps for the hero AI.
- clanker/game-design.html: the <section id="guides"> block.

Run with --check to fail when an output is out of date.
"""

import argparse
import html
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GUIDES = ROOT / "data/hero-guides.json"
REWORK = ROOT / "data/hero-rework.json"
CATALOG = ROOT / "lua/shop_catalog.lua"
LUA_OUT = ROOT / "lua/hero_guides.lua"
HANDBOOK = ROOT / "clanker/game-design.html"
PREFIX = "cp254-"
SLOTS = 3
PICKS = 21
OPS = {">=", "<=", ">", "<", "=="}
LANE_ACTIONS = {"stay", "defend_base", "defend_other", "group_push"}


class GuideError(ValueError):
    pass


def fail(message):
    raise GuideError(message)


# ---------------------------------------------------------------- catalog

def load_catalog():
    """Item slug -> {name, price, ingredients: {slug: count}} from lua/shop_catalog.lua."""
    text = CATALOG.read_text(encoding="utf-8")
    items = {}
    for match in re.finditer(r'\bitem\("([a-z-]+)", "([^"]+)", "\w+", (\d+),', text):
        slug, name, price = match.groups()
        items[slug] = {"name": name.replace("\\'", "'"), "price": int(price), "ingredients": {}}
    for match in re.finditer(r'\brecipe\("([a-z-]+)", "([^"]+)", "\w+", (\d+), \d+, \{((?:\s*\{[^{}]*\},?)+)\s*\}', text):
        slug, name, total, body = match.groups()
        ingredients = {}
        for part in re.finditer(r'\{ "([a-z-]+)"(?:, (\d+))? \}', body):
            ingredients[part.group(1)] = ingredients.get(part.group(1), 0) + int(part.group(2) or 1)
        items[slug] = {"name": name, "price": int(total), "ingredients": ingredients}
    if len(items) < 30:
        fail(f"Read only {len(items)} items from {CATALOG}")
    for slug, item in items.items():
        for ingredient in item["ingredients"]:
            if ingredient not in items:
                fail(f"{slug}: unknown ingredient {ingredient}")
    return items


# ---------------------------------------------------------------- checks

def check_condition(name, data):
    negated = name.startswith("!")
    key = name[1:] if negated else name
    if key not in data["conditions"]:
        fail(f"Unknown condition: {name}")
    return key, negated


def leaves(tree):
    """Yield the weight tables of a pick tree."""
    if "if" in tree:
        yield from leaves(tree["then"])
        yield from leaves(tree["else"])
    else:
        yield tree


def check_pick(hero_id, tree, guide_ids, data, used):
    if "if" in tree:
        check_condition(tree["if"], data)
        if set(tree) != {"if", "then", "else"}:
            fail(f"{hero_id}: pick node needs if, then and else")
        check_pick(hero_id, tree["then"], guide_ids, data, used)
        check_pick(hero_id, tree["else"], guide_ids, data, used)
        return
    if not tree:
        fail(f"{hero_id}: empty pick leaf")
    for guide_id, weight in tree.items():
        if guide_id not in guide_ids:
            fail(f"{hero_id}: pick names unknown guide {guide_id}")
        if not isinstance(weight, int) or weight <= 0:
            fail(f"{hero_id}: pick weight for {guide_id} must be a positive integer")
        used.add(guide_id)


def check_skills(hero_id, guide_id, skills, branches):
    where = f"{hero_id}/{guide_id}"
    if len(skills) != PICKS:
        fail(f"{where}: needs {PICKS} skill picks, has {len(skills)}")
    counts = {}
    for pick, branch_id in enumerate(skills):
        branch = branches.get(branch_id)
        if not branch:
            fail(f"{where}: unknown skill {branch_id}")
        rank = counts.get(branch_id, 0)
        if rank >= len(branch["ranks"]):
            fail(f"{where}: too many picks of {branch_id}")
        signature = len(branch["ranks"]) == 5
        # Match scripts/generate_hero_rework.py: requirements use the hero rank before the pick.
        minimum = 10 if rank == 4 else 4 if signature and rank == 0 else 0
        minimum = max(minimum, (0, 0, 3, 5, 0)[rank])
        if pick < minimum:
            fail(f"{where}: pick {pick + 1} takes {branch_id} {rank + 1}, which needs {minimum} earlier picks")
        counts[branch_id] = rank + 1


def paths(steps, data, choices=()):
    """Every flat item list through the if branches, as (decisions, steps)."""
    if not steps:
        yield choices, []
        return
    head, rest = steps[0], steps[1:]
    if isinstance(head, str):
        for decided, tail in paths(rest, data, choices):
            yield decided, [head] + tail
        return
    for branch in ("then", "else"):
        for decided, tail in paths(head[branch] + rest, data, choices + ((head["if"], branch),)):
            yield decided, tail


def check_steps(where, steps, items, data):
    for step in steps:
        if isinstance(step, str):
            if step not in items:
                fail(f"{where}: unknown item {step}")
        elif isinstance(step, dict) and set(step) == {"if", "then", "else"}:
            check_condition(step["if"], data)
            for branch in ("then", "else"):
                if not step[branch]:
                    fail(f"{where}: empty {branch} branch")
                check_steps(where, step[branch], items, data)
        else:
            fail(f"{where}: bad item step {step!r}")


def simulate(where, flat, items):
    """Buy each item in order. Match lua/shop.lua: a recipe uses held direct ingredients
    and takes the slot of the first one. Return (slots, net prices)."""
    slots, prices = [None] * SLOTS, []
    for slug in flat:
        item = items[slug]
        needed = dict(item["ingredients"])
        credit, destination = 0, None
        for i, held in enumerate(slots):
            if held and needed.get(held, 0) > 0:
                needed[held] -= 1
                credit += items[held]["price"]
                slots[i] = None
                destination = i if destination is None else destination
        if destination is None:
            destination = next((i for i, held in enumerate(slots) if held is None), None)
        if destination is None:
            fail(f"{where}: no free slot for {slug} after {', '.join(flat[:len(prices)])}")
        slots[destination] = slug
        prices.append(item["price"] - credit)
    return slots, prices


def check_hero(hero_id, hero, data, rework, items):
    branches = {branch["id"]: branch for branch in rework[hero_id]["branches"]}
    guides = hero["guides"]
    if not 2 <= len(guides) <= 3:
        fail(f"{hero_id}: needs 2 or 3 guides")
    ids = [guide["id"] for guide in guides]
    if len(set(ids)) != len(ids):
        fail(f"{hero_id}: duplicate guide ids")
    used = set()
    check_pick(hero_id, hero["pick"], set(ids), data, used)
    if used != set(ids):
        fail(f"{hero_id}: the pick tree never chooses {sorted(set(ids) - used)}")
    for guide in guides:
        where = f"{hero_id}/{guide['id']}"
        for key in ("name", "when", "skills", "items", "tips"):
            if key not in guide:
                fail(f"{where}: missing {key}")
        check_skills(hero_id, guide["id"], guide["skills"], branches)
        check_steps(where, guide["items"], items, data)
        first = guide["items"][0]
        if not isinstance(first, str) or items[first]["price"] > 30:
            fail(f"{where}: the opener must be one item that costs at most 30 gold")
        for decided, flat in paths(guide["items"], data):
            label = where + "".join(f" [{name}={branch}]" for name, branch in decided)
            slots, _ = simulate(label, flat, items)
            for held in slots:
                if held is None:
                    fail(f"{label}: ends with an empty slot")
                if not items[held]["ingredients"]:
                    fail(f"{label}: ends with a component: {held}")


def load():
    data = json.loads(GUIDES.read_text(encoding="utf-8"))
    rework = {hero["id"]: hero for hero in json.loads(REWORK.read_text(encoding="utf-8"))["heroes"]}
    items = load_catalog()
    for name, condition in data["conditions"].items():
        if condition["feature"] not in data["features"]:
            fail(f"Condition {name}: unknown feature {condition['feature']}")
        if condition["op"] not in OPS:
            fail(f"Condition {name}: unknown operator {condition['op']}")
    lane_actions = set()
    check_pick("lanes", data["lanes"]["tree"], LANE_ACTIONS, data, lane_actions)
    if "stay" not in lane_actions:
        fail("lanes: the tree never chooses stay")
    if set(data["heroes"]) != set(rework):
        fail("Guides must cover exactly the heroes in data/hero-rework.json")
    for hero_id, hero in data["heroes"].items():
        check_hero(hero_id, hero, data, rework, items)
    return data, rework, items


# ---------------------------------------------------------------- Lua

def lua_string(value):
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def lua_value(value, indent=0):
    pad = "    " * indent
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return repr(value)
    if isinstance(value, str):
        return lua_string(value)
    if isinstance(value, list):
        if all(not isinstance(v, (dict, list)) for v in value):
            return "{ " + ", ".join(lua_value(v) for v in value) + " }"
        inner = ",\n".join(pad + "    " + lua_value(v, indent + 1) for v in value)
        return "{\n" + inner + ",\n" + pad + "}"
    if isinstance(value, dict):
        parts = []
        for key, v in value.items():
            name = key if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", key) and key not in ("if", "then", "else") else f"[{lua_string(key)}]"
            parts.append(f"{name} = {lua_value(v, indent + 1)}")
        if sum(len(p) for p in parts) < 100 and "\n" not in "".join(parts):
            return "{ " + ", ".join(parts) + " }"
        return "{\n" + ",\n".join(pad + "    " + p for p in parts) + ",\n" + pad + "}"
    raise TypeError(value)


def lua_steps(steps, counter):
    """Item ids get the catalog prefix. Each if node gets a stable id for the stored decision."""
    out = []
    for step in steps:
        if isinstance(step, str):
            out.append(PREFIX + step)
        else:
            counter[0] += 1
            out.append({"node": counter[0], "cond": step["if"],
                        "yes": lua_steps(step["then"], counter), "no": lua_steps(step["else"], counter)})
    return out


def lua_tree(tree):
    if "if" in tree:
        return {"cond": tree["if"], "yes": lua_tree(tree["then"]), "no": lua_tree(tree["else"])}
    return {"weights": [{"choice": choice, "weight": weight} for choice, weight in tree.items()]}


def generate_lua(data):
    conditions = {name: {"feature": c["feature"], "op": c["op"], "value": c["value"]}
                  for name, c in data["conditions"].items()}
    heroes = {}
    for hero_id, hero in data["heroes"].items():
        guides = {}
        for guide in hero["guides"]:
            guides[guide["id"]] = {"name": guide["name"], "skills": guide["skills"],
                                   "items": lua_steps(guide["items"], [0])}
        heroes[hero_id] = {"pick": lua_tree(hero["pick"]),
                           "order": [guide["id"] for guide in hero["guides"]], "guides": guides}
    lanes = lua_tree(data["lanes"]["tree"])
    return ("-- Generated by scripts/generate_hero_guides.py from data/hero-guides.json. Do not edit.\n"
            "-- Item steps: an item id, or an if node { node, cond, yes, no }. A cond starting\n"
            "-- with ! is negated. Pick trees end in weighted guide choices.\n"
            "return " + lua_value({"conditions": conditions, "heroes": heroes, "lanes": lanes}) + "\n")


# ---------------------------------------------------------------- handbook HTML

def slug_of(hero_id):
    return hero_id.removeprefix("CP_Hero_").lower()


def condition_text(name, data):
    key, negated = check_condition(name, data)
    text = data["conditions"][key]["text"]
    return f"not ({text})" if negated else text


def item_link(slug, items):
    return f'<a href="#{slug}">{html.escape(items[slug]["name"])}</a>'


def skill_text(skills, branches):
    counts, names = {}, []
    for branch_id in skills:
        counts[branch_id] = counts.get(branch_id, 0) + 1
        names.append(f"{html.escape(branches[branch_id]['title'])} {counts[branch_id]}")
    return names


def net_price(slots, slug, items):
    item = items[slug]
    needed = dict(item["ingredients"])
    credit, used, after = 0, [], list(slots)
    destination = None
    for i, held in enumerate(after):
        if held and needed.get(held, 0) > 0:
            needed[held] -= 1
            credit += items[held]["price"]
            used.append(held)
            after[i] = None
            destination = i if destination is None else destination
    if destination is None:
        destination = after.index(None)
    after[destination] = slug
    return item["price"] - credit, used, after


def items_html(steps, items, data, slots):
    """Return (list of <li>, slots after) for a step list. If nodes list both branches;
    the inventory continues from the else branch."""
    out = []
    for step in steps:
        if isinstance(step, str):
            price, used, slots = net_price(slots, step, items)
            if used:
                credit = ", ".join(html.escape(items[u]["name"]) for u in used)
                cost = f'{items[step]["price"]}g minus {credit} = {price}g'
            else:
                cost = f"{price}g"
            out.append(f"<li>{item_link(step, items)}: {cost}.</li>")
        else:
            yes, _ = items_html(step["then"], items, data, slots)
            no, slots = items_html(step["else"], items, data, slots)
            text = condition_text(step["if"], data)
            out.append(f"<li>If {html.escape(text)}:<ol>{''.join(yes)}</ol>Otherwise:<ol>{''.join(no)}</ol></li>")
    return out, slots


def pick_text(tree, data, guide_names):
    """One line per leaf, as an if / else-if chain: "If A: ...", "Else if B: ...", "Otherwise: ..."."""
    lines = []

    def odds(leaf):
        total = sum(leaf.values())
        return ", ".join(f"{html.escape(guide_names[g])} {round(100 * w / total)}%" for g, w in leaf.items())

    def walk(node, prefix, conditions):
        if "if" not in node:
            lead = f"{prefix} " + " and ".join(conditions) if conditions else "Otherwise"
            lines.append(f"<li>{lead}: {odds(node)}.</li>")
            return
        text = html.escape(condition_text(node["if"], data))
        walk(node["then"], prefix, conditions + [text])
        walk(node["else"], "Else if", [])

    walk(tree, "If", [])
    if len(lines) == 1:
        lines = [lines[0].replace("<li>Otherwise:", "<li>Always:")]
    return lines


def generate_html(data, rework, items):
    lines = ['  <section id="guides" aria-labelledby="guides-title">',
             '    <h2 id="guides-title">Guides</h2>',
             "    <p>Each hero has two or three guides for different matchups. The Computer Player uses the same guides "
             "(<code>data/hero-guides.json</code>, <code>lua/hero_guides.lua</code>). It picks a guide when all heroes are drafted, "
             "and it decides each <q>if</q> step when it reaches that step. Regular ranks 3 and 4 unlock on picks 4 and 6. "
             "The signature branch starts on pick 5, and its rank 5 unlocks on pick 11. "
             "Item costs subtract the direct ingredients that you hold.</p>",
             '    <nav aria-label="Hero build guides">']
    for hero_id in data["heroes"]:
        name = hero_id.removeprefix("CP_Hero_")
        lines.append(f'      <a href="#{slug_of(hero_id)}-build-guides">{name}</a>')
    lines.append("    </nav>")
    for hero_id, hero in data["heroes"].items():
        slug, name = slug_of(hero_id), hero_id.removeprefix("CP_Hero_")
        branches = {b["id"]: b for b in rework[hero_id]["branches"]}
        guide_names = {g["id"]: g["name"] for g in hero["guides"]}
        lines += [f'    <article class="hero-builds" id="{slug}-build-guides" aria-labelledby="{slug}-guide-title">',
                  f'      <h3 id="{slug}-guide-title">{name}</h3>',
                  "      <p><strong>Computer Player pick:</strong></p>",
                  "      <ul>" + "".join(pick_text(hero["pick"], data, guide_names)) + "</ul>"]
        for guide in hero["guides"]:
            gid = f"{slug}-guide-{guide['id']}"
            skills = skill_text(guide["skills"], branches)
            entries, slots = items_html(guide["items"], items, data, [None] * SLOTS)
            lines += [f'      <section class="hero-guide" id="{gid}" aria-labelledby="{gid}-title">',
                      f'        <h4 id="{gid}-title">{html.escape(guide["name"])}</h4>',
                      f'        <p>{html.escape(guide["when"])}</p>',
                      '        <div class="build-grid">',
                      '          <div class="build-panel">',
                      "            <h5>Skill priority</h5>",
                      f"            <p><strong>Picks 1-10:</strong> {', '.join(skills[:10])}.</p>",
                      f"            <p><strong>Picks 11-21:</strong> {', '.join(skills[10:])}.</p>",
                      "          </div>",
                      '          <div class="build-panel">',
                      "            <h5>Item path</h5>",
                      "            <ol>" + "".join(entries) + "</ol>",
                      '            <p class="meta">Final slots: ' + ", ".join(item_link(s, items) for s in slots) + ".</p>",
                      "          </div>",
                      "        </div>",
                      "        <ul>" + "".join(f"<li>{html.escape(t)}</li>" for t in guide["tips"]) + "</ul>",
                      "      </section>"]
        lines += [f'      <p><a href="#rework-{slug}">Back to {name} skills</a></p>', "    </article>"]
    lines.append("  </section>")
    return "\n".join(lines)


def replace_section(document, section):
    start = document.index('  <section id="guides"')
    end = document.index("\n  </section>\n", start) + len("\n  </section>")
    return document[:start] + section + document[end:]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="fail if an output is out of date")
    args = parser.parse_args()
    try:
        data, rework, items = load()
    except GuideError as error:
        print(f"hero guides: {error}", file=sys.stderr)
        return 1
    outputs = {
        LUA_OUT: generate_lua(data),
        HANDBOOK: replace_section(HANDBOOK.read_text(encoding="utf-8"), generate_html(data, rework, items)),
    }
    stale = []
    for path, content in outputs.items():
        current = path.read_text(encoding="utf-8") if path.exists() else None
        if current != content:
            if args.check:
                stale.append(path.relative_to(ROOT))
            else:
                path.write_text(content, encoding="utf-8")
                print(f"wrote {path.relative_to(ROOT)}")
    if stale:
        print("hero guides: out of date: " + ", ".join(map(str, stale)) + ". Run scripts/generate_hero_guides.py.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
