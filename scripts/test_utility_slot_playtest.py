"""Headless engine, replay, and 800x600 GUI verification for the isolated Utility slot playtest (todo #449)."""

from __future__ import annotations

import argparse
from contextlib import contextmanager
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import time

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
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/utility_slot_playtest.lua")>>
    [/lua]
    [event]
        name=turn refresh
        first_time_only=no
        [cp_test_utility_slot_playtest]
        [/cp_test_utility_slot_playtest]
    [/event]
"""

GUI_EVENTS = """
    # Keep the stock RCA AI. These checks script the economy themselves.
    [event]
        name=prestart
        [set_variable]
            name=cp_hero_ai_off
            value=yes
        [/set_variable]
    [/event]
    [event]
        name=side 1 turn 1 refresh
        [lua]
            code=<<
                local root = "~add-ons/wesnoth-crownstone/lua/"
                local shop = wesnoth.require(root .. "shop.lua")
                local ui = wesnoth.require(root .. "shop_ui.lua")
                local effects = wesnoth.require(root .. "shop_effects.lua")
                local inspect = wesnoth.require(root .. "inspect_unit.lua")
                local player = wesnoth.sides[1]
                local hero = assert(wesnoth.units.find_on_map { side = 1, canrecruit = true }[1])

                local function mark(text)
                    wesnoth.log("warning", "UTIL_GUI " .. text, true)
                end

                hero.variables.cp_shop_inventory = {
                    slot1 = "cp254-blade",
                    slot2 = "cp254-wooden-shield",
                    slot3 = "cp254-keen-fang",
                }
                effects.refresh(hero)
                player.gold = 60

                -- Stage 1: Open shop with 3 general slots full, Utility slot empty.
                -- Show Utility-eligible Marching Boots (row 1) -> Destination: Utility slot,
                -- then non-Utility Wooden Shield (row 2) / Blade (row 3) -> General slots full (Utility slot only),
                -- then Padded Vest (row 7) -> General slots full (Utility slot only),
                -- then buy Marching Boots into Utility slot 4 via Enter/Buy.
                local ok, reason = shop.interact(hero.id, function(view)
                    mark("OPEN shop_buy_utility")
                    return ui.choose(view)
                end)
                assert(ok, "Expected utility slot purchase to succeed, got " .. tostring(reason))
                effects.refresh(hero)
                local inv = shop.inventory(hero)
                assert(inv[4] == "cp254-marching-boots", "Expected Marching Boots in slot 4, got " .. tostring(inv[4]))
                mark("PASS shop_buy_utility")

                -- Stage 2: Open shop again with all 4 slots filled so screenshot shows 4 filled slots,
                -- then press Escape to cancel cleanly.
                ok, reason = shop.interact(hero.id, function(view)
                    mark("OPEN shop_four_filled")
                    return ui.choose(view)
                end)
                assert(not ok and reason == "cancelled", "Expected cancel on 4-filled shop")
                mark("PASS shop_four_filled")

                -- Stage 3: Open Inspect Unit with 4 equipped items.
                mark("OPEN inspect_four_filled")
                inspect.show(hero, shop, 0)
                mark("PASS inspect_four_filled")

                -- Stage 4: Open Inspect Unit with empty Utility slot, then re-equip all 4 items
                -- so the live map and sidebar render all 4 badges.
                assert(shop.sell(hero.id, 4, "cp254-marching-boots"))
                effects.refresh(hero)
                mark("OPEN inspect_empty_utility")
                inspect.show(hero, shop, 0)
                mark("PASS inspect_empty_utility")

                player.gold = 20
                assert(shop.apply(hero.id, "cp254-marching-boots"))
                effects.refresh(hero)
                wesnoth.interface.scroll_to_hex(hero.x, hero.y, true)
                wesnoth.interface.highlight_hex(hero.x, hero.y)
                mark("ALL_GUI_PASSED")
            >>
        [/lua]
    [/event]
