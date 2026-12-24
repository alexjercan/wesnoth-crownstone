"""Drive Shop #352 on Wesnoth 1.18 with Xvfb, xdotool and ImageMagick.

Example: python3 tests/shop_native_352.py --output /tmp/shop-native --resolution 800x600
"""

import argparse
from contextlib import contextmanager
import os
from pathlib import Path
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
ADDON_FILES = ("_main.cfg", "eras", "gui", "images", "lua", "maps", "units")
# Screenshot-derived hit targets with a 1:1 engine scale and no window manager.
TARGETS = {
    "800x600": {"buy": (587, 556), "sell_first": (142, 510), "catalog": (148, 125), "details": (665, 370)},
    "1280x900": {"buy": (923, 790), "sell_first": (265, 741), "catalog": (260, 190), "details": (980, 500)},
}
FIXTURE = '''
[multiplayer]
    id=CP_Shop_Native_352
    name="Shop #352 Native Fixture"
    map_file="~add-ons/wesnoth-crownstone/maps/Crownstone_Pass.map"
    victory_when_enemies_defeated=no
    [side]
        side=1
        controller=human
        team_name=sw
        no_leader=yes
    [/side]
    [side]
        side=2
        controller=null
        team_name=ne
        no_leader=yes
    [/side]
    [event]
        name=prestart
        [lua]
            code=<<
                local loc = wesnoth.current.map.special_locations.sw_fountain
                local hero = wesnoth.units.create {
                    type = "CP_Hero_Vanguard", side = 1, canrecruit = true,
                    id = "cp_shop_native_hero", random_traits = false,
                }
                hero.variables.cp_hero = true
                wesnoth.units.to_map(hero, loc[1], loc[2])
            >>
        [/lua]
    [/event]
    [event]
        name=turn 1
        [end_turn]
        [/end_turn]
    [/event]
    [event]
        name=side 1 turn 2
        [lua]
            code=<<
                local root = "~add-ons/wesnoth-crownstone/lua/"
                local shop = wesnoth.require(root .. "shop.lua")
                local ui = wesnoth.require(root .. "shop_ui.lua")
                local player = wesnoth.sides[1]
                local hero = assert(wesnoth.units.get("cp_shop_native_hero"))
                local shield, rivet, orb = "cp254-wooden-shield", "cp254-iron-rivet", "cp254-iron-orb"
                local bulwark = "cp254-bulwark-shield"
                hero.variables.cp_shop_inventory = { slot1 = shield, slot2 = rivet, slot3 = orb }
                player.gold = 11

                local function mark(text)
                    wesnoth.log("warning", "SHOP_NATIVE " .. text, true)
                end
                local function check(stage, gold, first, second, third)
                    local inventory = shop.inventory(hero)
                    assert(player.gold == gold, stage .. ": wrong gold " .. player.gold)
                    assert(inventory[1] == first and inventory[2] == second and inventory[3] == third,
                        stage .. ": wrong inventory " .. table.concat({tostring(inventory[1]),
                            tostring(inventory[2]), tostring(inventory[3])}, ","))
                    mark("PASS " .. stage)
                end

                mark("OPEN blocked")
                ui.open(assert(shop.status(hero.id)), function()
                    error("Blocked offer submitted a transaction")
                end)
                check("blocked", 11, shield, rivet, orb)
                player.gold = 12

                local actions = {
                    { "combine", 0, bulwark },
                    { "sell", 26 },
                    { "buy", 6, shield },
                }
                local count = 0
                mark("OPEN transactions")
                ui.open(assert(shop.status(hero.id)), function(choice)
                    local ok, reason = shop.transact(hero.id, choice)
                    assert(ok, tostring(reason))
                    count = count + 1
                    local result = assert(actions[count], "Unexpected transaction")
                    check(table.unpack(result, 1, 5))
                    return shop.status(hero.id)
                end)
                assert(count == #actions, "Transaction session closed early")
                check("final", 6, shield, nil, nil)
            >>
        [/lua]
    [/event]
[/multiplayer]
'''


@contextmanager
def running(command, **kwargs):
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


def stage(profile):
    addon = profile / "data/add-ons/wesnoth-crownstone"
    (addon / "scenarios").mkdir(parents=True)
    for path in ADDON_FILES:
        (addon / path).symlink_to(ROOT / path)
    (addon / "scenarios/shop_native_352.cfg").write_text(FIXTURE)


