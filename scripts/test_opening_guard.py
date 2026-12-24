"""Verify the first-tower protection through turn 7 on both public maps."""

from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

from dev_1v1 import ROOT, profile_options
from engine_log import has_engine_error

EVENTS = """
    [event]
        name=prestart
        [set_variable]
            name=cp_hero_ai_off
            value=yes
        [/set_variable]
    [/event]
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/opening_guard.lua")>>
    [/lua]
    [event]
        name=turn refresh
        first_time_only=no
        [cp_verify_opening]
        [/cp_verify_opening]
    [/event]
"""


def run(scenario):
    with TemporaryDirectory(prefix="crownstone-opening-") as temp:
        profile = Path(temp)
        addon = profile / "userdata/data/add-ons/wesnoth-crownstone"
        (addon / "scenarios").mkdir(parents=True)
        for name in ("_main.cfg", "eras", "gui", "images", "lua", "maps", "units", "tests"):
            (addon / name).symlink_to(ROOT / name)
        for name in ("Crownstone_Pass", "Crownstone_Pass_Lake"):
            text = (ROOT / f"scenarios/{name}.cfg").read_text().replace("    theme=CP_Equipment\n", "")
            if name == scenario:
                text = text.replace("[/multiplayer]", EVENTS + "[/multiplayer]")
            (addon / f"scenarios/{name}.cfg").write_text(text)
        command = ["wesnoth", "--nogui", *profile_options(profile), "--multiplayer", "--scenario", scenario,
                   "--era", "Crownstone_Pass_Era", "--turns", "8",
                   *(f"--controller={side}:{'ai' if side <= 2 else 'null'}" for side in range(1, 7))]
        result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=180)
    lines = [line.split("wml: ")[-1] for line in result.stdout.splitlines() if "Opening Guard checks passed" in line]
    if result.returncode or has_engine_error(result.stdout) or not lines:
        errors = "\n".join(line for line in result.stdout.splitlines() if "error halo" not in line)
        raise SystemExit(f"{scenario}:\n{errors[-6000:]}")
    return f"{scenario}: {lines[0]}"


if __name__ == "__main__":
    with ThreadPoolExecutor(2) as pool:
        for evidence in pool.map(run, ("Crownstone_Pass", "Crownstone_Pass_Lake")):
            print(evidence)
