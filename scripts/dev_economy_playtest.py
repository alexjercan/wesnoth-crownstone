"""Launch isolated Crownstone Pass economy playtest variants in a temporary local profile (todo #448).

Variants:
    baseline  Control matching live Crownstone Pass (0g/turn, 4/8/16 creep kill XP, 100/0 hero bounty).
    main      Main trial: flat 4 creep kill XP across all tiers + 70/30 hero bounty split (remainder to killer).
    income1   Separate variant: +1 gold/hero turn starting Turn 2 against live baseline (no XP or bounty changes).

All variants are staged from dev/ into a disposable TemporaryDirectory profile and never
modify public add-on data or appear in a normal Wesnoth profile.
"""

from __future__ import annotations

import argparse
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory

from dev_1v1 import ROOT, profile_options

VARIANTS = {
    "baseline": {
        "scenario_id": "Crownstone_Pass_Economy_Baseline",
        "cfg": Path("scenarios/Crownstone_Pass_Economy_Baseline.cfg"),
        "label": "Crownstone Pass (Economy Playtest: Baseline)",
    },
    "main": {
        "scenario_id": "Crownstone_Pass_Economy_Main",
        "cfg": Path("scenarios/Crownstone_Pass_Economy_Main.cfg"),
        "label": "Crownstone Pass (Economy Playtest: Main Trial)",
    },
    "income1": {
        "scenario_id": "Crownstone_Pass_Economy_Income1",
        "cfg": Path("scenarios/Crownstone_Pass_Economy_Income1.cfg"),
        "label": "Crownstone Pass (Economy Playtest: +1 Passive Income)",
    },
}

FORMAT_ACTIVE_SIDES = {
    "1v1": (1, 2),
    "2v2": (1, 2, 3, 4),
    "3v3": (1, 2, 3, 4, 5, 6),
}