def wait_for(condition, description, timeout=30):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        result = condition()
        if result:
            return result
        time.sleep(0.1)
    raise RuntimeError(f"Timed out waiting for {description}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--resolution", choices=TARGETS, default="800x600")
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    log_path = output / "wesnoth.log"
    with tempfile.TemporaryDirectory(prefix="shop-native-352-") as name:
        profile = Path(name)
        stage(profile)
        env = {**os.environ, "SDL_AUDIODRIVER": "dummy"}
        display_file = profile / "display"
        with display_file.open("wb") as display, running(
            ["Xvfb", "-ac", "-displayfd", str(display.fileno()), "-screen", "0", args.resolution + "x24"],
            pass_fds=(display.fileno(),),
        ):
            env["DISPLAY"] = ":" + wait_for(lambda: display_file.read_text().strip(), "Xvfb")
            with log_path.open("w") as log, running([
                "wesnoth", "--no-log-to-file", "--nocache", "--windowed", "--resolution", args.resolution,
                "--userdata-dir", name, "--userconfig-dir", str(profile / "config"),
                "--usercache-dir", str(profile / "cache"), "--multiplayer", "--scenario", "CP_Shop_Native_352",
                "--era", "Crownstone_Pass_Era", "--turns", "3", "--controller", "1:human", "--controller", "2:null",
            ], env=env, stdout=log, stderr=log) as engine:
                def marker(text):
                    content = log_path.read_text()
                    if engine.poll() is not None or "error scripting/lua" in content:
                        raise RuntimeError(f"Engine failed. See {log_path}")
                    return "SHOP_NATIVE " + text in content

                def xdo(*command):
                    return subprocess.check_output(["xdotool", *command], env=env, text=True)

                def shot(label):
                    time.sleep(0.6)
                    subprocess.run(["magick", "import", "-window", "root", str(output / f"{label}.png")],
                                   env=env, check=True)

                def target(name, button="1"):
                    x, y = TARGETS[args.resolution][name]
                    xdo("mousemove", str(x), str(y), "click", button)

                def select_bulwark():
                    # Production catalog order: start at Marching Boots, move to row 21.
                    xdo("key", "--repeat", "20", "--delay", "45", "Down")

                def blocked_buy():
                    target("buy")
                    time.sleep(0.25)
                    if marker("PASS blocked"):
                        raise RuntimeError("Disabled Buy closed the dialog")

                try:
                    wait_for(lambda: marker("OPEN blocked"), "initial native dialog")
                    geometry = xdo("getwindowfocus", "getwindowgeometry")
                    (output / "window.txt").write_text(geometry)
                    if f"Geometry: {args.resolution}" not in geometry:
                        raise RuntimeError(f"Unexpected engine size: {geometry}")
                    # Wait for the first dialog frame before attempting the disabled button.
                    time.sleep(0.6)
                    blocked_buy()
                    shot("01-inventory-full")
                    select_bulwark()
                    blocked_buy()
                    shot("02-insufficient-gold")
                    xdo("key", "Escape")
                    wait_for(lambda: marker("PASS blocked"), "blocked cancel")
                    wait_for(lambda: marker("OPEN transactions"), "transaction session")
                    time.sleep(0.6)
                    select_bulwark()
                    shot("03-combine")
                    if args.resolution == "800x600":
                        target("details", "5")
                        shot("04-combine-scrolled")
                    target("buy")
                    wait_for(lambda: marker("PASS combine"), "combine purchase")
                    shot("05-after-combine")
                    target("sell_first")
                    wait_for(lambda: marker("PASS sell"), "first slot sale")
                    time.sleep(0.6)
                    target("catalog")
                    xdo("key", "--repeat", "41", "--delay", "20", "Up")
                    xdo("key", "Down")
                    shot("06-after-sale-shield-selected")
                    target("buy")
                    wait_for(lambda: marker("PASS buy"), "ordinary shield purchase")
                    shot("07-after-buy")
                    xdo("key", "Escape")
                    wait_for(lambda: marker("PASS final"), "final cancel")
                    print(f"Native Shop transactions passed: {output}")
                except RuntimeError:
                    shot("failure")
                    raise


if __name__ == "__main__":
    main()
