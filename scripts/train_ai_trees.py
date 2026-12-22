#!/usr/bin/env python3
"""Fit guide-pick decision trees from AI-vs-AI match logs.

Each hero AI match (scripts/smoke_test.py --hero-ai) logs one line per guide
pick with the game features, and one result line per team:

    Hero AI side 3 CP_Hero_Rider guide finisher: enemy_divers=0 enemy_magic=0.33 ...
    Hero AI result team sw score 0.42

A pick counts as a good example when its team scored above the other team.
For each hero, the trainer fits a CART classification tree (Gini impurity,
standard library only) on the good examples: features in, guide out. Leaves
keep the guide counts as weights, so the AI still picks at random between good
guides. The output uses the pick-tree format of data/hero-guides.json, with new
named conditions for the learned thresholds.

The hand-written trees stay in use. --apply writes the trained trees into
data/hero-guides.json; run scripts/generate_hero_guides.py afterwards.

    python3 scripts/train_ai_trees.py LOG_DIR [--out FILE] [--apply]
"""

import argparse
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GUIDES = ROOT / "data/hero-guides.json"
PICK = re.compile(r"Hero AI side (\d+) (CP_Hero_\w+) guide (\w+): (.*)$")
TEAM = re.compile(r"Hero AI team (sw|ne): (.*)$")
RESULT = re.compile(r"Hero AI result team (sw|ne) score (-?[\d.]+)")
# Pick features only. Lane and turn features do not exist at draft time.
FEATURES = ["enemy_magic", "enemy_pierce", "enemy_ranged", "enemy_divers", "enemy_control", "lane_allies"]


def read_match(path):
    """Return a list of (hero type, guide, features, won) from one log."""
    picks, teams, scores = [], {}, {}
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if match := PICK.search(line):
            side, hero, guide, rest = match.groups()
            features = {}
            for part in rest.split():
                name, _, value = part.partition("=")
                try:
                    features[name] = float(value)
                except ValueError:
                    pass
            picks.append((int(side), hero, guide, features))
        elif match := TEAM.search(line):
            team, rest = match.groups()
            for entry in rest.split("; "):
                teams[entry.split()[0]] = team
        elif match := RESULT.search(line):
            scores[match.group(1)] = float(match.group(2))
    if len(scores) != 2 or scores["sw"] == scores["ne"]:
        return []
    winner = max(scores, key=scores.get)
    return [(hero, guide, features, teams.get(hero) == winner) for _, hero, guide, features in picks]


def gini(counts):
    total = sum(counts.values())
    return 1.0 - sum((n / total) ** 2 for n in counts.values()) if total else 0.0


def best_split(rows, min_leaf):
    """The (feature, threshold) that lowers Gini impurity most, or None."""
    parent = gini(Counter(guide for guide, _ in rows))
    best = None
    for feature in FEATURES:
        values = sorted({features.get(feature, 0.0) for _, features in rows})
        for low, high in zip(values, values[1:]):
            threshold = round((low + high) / 2, 2)
            left = [row for row in rows if row[1].get(feature, 0.0) >= threshold]
            right = [row for row in rows if row[1].get(feature, 0.0) < threshold]
            if len(left) < min_leaf or len(right) < min_leaf:
                continue
            score = (len(left) * gini(Counter(g for g, _ in left))
                     + len(right) * gini(Counter(g for g, _ in right))) / len(rows)
            if parent - score > 1e-9 and (best is None or score < best[0]):
                best = (score, feature, threshold, left, right)
    return best


def fit(rows, depth, min_leaf, conditions, descriptions, guides):
    """CART tree in the pick-tree format. New conditions go into conditions.
    Every leaf keeps each guide with weight 1 or more, so the AI still tries
    all guides and later matches can correct the tree."""
    split = best_split(rows, min_leaf) if depth > 0 else None
    if not split:
        counts = Counter(guide for guide, _ in rows)
        weights = {guide: max(1, round(10 * n / len(rows))) for guide, n in counts.most_common()}
        for guide in guides:
            weights.setdefault(guide, 1)
        return weights
    _, feature, threshold, left, right = split
    name = f"learned_{feature}_{str(threshold).replace('.', '_')}"
    conditions[name] = {"feature": feature, "op": ">=", "value": threshold,
                        "text": f"{descriptions[feature].rstrip('.').lower()} is at least {threshold:g}"}
    return {"if": name, "then": fit(left, depth - 1, min_leaf, conditions, descriptions, guides),
            "else": fit(right, depth - 1, min_leaf, conditions, descriptions, guides)}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("logs", type=Path, help="directory with one log file per match")
    parser.add_argument("--out", type=Path, default=ROOT / "data/trained-guide-picks.json")
    parser.add_argument("--depth", type=int, default=2)
    parser.add_argument("--min-leaf", type=int, default=3)
    parser.add_argument("--min-examples", type=int, default=8, help="skip heroes with fewer good examples")
    parser.add_argument("--apply", action="store_true", help="write the trained trees into data/hero-guides.json")
    args = parser.parse_args()

    data = json.loads(GUIDES.read_text(encoding="utf-8"))
    examples, matches = defaultdict(list), 0
    for path in sorted(args.logs.glob("*.log")):
        rows = read_match(path)
        matches += bool(rows)
        for hero, guide, features, won in rows:
            if won:
                examples[hero].append((guide, features))
    conditions, trees, report = {}, {}, []
    for hero in data["heroes"]:
        rows = examples.get(hero, [])
        if len(rows) < args.min_examples:
            report.append(f"{hero}: {len(rows)} winning picks, need {args.min_examples}; keep the hand-written tree")
            continue
        guides = [guide["id"] for guide in data["heroes"][hero]["guides"]]
        trees[hero] = fit(rows, args.depth, args.min_leaf, conditions, data["features"], guides)
        report.append(f"{hero}: {len(rows)} winning picks -> {json.dumps(trees[hero])}")
    result = {"matches": matches, "conditions": conditions, "picks": trees}
    args.out.write_text(json.dumps(result, indent=4) + "\n", encoding="utf-8")
    print(f"Read {matches} matches with a result.")
    print("\n".join(report))
    print(f"Wrote {args.out.relative_to(ROOT) if args.out.is_relative_to(ROOT) else args.out}")
    if args.apply and trees:
        data["conditions"].update(conditions)
        for hero, tree in trees.items():
            data["heroes"][hero]["pick"] = tree
        GUIDES.write_text(json.dumps(data, indent=4) + "\n", encoding="utf-8")
        print("Updated data/hero-guides.json. Run scripts/generate_hero_guides.py.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
