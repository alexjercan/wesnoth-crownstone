"""Verify private Developer Setup in Wesnoth, including engine replay."""

from pathlib import Path
import re
import subprocess
from tempfile import TemporaryDirectory

from dev_1v1 import COMPACT_ID, ROOT, profile_options, stage_compact
from engine_log import has_engine_error

LOAD_TEST = '''
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/developer_setup.lua")>>
    [/lua]
'''
PRIVATE_EVENTS = LOAD_TEST + '''
    [event]
        name=turn refresh
        first_time_only=no
        [cp_test_developer_setup]
        [/cp_test_developer_setup]
    [/event]
'''
PUBLIC_EVENTS = LOAD_TEST + '''
    [event]
        name=start
        [cp_test_public_setup_exclusion]
        [/cp_test_public_setup_exclusion]
    [/event]
'''
STANDARD = ROOT / "scenarios/Crownstone_Pass.cfg"


def run(profile, *args):
    try:
        result = subprocess.run(
            ["wesnoth", *profile_options(profile), *args],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=60,
        )
    except subprocess.TimeoutExpired as exc:
        raise SystemExit((exc.stdout or b"").decode(errors="replace")) from exc
    if result.returncode or has_engine_error(result.stdout):
        raise SystemExit(result.stdout)
    return result.stdout


with TemporaryDirectory(prefix="crownstone-developer-setup-") as temp_dir:
    temp = Path(temp_dir)
    profile = temp / "private"
    addon = stage_compact(profile)
    (addon / "tests").symlink_to(ROOT / "tests")
    compact = (ROOT / f"dev/scenarios/{COMPACT_ID}.cfg").read_text()
    compact = compact.replace("    theme=CP_Equipment\n", "")
    compact = compact.replace("[multiplayer]", "[test]\n    is_unit_test=yes")
    compact = compact.replace("[/multiplayer]", PRIVATE_EVENTS + "[/test]")
    standard = STANDARD.read_text().split("[multiplayer]", 1)[0]
    standard = standard.replace("controller=human", "controller=human\n        no_leader=yes")
    standard = standard.replace("    turns=-1", "    turns=2")
    (addon / "_main.cfg").unlink()
    (addon / "_main.cfg").write_text('''
[binary_path]
    path=data/add-ons/wesnoth-crownstone
[/binary_path]
[units]
    {~add-ons/wesnoth-crownstone/units}
[/units]
''' + standard + compact)
    output = run(profile, "--unit", COMPACT_ID, "--log-strict", "error", "--log-none=halo")
    checks = re.findall(r"Developer Setup side (\d) passed; post-combat HP (\d+/\d+)\.", output)
    if len(checks) != 4 or [side for side, _ in checks] != ["1", "2", "1", "2"] or checks[:2] != checks[2:]:
        raise SystemExit(output)
    print(f"Private engine and replay passed on both sides: {checks[:2]}")

    profile = temp / "public"
    addon = stage_compact(profile)
    (addon / f"scenarios/{COMPACT_ID}.cfg").unlink()
    (addon / "tests").symlink_to(ROOT / "tests")
    scenario = STANDARD.read_text().replace("    theme=CP_Equipment\n", "")
    path = addon / "scenarios" / STANDARD.name
    path.unlink()
    path.write_text(scenario.replace("[/multiplayer]", PUBLIC_EVENTS + "[/multiplayer]"))
    output = run(profile, "--nogui", "--multiplayer", "--scenario", "Crownstone_Pass", "--era", "Crownstone_Pass_Era",
                 "--turns", "1", "--controller", "1:ai", "--controller", "2:ai", "--controller", "3:null",
                 "--controller", "4:null", "--controller", "5:null", "--controller", "6:null")
    if "Public scenario excludes Developer Setup." not in output:
        raise SystemExit(output)
    print("Ordinary public scenario excludes Developer Setup and the XP shortcut.")
