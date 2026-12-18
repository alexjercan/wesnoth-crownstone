"""Run the Crownstone Pass scenario in a temporary Wesnoth profile."""

from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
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
        code=<<wesnoth.dofile("~add-ons/wesnoth_moba/tests/scenario_smoke.lua")>>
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

with TemporaryDirectory(prefix="crownstone-smoke-") as temp_dir:
    temp = Path(temp_dir)
    userdata = temp / "userdata"
    addon = userdata / "data" / "add-ons" / "wesnoth_moba"
    (addon / "scenarios").mkdir(parents=True)
    for name in ("_main.cfg", "eras", "gui", "images", "lua", "maps", "tests", "units"):
        (addon / name).symlink_to(ROOT / name)
    path = Path("scenarios/Crownstone_Pass.cfg")
    scenario = (ROOT / path).read_text(encoding="utf-8")
    # --nogui uses the null theme. A scenario theme would override it and try
    # to load sidebar textures without a renderer.
    scenario = scenario.replace("    theme=CP_Equipment\n", "")
    assert scenario.count("[/multiplayer]") == 1
    refresh = "    [event]\n        name=turn refresh\n"
    assert scenario.count(refresh) == 1
    scenario = scenario.replace(refresh, BEFORE_REFRESH + refresh)
    (addon / path).write_text(scenario.replace("[/multiplayer]", TEST_EVENTS + "[/multiplayer]"), encoding="utf-8")
    result = subprocess.run(
        ["wesnoth", "--nogui", "--nocache", "--userdata-dir", str(userdata),
         "--userconfig-dir", str(temp / "config"), "--usercache-dir", str(temp / "cache"),
         "--multiplayer", "--scenario", "Crownstone_Pass", "--era", "Crownstone_Pass_Era", "--turns", "26",
         "--controller", "1:ai", "--controller", "2:ai", "--controller", "3:null",
         "--controller", "4:null", "--controller", "5:null", "--controller", "6:null"],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=60,
    )
    if result.returncode or "Crownstone Pass smoke test passed" not in result.stdout or " error " in result.stdout:
        raise SystemExit(result.stdout)
    print("Crownstone Pass smoke test passed.")
