"""Headless engine verification for the isolated Crownstone Pass economy playtest (todo #448)."""

from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

from dev_1v1 import ROOT, profile_options
from dev_economy_playtest import VARIANTS, build_launch_command, stage_economy_playtest
from engine_log import has_engine_error

TEST_EVENTS = """
    # Keep the stock RCA AI. These checks script the economy themselves.
    [event]
        name=prestart
        [set_variable]
            name=cp_hero_ai_off
            value=yes
        [/set_variable]
    [/event]
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/economy_playtest.lua")>>
    [/lua]
    [event]
        name=turn refresh
        first_time_only=no
        [cp_test_economy_playtest]
        [/cp_test_economy_playtest]
    [/event]
"""


def check_public_exclusion() -> None:
    """Verify none of the isolated playtest scenarios exist in a normal public profile."""
    with TemporaryDirectory(prefix="crownstone-econ-public-") as temp_dir:
        profile = Path(temp_dir)
        addon = profile / "userdata/data/add-ons/wesnoth-crownstone"
        addon.parent.mkdir(parents=True)
        addon.symlink_to(ROOT)
        for variant, info in VARIANTS.items():
            scenario_id = info["scenario_id"]
            result = subprocess.run(
                [
                    "wesnoth", "--nogui", *profile_options(profile),
                    "--multiplayer", "--scenario", scenario_id,
                    "--era", "Crownstone_Pass_Era", "--turns", "1",
                    "--controller", "1:ai", "--controller", "2:ai",
                ],
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=60,
            )
            missing_msg = f"Could not find [multiplayer] '{scenario_id}'"
            if missing_msg not in result.stdout or has_engine_error(result.stdout):
                raise RuntimeError(
                    f"Public profile unexpectedly loaded or errored on {variant} ({scenario_id}):\n{result.stdout}"
                )
    print("PASS public_exclusion: normal Wesnoth profile cannot load any economy playtest scenario")


def check_launcher_commands() -> None:
    """Verify launcher CLI command generation for 1v1, 2v2, 3v3, AI sides, and lobby mode."""
    dummy = Path("/tmp/dummy-profile")
    cmd_1v1 = build_launch_command(dummy, "baseline", "1v1", set())
    assert "Crownstone_Pass_Economy_Baseline" in cmd_1v1
    assert "1:human" in cmd_1v1 and "2:human" in cmd_1v1 and "3:null" in cmd_1v1 and "6:null" in cmd_1v1

    cmd_3v3 = build_launch_command(dummy, "main", "3v3", {2, 4, 6})
    assert "Crownstone_Pass_Economy_Main" in cmd_3v3
    assert "1:human" in cmd_3v3 and "3:human" in cmd_3v3 and "5:human" in cmd_3v3
    assert "2:ai" in cmd_3v3 and "4:ai" in cmd_3v3 and "6:ai" in cmd_3v3

    cmd_inc1 = build_launch_command(dummy, "income1", "2v2", {4})
    assert "Crownstone_Pass_Economy_Income1" in cmd_inc1
    assert "4:ai" in cmd_inc1 and "5:null" in cmd_inc1 and "6:null" in cmd_inc1

    cmd_lobby = build_launch_command(dummy, "main", "1v1", set(), lobby=True)
    assert "--multiplayer" not in cmd_lobby and "--scenario" not in cmd_lobby
    assert "income2" not in VARIANTS and set(VARIANTS.keys()) == {
        "baseline", "main", "income1", "utility"
    }, "No +2 rollout variant allowed"
    print("PASS launcher_cli: 1v1/2v2/3v3, AI overrides, lobby mode, and no +2 variant verified")


def run_variant_check(variant: str) -> str:
    with TemporaryDirectory(prefix=f"crownstone-econ-test-{variant}-") as temp_dir:
        profile = Path(temp_dir)
        addon = stage_economy_playtest(profile)
        (addon / "tests").symlink_to(ROOT / "tests")

        if variant == "public_in_profile":
            scenario_id = "Crownstone_Pass"
            cfg_path = addon / "scenarios/Crownstone_Pass.cfg"
            scenario = cfg_path.read_text(encoding="utf-8")
            cfg_path.unlink()  # replace symlink with copy in temp profile
        else:
            scenario_id = VARIANTS[variant]["scenario_id"]
            cfg_path = addon / VARIANTS[variant]["cfg"]
            scenario = cfg_path.read_text(encoding="utf-8")

        scenario = scenario.replace("    theme=CP_Equipment\n", "")
        assert scenario.count("[/multiplayer]") == 1
        cfg_path.write_text(
            scenario.replace("[/multiplayer]", TEST_EVENTS + "[/multiplayer]"),
            encoding="utf-8",
        )

        # Run 3v3 (all 6 hero slots active) for main; 2v1/3-slot for controls to test assists too.
        controllers = (
            [arg for s in range(1, 7) for arg in ("--controller", f"{s}:ai")]
            if variant == "main"
            else [
                "--controller", "1:ai", "--controller", "2:ai",
                "--controller", "3:ai", "--controller", "4:null",
                "--controller", "5:null", "--controller", "6:null",
            ]
        )
        result = subprocess.run(
            [
                "wesnoth", "--nogui", *profile_options(profile),
                "--multiplayer", "--scenario", scenario_id,
                "--era", "Crownstone_Pass_Era", "--turns", "3",
                *controllers,
            ],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=90,
        )
        expected_tag = "public" if variant == "public_in_profile" else variant
        done_marker = f"CP_ECON_TEST|{expected_tag}|ALL_PASSED"
        if result.returncode or done_marker not in result.stdout or has_engine_error(result.stdout):
            raise RuntimeError(f"Economy playtest check '{variant}' failed:\n{result.stdout}")

        passed = [
            line.split("CP_ECON_TEST|", 1)[1]
            for line in result.stdout.splitlines()
            if "CP_ECON_TEST|" in line
        ]
        return f"PASS {variant} ({scenario_id}): {len(passed)} checks passed"


def main() -> int:
    check_launcher_commands()
    check_public_exclusion()
    targets = ("main", "baseline", "income1", "public_in_profile")
    with ThreadPoolExecutor(max_workers=4) as pool:
        futures = [pool.submit(run_variant_check, t) for t in targets]
        for fut in futures:
            print(fut.result())
    print("All isolated Crownstone Pass economy playtest checks passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