def _replace_once(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    count = text.count(old)
    assert count == 1, f"Expected 1 occurrence in {path.name}, found {count}:\n{old}"
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


def _wire_main_trial_hooks(addon: Path) -> None:
    """Wire isolated economy_playtest.lua hooks into the temporary profile's lua copy.

    All hooks are gated on wml.variables.cp_economy_playtest_variant == "main",
    leaving baseline, income1, and public Crownstone_Pass untouched.
    """
    hero_combat = addon / "lua/hero_combat.lua"
    _replace_once(
        hero_combat,
        'local support = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_rework_support.lua")\n',
        'local support = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_rework_support.lua")\n'
        'local economy_playtest = wesnoth.require("~add-ons/wesnoth_moba/dev/lua/economy_playtest.lua")\n',
    )
    _replace_once(
        hero_combat,
        "        local amount = opponent and opponent.hitpoints <= 0 and progression.kill_xp(opponent.level) or rate * level\n",
        "        local amount = opponent and opponent.hitpoints <= 0\n"
        "            and economy_playtest.adjust_native_kill_xp(unit, opponent, progression.kill_xp)\n"
        "            or rate * level\n",
    )
    _replace_once(
        hero_combat,
        "            local amount = progression.kill_xp(unit.level)\n",
        "            local amount = economy_playtest.kill_xp(unit, progression.kill_xp)\n",
    )

    gameplay = addon / "lua/gameplay.lua"
    _replace_once(
        gameplay,
        'local announce_kill = wesnoth.dofile("~add-ons/wesnoth_moba/lua/kill_chat.lua")\n',
        'local announce_kill = wesnoth.dofile("~add-ons/wesnoth_moba/lua/kill_chat.lua")\n'
        'local economy_playtest = wesnoth.require("~add-ons/wesnoth_moba/dev/lua/economy_playtest.lua")\n',
    )
    _replace_once(
        gameplay,
        "    local killer = ctx.x2 and ctx.y2 and wesnoth.units.get(ctx.x2, ctx.y2)\n"
        "    local streak = scoreboard.death(victim, killer)\n"
        "    if killer and killer.variables.cp_hero and army_for(killer.side) ~= army_for(victim.side) then\n"
        "        local moves_before_kill = killer.moves\n"
        "        local momentum = hero_combat.momentum(killer, victim)\n"
        "        hero_combat.shop_kill(killer, victim)\n"
        "        hero_combat.cap_frozen_moves(killer)\n"
        "        shop_control.cap_pin_moves(killer, moves_before_kill)\n"
        "        local bounty = victim.variables.cp_hero and (20 + 2 * progression.hero_rank(victim)) or structure_gold[victim.type]\n"
        "        if victim.variables.cp_lane then bounty = creep_gold[victim.level] end\n"
        "        local caption, color\n"
        "        if bounty then\n"
        "            local player = wesnoth.sides[killer.side]\n"
        "            player.gold = player.gold + bounty\n"
        "            scoreboard.earn_gold(killer.side, bounty)\n"
        '            caption, color = string.format(tostring(_ "+%d gold"), bounty), "255,220,80"\n'
        "        end\n"
        "        if momentum then\n"
        "            local viewer, full = wesnoth.interface.get_viewing_side()\n"
        "            if full or visible_to(killer, viewer) then\n"
        '                local name = momentum == 5 and _ "Unbroken Charge" or _ "Momentum"\n'
        '                local label = stringx.vformat(_ "$skill: $moves MP, 1 attack", { skill = name, moves = killer.moves })\n'
        '                caption = caption and (tostring(label) .. "\\n" .. caption) or label\n'
        '                color = "135,215,255"\n'
        "            end\n"
        "        end\n"
        "        if caption then\n"
        "            actions.floating_text { x = killer.x, y = killer.y, text = caption, color = color }\n"
        "        end\n"
        "    end\n",
        "    local killer = ctx.x2 and ctx.y2 and wesnoth.units.get(ctx.x2, ctx.y2)\n"
        "    local assist_sides = economy_playtest.eligible_assists(victim, killer)\n"
        "    local streak = scoreboard.death(victim, killer)\n"
        "    if killer and killer.variables.cp_hero and army_for(killer.side) ~= army_for(victim.side) then\n"
        "        local moves_before_kill = killer.moves\n"
        "        local momentum = hero_combat.momentum(killer, victim)\n"
        "        hero_combat.shop_kill(killer, victim)\n"
        "        hero_combat.cap_frozen_moves(killer)\n"
        "        shop_control.cap_pin_moves(killer, moves_before_kill)\n"
        "        local bounty = victim.variables.cp_hero and (20 + 2 * progression.hero_rank(victim)) or structure_gold[victim.type]\n"
        "        if victim.variables.cp_lane then bounty = creep_gold[victim.level] end\n"
        "        local caption, color\n"
        "        local viewer, full = wesnoth.interface.get_viewing_side()\n"
        "        if bounty then\n"
        "            local killer_gold = bounty\n"
        "            if assist_sides then\n"
        "                killer_gold = economy_playtest.payout_hero_bounty(\n"
        "                    killer, victim, bounty, assist_sides, scoreboard, visible_to\n"
        "                )\n"
        "            else\n"
        "                local player = wesnoth.sides[killer.side]\n"
        "                player.gold = player.gold + bounty\n"
        "                scoreboard.earn_gold(killer.side, bounty)\n"
        "            end\n"
        "            if not economy_playtest.is_main()\n"
        "                or economy_playtest.can_show_feedback(killer, visible_to, viewer, full) then\n"
        '                caption, color = string.format(tostring(_ "+%d gold"), killer_gold), "255,220,80"\n'
        "            end\n"
        "        end\n"
        "        if momentum then\n"
        "            if full or visible_to(killer, viewer) then\n"
        '                local name = momentum == 5 and _ "Unbroken Charge" or _ "Momentum"\n'
        '                local label = stringx.vformat(_ "$skill: $moves MP, 1 attack", { skill = name, moves = killer.moves })\n'
        '                caption = caption and (tostring(label) .. "\\n" .. caption) or label\n'
        '                color = "135,215,255"\n'
        "            end\n"
        "        end\n"
        "        if caption then\n"
        "            actions.floating_text { x = killer.x, y = killer.y, text = caption, color = color }\n"
        "        end\n"
        "    end\n",
    )


def stage_economy_playtest(profile: Path) -> Path:
    """Stage an isolated Wesnoth profile with all three economy playtest variants."""
    addon = profile / "userdata/data/add-ons/wesnoth_moba"
    (addon / "scenarios").mkdir(parents=True)
    for name in ("_main.cfg", "eras", "gui", "images", "maps", "units", "dev"):
        (addon / name).symlink_to(ROOT / name)
    for scenario in (ROOT / "scenarios").glob("*.cfg"):
        (addon / "scenarios" / scenario.name).symlink_to(scenario)
    for info in VARIANTS.values():
        cfg = info["cfg"]
        (addon / cfg).write_bytes((ROOT / "dev" / cfg).read_bytes())
    shutil.copytree(ROOT / "lua", addon / "lua")
    _wire_main_trial_hooks(addon)
    return addon


def parse_ai_sides(raw: str | None) -> set[int]:
    if not raw:
        return set()
    sides: set[int] = set()
    for part in raw.split(","):
        part = part.strip()
        if not part:
            continue
        side = int(part)
        if side < 1 or side > 6:
            raise argparse.ArgumentTypeError(f"AI side must be in 1..6, got {side}")
        sides.add(side)
    return sides


def build_launch_command(
    profile: Path,
    variant: str,
    match_format: str,
    ai_sides: set[int],
    lobby: bool = False,
) -> list[str]:
    cmd = ["wesnoth", *profile_options(profile)]
    if lobby:
        return cmd
    scenario_id = VARIANTS[variant]["scenario_id"]
    active = set(FORMAT_ACTIVE_SIDES[match_format])
    unknown_ai = ai_sides - active
    if unknown_ai:
        raise ValueError(
            f"--ai-sides {sorted(unknown_ai)} are inactive in --format {match_format} "
            f"(active sides: {sorted(active)})"
        )
    cmd.extend(["--multiplayer", "--scenario", scenario_id, "--era", "Crownstone_Pass_Era"])
    for side in range(1, 7):
        if side not in active:
            controller = "null"
        elif side in ai_sides:
            controller = "ai"
        else:
            controller = "human"
        cmd.extend(["--controller", f"{side}:{controller}"])
    return cmd


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--variant",
        choices=tuple(VARIANTS.keys()),
        default="main",
        help="playtest variant to launch (default: main)",
    )
    parser.add_argument(
        "--format",
        dest="match_format",
        choices=tuple(FORMAT_ACTIVE_SIDES.keys()),
        default="1v1",
        help="active hero slots: 1v1 (sides 1-2), 2v2 (1-4), or 3v3 (1-6) (default: 1v1)",
    )
    parser.add_argument(
        "--ai-sides",
        default="",
        help="comma-separated active hero sides to set to AI (e.g. 2 or 2,4,6)",
    )
    parser.add_argument(
        "--lobby",
        action="store_true",
        help="open Wesnoth main menu in the isolated profile to pick variants and slots in the UI",
    )
    parser.add_argument(
        "--print-command",
        action="store_true",
        help="print the Wesnoth launch command and exit without starting the GUI",
    )
    args = parser.parse_args()
    ai_sides = parse_ai_sides(args.ai_sides)

    with TemporaryDirectory(prefix="crownstone-econ-playtest-") as temp_dir:
        profile = Path(temp_dir)
        stage_economy_playtest(profile)
        cmd = build_launch_command(profile, args.variant, args.match_format, ai_sides, lobby=args.lobby)
        if args.print_command:
            print(" ".join(cmd))
            return 0
        print(f"Launching {VARIANTS[args.variant]['label']} ({args.match_format}) in isolated profile...")
        return subprocess.call(cmd)


if __name__ == "__main__":
    raise SystemExit(main())
