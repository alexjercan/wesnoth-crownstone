"""Run isolated scheduled-wave tests on both armies in Wesnoth 1.18.8."""

from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
from engine_log import has_engine_error

ROOT = Path(__file__).resolve().parents[1]
SCENARIO = Path("scenarios/Crownstone_Pass.cfg")
REFRESH = "        [cp_refresh]\n        [/cp_refresh]"
SPAWN = "            spawn_wave(side, turn // WAVE_INTERVAL)"
EVENTS = """
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/wave_spawn.lua")>>
    [/lua]
    [event]
        name=pre attack
        first_time_only=no
        [cp_wave_test_pre_attack]
        [/cp_wave_test_pre_attack]
    [/event]
    [event]
        name=attack end
        first_time_only=no
        [cp_wave_test_attack_end]
        [/cp_wave_test_attack_end]
    [/event]
    [event]
        name=side turn end
        first_time_only=no
        [cp_wave_test_finish]
        [/cp_wave_test_finish]
    [/event]
"""


def run(case):
    army, crowded = case
    hero_side = 2 if army == 7 else 1
    scenario = (ROOT / SCENARIO).read_text(encoding="utf-8")
    assert scenario.count(REFRESH) == scenario.count("[/multiplayer]") == 1
    scenario = scenario.replace("    theme=CP_Equipment\n", "")
    scenario = scenario.replace(REFRESH, f"""        [cp_wave_test_before]
            army={army}
            hero_side={hero_side}
            crowded={'yes' if crowded else 'no'}
        [/cp_wave_test_before]
{REFRESH}""")
    scenario = scenario.replace("[/multiplayer]", EVENTS + "[/multiplayer]")

    with TemporaryDirectory(prefix="crownstone-wave-") as temp_dir:
        profile = Path(temp_dir)
        addon = profile / "userdata/data/add-ons/wesnoth-crownstone"
        (addon / "scenarios").mkdir(parents=True)
        for name in ("_main.cfg", "eras", "gui", "images", "maps", "tests", "units"):
            (addon / name).symlink_to(ROOT / name)
        (addon / SCENARIO).write_text(scenario, encoding="utf-8")
        # Bracket the real spawn call. Other refresh work (such as tower pulses)
        # runs normally and is not part of the spawn assertion.
        (addon / "lua").mkdir()
        for path in (ROOT / "lua").iterdir():
            if path.name != "gameplay.lua":
                (addon / "lua" / path.name).symlink_to(path)
                continue
            gameplay = path.read_text(encoding="utf-8")
            assert gameplay.count(SPAWN) == 1
            gameplay = gameplay.replace(SPAWN, f"""            actions.cp_wave_test_snapshot()
{SPAWN}
            actions.cp_wave_test_after()""")
            (addon / "lua" / path.name).write_text(gameplay, encoding="utf-8")
        command = [
            "wesnoth", "--nogui", "--userdata-dir", str(profile / "userdata"),
            "--userconfig-dir", str(profile / "config"), "--usercache-dir", str(profile / "cache"),
            "--multiplayer", "--scenario", "Crownstone_Pass", "--era", "Crownstone_Pass_Era",
            "--turns", "5",
        ]
        for side in range(1, 7):
            command.extend(("--controller", f"{side}:{'ai' if side == hero_side else 'null'}"))
        result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True, timeout=60)

    evidence = ["Wave spawn " + line.split("Wave spawn ", 1)[1]
                for line in result.stdout.splitlines() if "Wave spawn " in line]
    if (result.returncode or has_engine_error(result.stdout) or not evidence
            or not evidence[-1].startswith("Wave spawn passed:")):
        raise SystemExit(f"Army {army}, crowded={crowded}:\n{result.stdout}")
    return "\n".join(evidence)


def main():
    version = subprocess.check_output(["wesnoth", "--version"], text=True)
    if "Battle for Wesnoth 1.18.8" not in version.splitlines():
        raise SystemExit(f"Expected stock Wesnoth 1.18.8, got:\n{version}")
    cases = [(army, crowded) for army in (7, 8) for crowded in (False, True)]
    with ThreadPoolExecutor(max_workers=len(cases)) as pool:
        for evidence in pool.map(run, cases):
            print(evidence)


if __name__ == "__main__":
    main()
