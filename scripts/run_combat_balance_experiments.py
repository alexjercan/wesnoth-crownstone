"""Run isolated, reproducible Crownstone Pass combat balance experiments (todo #441).

Stages each variant in a disposable TemporaryDirectory Wesnoth profile without
modifying any existing files in the main worktree. Outputs structured engine
measurements to stdout and optionally saves JSON to a chosen path.
"""

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import subprocess
import tarfile
from io import BytesIO
from tempfile import TemporaryDirectory

from dev_1v1 import ROOT, profile_options

# Reproduce the reported pre-nerf comparisons even after live balance changes.
BASE_REVISION = "ea4523d"

EXP_EVENTS = """
    [event]
        name=prestart
        [set_variable]
            name=cp_exp_mode
            value={mode}
        [/set_variable]
        [set_variable]
            name=cp_exp_variant
            value={variant}
        [/set_variable]
    [/event]
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/combat_balance_experiments.lua")>>
    [/lua]
    [event]
        name=turn refresh
        first_time_only=no
        [cp_exp_refresh]
        [/cp_exp_refresh]
    [/event]
"""


def replace_once(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    count = text.count(old)
    assert count == 1, f"Expected 1 occurrence in {path.name}, found {count}:\n{old}"
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


def patch_slow_no_immune(addon: Path) -> None:
    replace_once(
        addon / "lua/shop_control.lua",
        "    if not (defender.status.slowed or defender.status.unslowable or vars.cp_shop_slow_immune)\n"
        '        and has_control(attacker, "slow") then',
        "    if not (defender.status.slowed or defender.status.unslowable)\n"
        '        and has_control(attacker, "slow") then',
    )
    replace_once(
        addon / "lua/shop_control.lua",
        "        vars.cp_shop_slow_turn = nil\n        vars.cp_shop_slow_immune = turn",
        "        vars.cp_shop_slow_turn = nil",
    )
    replace_once(
        addon / "lua/shop_control.lua",
        "        if vars.cp_shop_slow_turn == turn then\n"
        "            vars.cp_shop_slow_turn = nil\n"
        "            vars.cp_shop_slow_immune = turn + 1\n"
        "        end",
        "        if vars.cp_shop_slow_turn == turn then\n"
        "            vars.cp_shop_slow_turn = nil\n"
        "        end",
    )
    replace_once(
        addon / "lua/shop_effects.lua",
        'tags.filter_opponent { formula = MOBILE .. " and (not wml_vars.cp_shop_slow_immune)" }',
        "tags.filter_opponent { formula = MOBILE }",
    )


def patch_pin_user_cd(addon: Path) -> None:
    # User-side 1-turn Pin cooldown: starts immediately when Pin is applied on
    # turn T (cp_shop_pin_cooldown = T + 1), blocks Pin on user's turn T + 1,
    # and clears at side turn end of user's turn T + 1. No target immunity.
    replace_once(
        addon / "lua/shop_control.lua",
        '    if not (vars.cp_shop_pin_turn or vars.cp_shop_pin_immune) and has_control(attacker, "pin") then',
        '    if not (vars.cp_shop_pin_turn or attacker.variables.cp_shop_pin_cooldown) and has_control(attacker, "pin") then',
    )
    replace_once(
        addon / "lua/shop_control.lua",
        "    if staged.pin then vars.cp_shop_pin_turn = turn end",
        "    if staged.pin then\n"
        "        vars.cp_shop_pin_turn = turn\n"
        "        attacker.variables.cp_shop_pin_cooldown = wesnoth.current.turn + 1\n"
        "    end",
    )
    replace_once(
        addon / "lua/shop_control.lua",
        "    if vars.cp_shop_pin_turn then\n"
        "        vars.cp_shop_pin_turn = nil\n"
        "        vars.cp_shop_pin_immune = turn\n"
        "    end",
        "    if vars.cp_shop_pin_turn then\n"
        "        vars.cp_shop_pin_turn = nil\n"
        "    end",
    )
    replace_once(
        addon / "lua/shop_control.lua",
        "    vars.cp_shop_pin_immune = nil",
        "    vars.cp_shop_pin_immune = nil\n    vars.cp_shop_pin_cooldown = nil",
    )
    replace_once(
        addon / "lua/shop_control.lua",
        "        if vars.cp_shop_pin_immune == turn then vars.cp_shop_pin_immune = nil end",
        "        if vars.cp_shop_pin_cooldown == turn then vars.cp_shop_pin_cooldown = nil end",
    )
    replace_once(
        addon / "lua/shop_control.lua",
        "        if vars.cp_shop_pin_turn == turn then\n"
        "            vars.cp_shop_pin_turn = nil\n"
        "            vars.cp_shop_pin_immune = turn + 1\n"
        "        end",
        "        if vars.cp_shop_pin_turn == turn then\n"
        "            vars.cp_shop_pin_turn = nil\n"
        "        end",
    )


def patch_ember_brand_resisted(addon: Path) -> None:
    replace_once(
        addon / "lua/hero_combat.lua",
        "                harm(unit, brand_damage or 2, source, source_id, brand_damage and show_ember_brand or show_burn)",
        '                local tick = brand_damage and rounded(brand_damage * (100 - unit:resistance_against("fire", false)) / 100) or 2\n'
        "                harm(unit, tick, source, source_id, brand_damage and show_ember_brand or show_burn)",
    )


def patch_heavy_footing_flat(addon: Path) -> None:
    replace_once(
        addon / "lua/combat_auras.lua",
        '            tags.damage { id = "cp_heavy_footing_reduction", active_on = "offense",\n'
        '                multiply = "(if(defender.wml_vars.cp_hero_rework and (not defender.wml_vars.cp_heavy_footing_used), "\n'
        '                    .. "(100 - 5 * " .. rank("defender", "heavy_footing") .. ") / 100.0, 1.0))" },',
        '            tags.damage { id = "cp_heavy_footing_reduction", active_on = "offense",\n'
        '                add = "(if(defender.wml_vars.cp_hero_rework and " .. rank("defender", "heavy_footing")\n'
        '                    .. " > 0, -min(max(0, base_value - 1), " .. rank("defender", "heavy_footing") .. "), 0))" },',
    )


def patch_duelist_evasion_70(addon: Path) -> None:
    replace_once(
        addon / "lua/hero_traits.lua",
        "        local cap = 60 - 10 * rank",
        "        local cap = ({ 50, 45, 40, 30 })[rank]",
    )


def patch_duelist_strikes(addon: Path, strikes: int) -> None:
    replace_once(
        addon / "units/heroes.cfg",
        '{CP_HERO_ATTACK saber ( _ "saber") saber-human blade melee 6 4}',
        f'{{CP_HERO_ATTACK saber ( _ "saber") saber-human blade melee 6 {strikes}}}',
    )


EXPERIMENTS = [
    ("baseline", "invariants", None),
    ("baseline", "control", None),
    ("slow_no_immune", "control", patch_slow_no_immune),
    ("pin_user_cd", "control", patch_pin_user_cd),
    ("baseline", "ember", None),
    ("ember_brand_resisted", "ember", patch_ember_brand_resisted),
    ("baseline", "heavy_footing", None),
    ("heavy_footing_flat", "heavy_footing", patch_heavy_footing_flat),
    ("baseline", "duelist", None),
    ("duelist_evasion_70", "duelist", patch_duelist_evasion_70),
    ("duelist_strikes_3", "duelist", lambda a: patch_duelist_strikes(a, 3)),
    ("duelist_strikes_2", "duelist", lambda a: patch_duelist_strikes(a, 2)),
]


def run_one(variant: str, mode: str, patch_fn) -> list[dict]:
    with TemporaryDirectory(prefix=f"crownstone-exp-{variant}-") as temp_dir:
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
        (addon / "tests/combat_balance_experiments.lua").symlink_to(ROOT / "tests/combat_balance_experiments.lua")

        if patch_fn is not None:
            patch_fn(addon)

        scenario = (addon / scenario_path).read_text(encoding="utf-8")
        scenario = scenario.replace("    theme=CP_Equipment\n", "")
        assert scenario.count("[/multiplayer]") == 1
        events = EXP_EVENTS.format(mode=mode, variant=variant)
        (addon / scenario_path).write_text(
            scenario.replace("[/multiplayer]", events + "[/multiplayer]"),
            encoding="utf-8",
        )

        # Enable side 3 AI for control mode (2v2 Pin focus-fire test).
        s3_ctrl = "3:ai" if mode == "control" else "3:null"
        result = subprocess.run(
            [
                "wesnoth", "--nogui", *profile_options(profile),
                "--multiplayer", "--scenario", "Crownstone_Pass",
                "--era", "Crownstone_Pass_Era", "--turns", "7",
                "--controller", "1:ai", "--controller", "2:ai",
                "--controller", s3_ctrl, "--controller", "4:null",
                "--controller", "5:null", "--controller", "6:null",
            ],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=90,
        )
        done_marker = f"CP_EXP_DONE|{variant}|{mode}"
        if result.returncode or done_marker not in result.stdout or " error " in result.stdout:
            raise RuntimeError(f"Experiment {variant}/{mode} failed:\n{result.stdout}")

        rows = []
        for line in result.stdout.splitlines():
            idx = line.find("CP_EXP|")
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
    parser.add_argument("--only", help="comma-separated modes to run (invariants,control,ember,heavy_footing,duelist)")
    parser.add_argument("--json-out", type=Path, help="optional path to write raw JSON results")
    parser.add_argument("--workers", type=int, default=4, help="parallel Wesnoth processes (default: 4)")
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
