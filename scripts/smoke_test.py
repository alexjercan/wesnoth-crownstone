"""Run the Crownstone Pass scenario in a temporary Wesnoth profile."""

import argparse
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

from dev_1v1 import COMPACT_CFG, COMPACT_ID, ROOT, profile_options, stage_compact

BEFORE_REFRESH = """
    [event]
        name=turn refresh
        first_time_only=no
        [cp_test_before_refresh]
        [/cp_test_before_refresh]
    [/event]
"""
TEST_EVENTS = """
    [lua]
        code=<<
            wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/scenario_smoke.lua")
            -- --nogui cannot close a native Lua dialog. Check that the engine
            -- dispatches the real match result action, without opening a window.
            gui.show_dialog = function(cfg)
                local child = wml.get_child
                local title = child(child(child(child(cfg, "grid"), "row"), "column"), "label")
                assert(tostring(title.label) == "Match Result" and wml.variables.cp_match_result)
                wesnoth.log("warn", "Crownstone match result dispatched")
            end
        >>
    [/lua]
    [event]
        name=turn refresh
        first_time_only=no
        [cp_test_refresh]
        [/cp_test_refresh]
    [/event]
    [event]
        name=side turn end
        first_time_only=no
        [cp_test_end_turn]
        [/cp_test_end_turn]
    [/event]
"""

REWORK_EVENTS = """
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/hero_rework_match.lua")>>
    [/lua]
    [event]
        name=turn refresh
        first_time_only=no
        [cp_test_hero_rework]
        [/cp_test_hero_rework]
    [/event]
"""
GRANT_XP_EVENT = """
    [event]
        name=cp_smoke_grant_xp
        first_time_only=no
        [cp_test_grant_xp]
        [/cp_test_grant_xp]
    [/event]
"""


def check_normal_profile(profile):
    addon = profile / "userdata/data/add-ons/wesnoth-crownstone"
    addon.parent.mkdir(parents=True)
    addon.symlink_to(ROOT)
    result = subprocess.run(
        ["wesnoth", "--nogui", *profile_options(profile), "--multiplayer", "--scenario", COMPACT_ID,
         "--era", "Crownstone_Pass_Era", "--turns", "1", "--controller", "1:ai", "--controller", "2:ai"],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=60,
    )
    # Wesnoth 1.18 reports a missing scenario but can still exit with status 0.
    if f"Could not find [multiplayer] '{COMPACT_ID}'" not in result.stdout or " error " in result.stdout:
        raise SystemExit(result.stdout)
    print("Normal Crownstone profile cannot load the compact scenario")


parser = argparse.ArgumentParser(description=__doc__)
mode = parser.add_mutually_exclusive_group()
mode.add_argument("--hero-rework", action="store_true", help="test hero draft and progression on the standard map")
mode.add_argument("--compact-rework", action="store_true", help="test hero draft and progression on the compact 1v1 map")
parser.add_argument("--public-addon", type=Path, default=ROOT,
                    help="test an unpacked public release instead of the source tree")
args = parser.parse_args()
if args.compact_rework and args.public_addon != ROOT:
    parser.error("--public-addon cannot be used with --compact-rework")
public_addon = args.public_addon.resolve()
acceptance = args.hero_rework or args.compact_rework
scenario_id = COMPACT_ID if args.compact_rework else "Crownstone_Pass"

with TemporaryDirectory(prefix="crownstone-smoke-") as temp_dir:
    profile = Path(temp_dir) / "match"
    if args.compact_rework:
        check_normal_profile(Path(temp_dir) / "normal")
        addon = stage_compact(profile)
        path = COMPACT_CFG
        scenario = (addon / path).read_text(encoding="utf-8")
    else:
        addon = profile / "userdata/data/add-ons/wesnoth-crownstone"
        (addon / "scenarios").mkdir(parents=True)
        for name in ("_main.cfg", "eras", "gui", "images", "lua", "maps", "units"):
            (addon / name).symlink_to(public_addon / name)
        path = Path(f"scenarios/{scenario_id}.cfg")
        scenario = (public_addon / path).read_text(encoding="utf-8")
    (addon / "tests").symlink_to(ROOT / "tests")
    # --nogui uses the null theme. A scenario theme would override it and try
    # to load sidebar textures without a renderer.
    scenario = scenario.replace("    theme=CP_Equipment\n", "")
    assert scenario.count("[/multiplayer]") == 1
    if not acceptance:
        refresh = "    [event]\n        name=turn refresh\n"
        assert scenario.count(refresh) == 1
        scenario = scenario.replace(refresh, BEFORE_REFRESH + refresh)
    events = REWORK_EVENTS if acceptance else TEST_EVENTS
    if args.compact_rework:
        events += GRANT_XP_EVENT
    (addon / path).write_text(scenario.replace("[/multiplayer]", events + "[/multiplayer]"), encoding="utf-8")
    result = subprocess.run(
        ["wesnoth", "--nogui", *profile_options(profile),
         "--multiplayer", "--scenario", scenario_id, "--era", "Crownstone_Pass_Era", "--turns",
         "6" if acceptance else "26",
         "--controller", "1:ai", "--controller", "2:ai", "--controller", "3:null",
         "--controller", "4:null", "--controller", "5:null", "--controller", "6:null"],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=60,
    )
    message = "Crownstone hero rework match test passed" if acceptance else "Crownstone Pass smoke test passed"
    if (result.returncode or message not in result.stdout or " error " in result.stdout
            or (not acceptance and result.stdout.count("Crownstone match result dispatched") != 1)):
        raise SystemExit(result.stdout)
    print(message)