"""


def check_public_exclusion() -> None:
    """Verify Crownstone_Pass_Utility_Slot does not exist in a normal public profile."""
    scenario_id = VARIANTS["utility"]["scenario_id"]
    with TemporaryDirectory(prefix="crownstone-util-public-") as temp_dir:
        profile = Path(temp_dir)
        addon = profile / "userdata/data/add-ons/wesnoth-crownstone"
        addon.parent.mkdir(parents=True)
        addon.symlink_to(ROOT)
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
            raise RuntimeError(f"Public profile unexpectedly loaded or errored on {scenario_id}:\n{result.stdout}")
    print("PASS public_exclusion: normal Wesnoth profile cannot load Crownstone_Pass_Utility_Slot")


def check_launcher_cli() -> None:
    dummy = Path("/tmp/dummy-profile")
    cmd_1v1 = build_launch_command(dummy, "utility", "1v1", set())
    assert "Crownstone_Pass_Utility_Slot" in cmd_1v1
    assert "1:human" in cmd_1v1 and "2:human" in cmd_1v1 and "3:null" in cmd_1v1

    cmd_3v3 = build_launch_command(dummy, "utility", "3v3", {2, 4, 6})
    assert "Crownstone_Pass_Utility_Slot" in cmd_3v3
    assert "2:ai" in cmd_3v3 and "4:ai" in cmd_3v3 and "6:ai" in cmd_3v3
    print("PASS launcher_cli: --variant utility 1v1/3v3 and --ai-sides verified")


def run_engine_check() -> None:
    with TemporaryDirectory(prefix="crownstone-util-engine-") as temp_dir:
        profile = Path(temp_dir)
        addon = stage_economy_playtest(profile)
        (addon / "tests").symlink_to(ROOT / "tests")

        cfg_path = addon / VARIANTS["utility"]["cfg"]
        scenario = cfg_path.read_text(encoding="utf-8")
        scenario = scenario.replace("    theme=CP_Equipment\n", "")
        assert scenario.count("[/multiplayer]") == 1
        cfg_path.write_text(
            scenario.replace("[/multiplayer]", TEST_EVENTS + "[/multiplayer]"),
            encoding="utf-8",
        )

        result = subprocess.run(
            [
                "wesnoth", "--nogui", *profile_options(profile),
                "--multiplayer", "--scenario", VARIANTS["utility"]["scenario_id"],
                "--era", "Crownstone_Pass_Era", "--turns", "4",
                "--controller", "1:ai", "--controller", "2:ai",
                "--controller", "3:null", "--controller", "4:null",
                "--controller", "5:null", "--controller", "6:null",
            ],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=90,
        )
        if result.returncode or "CP_UTIL_TEST|ALL_PASSED" not in result.stdout or has_engine_error(result.stdout):
            raise RuntimeError(f"Utility slot engine check failed:\n{result.stdout}")

        passed = [
            line.split("CP_UTIL_TEST|", 1)[1]
            for line in result.stdout.splitlines()
            if "CP_UTIL_TEST|" in line
        ]
        print(f"PASS engine (Crownstone_Pass_Utility_Slot): {len(passed)} checks passed ({', '.join(passed)})")


def run_replay_check() -> None:
    """Run Wesnoth --unit test to validate replay determinism across 4-slot buy/craft/sell/respawn."""
    with TemporaryDirectory(prefix="crownstone-util-replay-") as temp_dir:
        profile = Path(temp_dir)
        addon = stage_economy_playtest(profile)
        (addon / "tests").symlink_to(ROOT / "tests")

        # Wrap the utility scenario inside a [test] block in _main.cfg so wesnoth --unit runs + replays it.
        main_cfg = addon / "_main.cfg"
        main_cfg.unlink()
        base_scenario = (addon / "scenarios/Crownstone_Pass.cfg").read_text(encoding="utf-8")
        util_scenario = (addon / VARIANTS["utility"]["cfg"]).read_text(encoding="utf-8")

        # Extract macro definitions from Crownstone_Pass.cfg (everything before [multiplayer]).
        macros_prefix = base_scenario.split("[multiplayer]", 1)[0]
        test_scenario = util_scenario
        test_scenario = test_scenario.replace("[multiplayer]", "[test]\n    is_unit_test=yes")
        test_scenario = test_scenario.replace("[/multiplayer]", TEST_EVENTS + "[/test]")
        test_scenario = test_scenario.replace("id=Crownstone_Pass_Utility_Slot", "id=cp_utility_slot_replay_test")
        test_scenario = test_scenario.replace("    theme=CP_Equipment\n", "")
        test_scenario = test_scenario.replace("    {CP_MATCH_SETTINGS}", "    {CP_MATCH_SETTINGS}\n    turns=4")
        for side, slot in (
            (3, 'sw ( _ "Southwest") red'),
            (4, 'ne ( _ "Northeast") blue'),
            (5, 'sw ( _ "Southwest") red'),
            (6, 'ne ( _ "Northeast") blue'),
        ):
            test_scenario = test_scenario.replace(
                f"{{CP_PLAYER {side} {slot}}}",
                f"[side]\n        side={side}\n        controller=null\n        no_leader=yes\n    [/side]",
            )
        # Switch player sides 1-2 to AI so --unit runs without UI.
        macros_prefix = macros_prefix.replace("controller=human", "controller=ai\n        no_leader=yes")

        main_cfg.write_text(
            "[binary_path]\n    path=data/add-ons/wesnoth-crownstone\n[/binary_path]\n"
            "[units]\n    {~add-ons/wesnoth-crownstone/units}\n[/units]\n"
            + macros_prefix
            + test_scenario,
            encoding="utf-8",
        )

        result = subprocess.run(
            [
                "wesnoth", *profile_options(profile),
                "--unit", "cp_utility_slot_replay_test", "--log-strict", "error", "--log-none=halo",
            ],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=90,
        )
        pass_count = result.stdout.count("CP_UTIL_TEST|ALL_PASSED")
        if result.returncode or pass_count != 2 or has_engine_error(result.stdout):
            raise RuntimeError(
                f"Utility slot replay check failed (ALL_PASSED count={pass_count}, rc={result.returncode}):\n"
                f"{result.stdout}"
            )
        print("PASS replay (--unit cp_utility_slot_replay_test): live + replay both passed with --log-strict error")


@contextmanager
def _running(command, **kwargs):
    with subprocess.Popen(command, **kwargs) as process:
        try:
            yield process
        finally:
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()


def _wait_for(condition, description: str, timeout: float = 30.0):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        result = condition()
        if result:
            return result
        time.sleep(0.1)
    raise RuntimeError(f"Timed out waiting for {description}")


def run_gui_800x600(output_dir: Path | None) -> None:
    """Validate 4-slot shop and Inspect Unit dialogs at 800x600 using Xvfb + xdotool."""
    with TemporaryDirectory(prefix="crownstone-util-gui-") as temp_dir:
        profile = Path(temp_dir)
        out = output_dir.resolve() if output_dir else (profile / "shots")
        out.mkdir(parents=True, exist_ok=True)
        log_path = out / "wesnoth.log"

        addon = stage_economy_playtest(profile)
        cfg_path = addon / VARIANTS["utility"]["cfg"]
        scenario = cfg_path.read_text(encoding="utf-8")
        assert scenario.count("[/multiplayer]") == 1
        cfg_path.write_text(
            scenario.replace("[/multiplayer]", GUI_EVENTS + "[/multiplayer]"),
            encoding="utf-8",
        )

        env = {**os.environ, "SDL_AUDIODRIVER": "dummy"}
        display_file = profile / "display"
        with display_file.open("wb") as display, _running(
            ["Xvfb", "-ac", "-displayfd", str(display.fileno()), "-screen", "0", "800x600x24"],
            pass_fds=(display.fileno(),),
        ):
            env["DISPLAY"] = ":" + _wait_for(lambda: display_file.read_text().strip(), "Xvfb")
            with log_path.open("w") as log, _running(
                [
                    "wesnoth", "--no-log-to-file", "--windowed", "--resolution", "800x600",
                    *profile_options(profile),
                    "--multiplayer", "--scenario", VARIANTS["utility"]["scenario_id"],
                    "--era", "Crownstone_Pass_Era", "--turns", "2",
                    "--controller", "1:human", "--controller", "2:ai",
                    "--controller", "3:null", "--controller", "4:null",
                    "--controller", "5:null", "--controller", "6:null",
                ],
                env=env, stdout=log, stderr=log,
            ) as engine:
                def marker(text: str) -> bool:
                    content = log_path.read_text()
                    if engine.poll() is not None or "error scripting/lua" in content:
                        raise RuntimeError(f"GUI engine failed. See {log_path}:\n{content}")
                    return "UTIL_GUI " + text in content

                def xdo(*args: str) -> str:
                    return subprocess.check_output(["xdotool", *args], env=env, text=True)

                def shot(label: str) -> None:
                    time.sleep(0.5)
                    subprocess.run(
                        ["magick", "import", "-window", "root", str(out / f"{label}.png")],
                        env=env, check=True,
                    )

                # Dismiss Hero Draft dialog as soon as it opens, until 4-slot shop opens.
                deadline = time.monotonic() + 30.0
                while not marker("OPEN shop_buy_utility"):
                    if time.monotonic() > deadline:
                        shot("timeout-waiting-for-shop")
                        raise RuntimeError("Timed out waiting for 4-slot shop dialog")
                    try:
                        xdo("key", "Return")
                    except subprocess.CalledProcessError:
                        pass
                    time.sleep(0.8)

                geometry = xdo("getwindowfocus", "getwindowgeometry")
                if "Geometry: 800x600" not in geometry:
                    raise RuntimeError(f"Unexpected window geometry: {geometry}")
                time.sleep(0.5)
                # Row 1 is Marching Boots (Utility eligible, Destination: Utility slot).
                shot("01-shop-utility-eligible")
                # Move down 6 rows to Padded Vest (row 7) to show "General slots full (Utility slot only)".
                xdo("key", "--repeat", "6", "--delay", "50", "Down")
                shot("02-shop-general-full-blocked")
                # Clicking disabled Buy must not close the dialog.
                xdo("mousemove", "585", "533", "click", "1")
                time.sleep(0.25)
                if marker("PASS shop_buy_utility"):
                    raise RuntimeError("Disabled Buy closed the dialog on non-Utility item")
                # Move back up 6 rows to Marching Boots and click Buy into Utility slot 4.
                xdo("key", "--repeat", "6", "--delay", "50", "Up")
                time.sleep(0.25)
                xdo("mousemove", "585", "533", "click", "1")
                _wait_for(lambda: marker("PASS shop_buy_utility"), "utility slot purchase")

                _wait_for(lambda: marker("OPEN shop_four_filled"), "4-filled shop dialog")
                shot("03-shop-four-filled")
                xdo("key", "Escape")
                _wait_for(lambda: marker("PASS shop_four_filled"), "4-filled shop cancel")

                _wait_for(lambda: marker("OPEN inspect_four_filled"), "Inspect Unit (4 filled)")
                shot("04-inspect-four-filled")
                xdo("key", "Escape")
                _wait_for(lambda: marker("PASS inspect_four_filled"), "Inspect Unit close")

                _wait_for(lambda: marker("OPEN inspect_empty_utility"), "Inspect Unit (empty Utility)")
                shot("05-inspect-empty-utility")
                xdo("key", "Escape")
                _wait_for(lambda: marker("ALL_GUI_PASSED"), "all GUI checks")
                time.sleep(0.8)
                shot("06-map-and-sidebar-4-items")
                print(f"PASS gui_800x600: 4-slot shop, Inspect Unit, and map/sidebar verified at 800x600 (shots: {out})")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--skip-gui", action="store_true", help="skip the Xvfb 800x600 GUI check")
    parser.add_argument("--gui-output", type=Path, help="directory to save 800x600 GUI screenshots")
    args = parser.parse_args()

    check_launcher_cli()
    check_public_exclusion()
    run_engine_check()
    run_replay_check()
    if not args.skip_gui:
        run_gui_800x600(args.gui_output)
    print("All isolated Crownstone Pass Utility slot playtest checks passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
