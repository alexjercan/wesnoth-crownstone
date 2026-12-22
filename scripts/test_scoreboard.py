"""Run the Crownstone scoreboard engine test, including Wesnoth replay validation."""

from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
TEST_ADDON = """
[binary_path]
    path=data/add-ons/wesnoth-crownstone
[/binary_path]
[units]
    {~add-ons/wesnoth-crownstone/units}
[/units]
"""
TEST_EVENTS = """
    # Keep the stock RCA AI and the fixed draft. These checks script the heroes themselves.
    [event]
        name=prestart
        [set_variable]
            name=cp_hero_ai_off
            value=yes
        [/set_variable]
    [/event]
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/scoreboard.lua")>>
    [/lua]
    [event]
        name=turn refresh
        first_time_only=no
        [cp_test_scoreboard]
        [/cp_test_scoreboard]
    [/event]
"""

with TemporaryDirectory(prefix="crownstone-scoreboard-") as temp_dir:
    temp = Path(temp_dir)
    userdata = temp / "userdata"
    addon = userdata / "data" / "add-ons" / "wesnoth-crownstone"
    addon.mkdir(parents=True)
    for name in ("gui", "images", "lua", "maps", "tests", "units"):
        (addon / name).symlink_to(ROOT / name)
    scenario = (ROOT / "scenarios/Crownstone_Pass.cfg").read_text(encoding="utf-8")
    scenario = scenario.replace("[multiplayer]", "[test]\n    is_unit_test=yes")
    scenario = scenario.replace("[/multiplayer]", TEST_EVENTS + "[/test]")
    scenario = scenario.replace("id=Crownstone_Pass", "id=cp_scoreboard_test")
    scenario = scenario.replace("    theme=CP_Equipment\n", "")
    scenario = scenario.replace("    turns=-1", "    turns=6")
    # Draft without a UI. Keep slots 5 and 6 empty and army slots at 7 and 8.
    scenario = scenario.replace("controller=human", "controller=ai\n        no_leader=yes")
    for side, slot in ((5, 'sw ( _ "Southwest") red'), (6, 'ne ( _ "Northeast") blue')):
        scenario = scenario.replace(f"{{CP_PLAYER {side} {slot}}}", f"""[side]
        side={side}
        controller=null
        no_leader=yes
    [/side]""")
    (addon / "_main.cfg").write_text(TEST_ADDON + scenario, encoding="utf-8")
    result = subprocess.run(
        ["wesnoth", "--nocache", "--userdata-dir", str(userdata),
         "--userconfig-dir", str(temp / "config"), "--usercache-dir", str(temp / "cache"),
         "--unit", "cp_scoreboard_test", "--log-strict", "error", "--log-none=halo"],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=60,
    )
    shop_strikes = re.findall(r"Crownstone shop replay strikes: ([\d,]+)", result.stdout)
    chain_bounces = re.findall(r"Crownstone Chain Arrow replay bounces: ([\d,]+)", result.stdout)
    stat_totals = re.findall(r"Crownstone stat totals: ([\d,;]+)", result.stdout)
    if (result.returncode or result.stdout.count("Crownstone scoreboard checks passed") != 2
            or result.stdout.count("Crownstone match result UI checks passed") != 2
            or len(stat_totals) != 2 or stat_totals[0] != stat_totals[1]
            or len(shop_strikes) != 2 or shop_strikes[0] != shop_strikes[1]
            or len(chain_bounces) != 2 or chain_bounces[0] != chain_bounces[1]):
        raise SystemExit(result.stdout)
    print("Crownstone scoreboard, match result UI, shop, and Chain Arrow engine and replay tests passed.")
