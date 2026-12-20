"""Run isolated Crownstone Pass Cinderfield delayed-eruption tests (todo #447).

Stages baseline (live HEAD) and the delayed-eruption Cinderfield variant in
disposable TemporaryDirectory Wesnoth profiles without modifying any production
files in the main worktree. Outputs structured engine results to stdout and
optionally writes JSON to a chosen path.
"""

import argparse
from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
import json
from pathlib import Path
import subprocess
import tarfile
from tempfile import TemporaryDirectory

from dev_1v1 import ROOT, profile_options

BASE_REVISION = "c958010"

CF_EVENTS = """
    [event]
        name=prestart
        [set_variable]
            name=cp_cf_mode
            value={mode}
        [/set_variable]
        [set_variable]
            name=cp_cf_variant
            value={variant}
        [/set_variable]
    [/event]
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/cinderfield_delayed_experiment.lua")>>
    [/lua]
    [event]
        name=turn refresh
        first_time_only=no
        [cp_cf_refresh]
        [/cp_cf_refresh]
    [/event]
    [event]
        name=side turn end
        first_time_only=no
        [cp_cf_end_turn]
        [/cp_cf_end_turn]
    [/event]
"""


def replace_once(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    count = text.count(old)
    assert count == 1, f"Expected 1 occurrence in {path.name}, found {count}:\n{old}"
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


def patch_cinderfield_delayed(addon: Path) -> None:
    hero_combat = addon / "lua/hero_combat.lua"

    # 1) Remove entry trigger: walking onto a marked hex no longer consumes or damages.
    replace_once(
        hero_combat,
        "function actions.cp_consume_cinderfield()\n"
        "    local ctx = wesnoth.current.event_context\n"
        "    local unit = units.get(ctx.x1, ctx.y1)\n"
        "    if not unit or not mobile(unit) or unit.status.invulnerable then actions.allow_undo {}; return end\n"
        "    local fields = wml.array_access.get(CINDERFIELDS)\n"
        "    local index\n"
        "    for i, field in ipairs(fields) do\n"
        "        if unit.x == field.x and unit.y == field.y and wesnoth.sides.is_enemy(unit.side, field.side)\n"
        "            and (not index or field.damage > fields[index].damage) then index = i end\n"
        "    end\n"
        "    if not index then actions.allow_undo {}; return end\n"
        "    local field = table.remove(fields, index)\n"
        "    wml.array_access.set(CINDERFIELDS, fields)\n"
        "    update_cinderfield_marker(fields, field.x, field.y)\n"
        "    actions.disallow_undo {}\n"
        '    local amount = rounded(field.damage * (100 - unit:resistance_against("fire", false)) / 100)\n'
        "    harm(unit, amount, units.get(field.source), field.source, show_cinderfield_hit)\n"
        "end",
        "function actions.cp_consume_cinderfield()\n"
        "    -- Delayed eruption variant: entry trigger removed; occupant can leave safely.\n"
        "    actions.allow_undo {}\n"
        "end",
    )

    # 2) Keep fields alive until their scheduled eruption; sweep only stale missed windows.
    replace_once(
        hero_combat,
        "function combat.refresh_rework_control(side)\n"
        "    local fields = wml.array_access.get(CINDERFIELDS)\n"
        "    local remaining = {}\n"
        "    for _, field in ipairs(fields) do if field.side ~= side then remaining[#remaining + 1] = field end end\n"
        "    if #remaining ~= #fields then wml.array_access.set(CINDERFIELDS, remaining) end\n"
        "    for _, field in ipairs(fields) do update_cinderfield_marker(remaining, field.x, field.y) end",
        "function combat.refresh_rework_control(side)\n"
        "    local turn = wesnoth.current.turn\n"
        "    local fields = wml.array_access.get(CINDERFIELDS)\n"
        "    local remaining = {}\n"
        "    for _, field in ipairs(fields) do\n"
        "        local expired = field.erupt_turn and (field.erupt_turn < turn\n"
        "            or (field.erupt_turn == turn and field.erupt_side < side))\n"
        "        if not expired then remaining[#remaining + 1] = field end\n"
        "    end\n"
        "    if #remaining ~= #fields then wml.array_access.set(CINDERFIELDS, remaining) end\n"
        "    for _, field in ipairs(fields) do update_cinderfield_marker(remaining, field.x, field.y) end",
    )

    # 3) Erupt due fields at the end of the originally struck side's next actionable turn.
    replace_once(
        hero_combat,
        "function combat.end_rework_control(side)\n"
        "    for _, unit in ipairs(units.find_on_map { side = side }) do\n"
        "        clear_frozen_crossing(unit)\n"
        "        unit.variables.cp_pinpoint_ready = nil\n"
        "    end\n"
        "end",
        "function combat.end_rework_control(side)\n"
        "    local turn = wesnoth.current.turn\n"
        "    local fields = wml.array_access.get(CINDERFIELDS)\n"
        "    if fields[1] then\n"
        "        local due, remaining = {}, {}\n"
        "        for _, field in ipairs(fields) do\n"
        "            if field.erupt_side == side and (field.erupt_turn or turn) <= turn then\n"
        "                due[#due + 1] = field\n"
        "            else\n"
        "                remaining[#remaining + 1] = field\n"
        "            end\n"
        "        end\n"
        "        if due[1] then\n"
        "            wml.array_access.set(CINDERFIELDS, remaining)\n"
        "            for _, field in ipairs(due) do\n"
        "                update_cinderfield_marker(remaining, field.x, field.y)\n"
        "            end\n"
        "            for _, field in ipairs(due) do\n"
        "                local unit = units.get(field.x, field.y)\n"
        "                if unit and unit.valid and unit.hitpoints > 0 and mobile(unit)\n"
        "                    and not unit.status.invulnerable and wesnoth.sides.is_enemy(unit.side, field.side) then\n"
        '                    local amount = rounded(field.damage * (100 - unit:resistance_against("fire", false)) / 100)\n'
        "                    harm(unit, amount, units.get(field.source), field.source, show_cinderfield_hit)\n"
        "                end\n"
        "            end\n"
        "        end\n"
        "    end\n"
        "    for _, unit in ipairs(units.find_on_map { side = side }) do\n"
        "        clear_frozen_crossing(unit)\n"
        "        unit.variables.cp_pinpoint_ready = nil\n"
        "    end\n"
        "end",
    )

    # 4) Schedule eruption robustly for struck side after/before caster and round wrap.
    replace_once(
        hero_combat,
        "        if cinder > 0 then\n"
        "            native_combat.cinderfield = { side = source.side, source = source.id,\n"
        "                damage = 2 * cinder, x = victim.x, y = victim.y }\n"
        "            source.variables.cp_cinder_turn = wesnoth.current.turn\n"
        "        end",
        "        if cinder > 0 then\n"
        "            local erupt_turn = victim.side > wesnoth.current.side\n"
        "                and wesnoth.current.turn or (wesnoth.current.turn + 1)\n"
        "            native_combat.cinderfield = {\n"
        "                side = source.side, source = source.id,\n"
        "                damage = 2 * cinder, x = victim.x, y = victim.y,\n"
        "                erupt_side = victim.side, erupt_turn = erupt_turn,\n"
        "            }\n"
        "            source.variables.cp_cinder_turn = wesnoth.current.turn\n"
        "        end",
    )


EXPERIMENTS = [
    ("baseline", "core", None),
    ("cinderfield_delayed", "core", patch_cinderfield_delayed),
    ("baseline", "lifecycle", None),
    ("cinderfield_delayed", "lifecycle", patch_cinderfield_delayed),
    ("cinderfield_delayed", "attribution", patch_cinderfield_delayed),
]


def run_one(variant: str, mode: str, patch_fn) -> list[dict]:
    with TemporaryDirectory(prefix=f"crownstone-cf-{variant}-{mode}-") as temp_dir:
        profile = Path(temp_dir) / "match"
        addon = profile / "userdata/data/add-ons/wesnoth-crownstone"
        (addon / "scenarios").mkdir(parents=True)
        scenario_path = Path("scenarios/Crownstone_Pass.cfg")
        archive = subprocess.check_output(
            ["git", "archive", BASE_REVISION, "_main.cfg", "eras", "gui", "images", "maps",
             "lua", "units", scenario_path.as_posix(), "tests/stage_hero_pick.lua"], cwd=ROOT,
        )
        with tarfile.open(fileobj=BytesIO(archive)) as files:
            files.extractall(addon, filter="data")
        (addon / "tests/cinderfield_delayed_experiment.lua").symlink_to(
            ROOT / "tests/cinderfield_delayed_experiment.lua"
        )

        if patch_fn is not None:
            patch_fn(addon)

        scenario = (addon / scenario_path).read_text(encoding="utf-8")
        scenario = scenario.replace("    theme=CP_Equipment\n", "")
        assert scenario.count("[/multiplayer]") == 1
        events = CF_EVENTS.format(mode=mode, variant=variant)
        (addon / scenario_path).write_text(
            scenario.replace("[/multiplayer]", events + "[/multiplayer]"),
            encoding="utf-8",
        )

        turns = "3" if mode == "core" else "6"
        result = subprocess.run(
            [
                "wesnoth", "--nogui", *profile_options(profile),
                "--multiplayer", "--scenario", "Crownstone_Pass",
                "--era", "Crownstone_Pass_Era", "--turns", turns,
                "--controller", "1:ai", "--controller", "2:ai",
                "--controller", "3:ai", "--controller", "4:null",
                "--controller", "5:null", "--controller", "6:null",
            ],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=90,
        )
        done_marker = f"CP_CF_DONE|{variant}|{mode}"
        if result.returncode or done_marker not in result.stdout or " error " in result.stdout:
            raise RuntimeError(f"Experiment {variant}/{mode} failed:\n{result.stdout}")

        rows = []
        for line in result.stdout.splitlines():
            idx = line.find("CP_CF|")
            if idx == -1:
                continue
            parts = line[idx:].split("|")
            record = {"variant": parts[1], "section": parts[2], "key": parts[3]}
            for item in parts[4:]:
                k, v = item.split("=", 1)
                record[k] = v
            rows.append(record)
        return rows


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--only", help="comma-separated modes to run (core,lifecycle,attribution)")
    parser.add_argument("--json-out", type=Path, help="optional path to write raw JSON results")
    parser.add_argument("--workers", type=int, default=3, help="parallel Wesnoth processes (default: 3)")
    args = parser.parse_args()

    selected = set(args.only.split(",")) if args.only else None
    tasks = [(v, m, fn) for v, m, fn in EXPERIMENTS if not selected or m in selected]
    all_rows = []
    with ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
        futures = [(v, m, pool.submit(run_one, v, m, fn)) for v, m, fn in tasks]
        for variant, mode, future in futures:
            rows = future.result()
            print(f"{variant} ({mode}): {len(rows)} records", flush=True)
            all_rows.extend(rows)

    if args.json_out:
        args.json_out.parent.mkdir(parents=True, exist_ok=True)
        args.json_out.write_text(json.dumps(all_rows, indent=2) + "\n", encoding="utf-8")
        print(f"Wrote {len(all_rows)} records to {args.json_out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
