"""Run the aura coverage fixture in Wesnoth 1.18.8 on private Xvfb."""

import argparse
import os
from pathlib import Path
import select
from shutil import copyfile, copytree
import subprocess as sp
import time

import record

def stage(out):
    addon = out / "userdata/data/add-ons/wesnoth-crownstone"
    addon.mkdir(parents=True)
    for name in record.INPUTS:
        source = record.ROOT / name
        if source.is_dir():
            copytree(source, addon / name)
        else:
            copyfile(source, addon / name)
    capture = addon / "capture"
    capture.mkdir()
    copyfile(record.FIXTURE / "aura-340-fixture.lua", capture / "aura-340-fixture.lua")
    tiles = [["Gg"] * 24 for _ in range(19)]
    tiles[1][1] = "sw_fountain Gg"
    tiles[1][21] = "ne_fountain Gg"
    rows = [", ".join(row) for row in tiles]
    (addon / "scenarios/CP_Aura_Fixture.cfg").write_text(f'''
[multiplayer]
    id=CP_Aura_Fixture
    name="Aura coverage fixture"
    theme=CP_Equipment
    map_data="{chr(10).join(rows)}"
    victory_when_enemies_defeated=no
    suppress_end_turn_confirmation=yes
    [side]
        side=1
        controller=human
        no_leader=yes
        team_name=west
        share_vision=none
    [/side]
    [side]
        side=2
        controller=human
        no_leader=yes
        team_name=east
        share_vision=none
    [/side]
    [side]
        side=3
        controller=human
        no_leader=yes
        team_name=west
        share_vision=none
    [/side]
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/gameplay.lua")>>
    [/lua]
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/capture/aura-340-fixture.lua")>>
    [/lua]
    [event]
        name=start
        [cp_aura_fixture_start]
        [/cp_aura_fixture_start]
    [/event]
[/multiplayer]
''', encoding="utf-8")
    (out / "config").mkdir()
    (out / "config/preferences").write_text(
        'animate_map=no\ngrid=yes\nidle_anim=no\nunit_standing_animations=no\nfullscreen=no\nshow_tips=no\n'
        'chat_message_aging=1\nscroll_to_leader=no\nturn_bell=no\nconfirm_end_turn=no\nconfirm_no_moves=no\n', encoding="utf-8",
    )


def run(out, env, engine, log, reports_only):
    def xd(*args):
        sp.run(["xdotool", *args], env=env, check=True)

    def command(text):
        xd("key", "shift+semicolon")
        time.sleep(0.18)
        xd("type", "--clearmodifiers", "--delay", "1", text)
        xd("key", "Return")
        time.sleep(0.35)

    def send(code):
        command("lua " + code)

    def shot(name):
        if reports_only:
            return None
        command("clear")
        time.sleep(1.05)  # Let transient debug notices expire before capture.
        path = out / f"{name}.png"
        sp.run(["import", "-window", "root", str(path)], env=env, check=True)
        return path

    def check(name, count, viewer=1, colors=None, tooltip=None):
        args = ", ".join(f'"{s}"' if s else "nil" for s in (colors, tooltip))
        send(f'aura_check("{name}", {count}, {viewer}, {args})')
        record.wait_for(f"AURA PASS {name} ", engine, log, 5)

    serial = 0

    def case(name):
        nonlocal serial
        serial += 1
        send(f'aura_case("{name}", {serial})')
        record.wait_for(f"AURA CASE {name} {serial}\n", engine, log, 5)

    def compare_without_overlay(name, visible, viewer=1):
        if reports_only:
            return
        first = shot(name)
        case("control")
        check(name + "-control", 0, viewer)
        baseline = shot(name + "-control")
        crops = [sp.check_output(["magick", str(p), "-crop", "1098x737+0+28", "+repage", "-depth", "8", "RGB:-"])
                 for p in (first, baseline)]
        a, b = crops
        changed = sum(a[i:i+3] != b[i:i+3] for i in range(0, len(a), 3))
        assert changed > 1000 if visible else changed == 0, f"Unexpected pixel difference: {name}: {changed}"
        print(f"PIXELS {name} vs control: {changed} changed", flush=True)
        if name in ("guard", "clip"):
            # Hex centers: shrouded (14,9), fogged (14,11), clear (13,10), source (14,10).
            centers = ((657, 346), (657, 490), (603, 382), (657, 418))
            patch_changed = []
            for x, y in centers:
                rows = [(1098 * r + x - 8) * 3 for r in range(y - 28 - 8, y - 28 + 8)]
                patch_changed.append(any(a[i:i+48] != b[i:i+48] for i in rows))
            assert patch_changed == [name == "guard", name == "guard", True, False], patch_changed
            print(f"PIXELS {name} centers (shroud / fog / clear / source): {patch_changed}", flush=True)
        case("resume")

    record.wait_for("AURA READY", engine, log, 18)
    xd("mousemove", "1205", "400")
    time.sleep(0.65)
    xd("key", "Return")  # Close the initial objectives dialog.
    time.sleep(0.35)
    check("initial", 0)
    # Select General through the stock UI at the fixture's fixed camera position.
    xd("mousemove", "495", "382", "click", "1", "mousemove", "1205", "400")
    check("gui-selected-general", 90, colors="90/0/0")
    check("idle", 90)
    compare_without_overlay("general", True)
    for name, count in (("radius-two", 18), ("no-passive", 0), ("legacy", 36)):
        case(name)
        check(name, count)
        compare_without_overlay(name, count > 0)
    case("restore-general")
    case("guard")
    check("guard", 6, colors="6/0/0")
    compare_without_overlay("guard", True)
    for name, count in (("clip", 4), ("fogged", 0), ("shrouded", 0), ("revealed", 6), ("hidden", 0),
                        ("unhidden", 6), ("remove", 0), ("reappear", 6)):
        case(name)
        check(name, count)
        compare_without_overlay(name, count > 0)
    # Click the enemy tower through the stock UI. Then select other units and deselect.
    xd("mousemove", "225", "418", "click", "1", "mousemove", "1205", "400")
    check("tower-gui-enemy", 36)
    compare_without_overlay("tower-gui-enemy", True)
    for name, count in (("tower-fog-edge", 36), ("tower-shroud-edge", 35), ("tower-fogged", 0)):
        case(name)
        check(name, count)
        compare_without_overlay(name, count > 0)
    case("revealed")
    case("tower-allied")
    check("tower-allied", 36)
    compare_without_overlay("tower-allied", True)
    case("guard")
    check("guard-after-tower", 6, colors="6/0/0")
    case("tower-allied")
    check("tower-again", 36)
    # The game keeps the selection on a left click outside movement range. A right click clears it.
    xd("mousemove", "387", "598", "click", "3", "mousemove", "1205", "400")
    check("tower-deselected", 0)
    case("recipient")
    check("sidebar", 0, tooltip="Guard Aura")
    shot("sidebar")
    case("hide-sources")
    check("sidebar-no-visible-source", 0, tooltip="absent")
    shot("sidebar-no-visible-source")
    case("show-sources")
    case("hide-recipient")
    check("sidebar-hidden-recipient", 0, tooltip="absent")
    case("show-recipient")
    check("sidebar-restored", 0, tooltip="Guard Aura")
    case("frost")
    check("frost", 36, colors="0/30/6")
    compare_without_overlay("frost", True)
    case("frost-low")
    check("frost-low", 6, colors="0/0/6")
    compare_without_overlay("frost-low", True)
    case("general-fields")
    check("general-fields", 0, tooltip="Leadership|Formation|Good Fortune|Guard Aura")
    for name, count, colors, ally, creep, enemy in (
        ("light", 36, "0/30/6", "Beacon", "absent", "Blinding Light"),
        ("rime", 36, "0/30/6", "Rime Armor", "Rime Armor", "Winter Dread"),
        ("vanguard", 6, "6/0/0", "Intercept", "Intercept", "absent"),
        ("legacy-light", 18, "0/12/6", "Sanctuary", "Sanctuary", "Blinding Light"),
        ("legacy-frost", 18, "0/12/6", "Frost Ward", "Frost Ward", "Winter Dread"),
    ):
        case(name)
        check(name, count, colors=colors, tooltip="absent")
        for target, tooltip in (("ally", ally), ("creep", creep), ("enemy", enemy)):
            case(f"matrix-{target}")
            check(f"{name}-{target}", 0, tooltip=tooltip)
    case("enemy")
    check("enemy", 0)
    compare_without_overlay("enemy", False)
    case("general")
    check("before-plan", 90)
    xd("key", "p", "mousemove", "549", "418", "click", "1", "mousemove", "1205", "400")
    check("planned", 0)
    case("general")
    check("planned-original", 90)
    check("planned-idle", 90)
    shot("planned")
    # Remove the plan. Relocate the real unit independently of whiteboard execution.
    xd("mousemove", "549", "418")
    time.sleep(0.2)
    xd("key", "h", "key", "p", "mousemove", "1205", "400")
    case("relocate")
    check("moved-old-hex", 0)
    case("general")
    check("moved", 90)
    compare_without_overlay("moved", True)
    check("before-handoff", 90)
    xd("mousemove", "1194", "773", "click", "1", "mousemove", "1205", "400")
    time.sleep(0.7)
    sp.run(["import", "-window", "root", str(out / "handoff-dialog.png")], env=env, check=True)
    xd("key", "Return")
    time.sleep(0.35)
    check("after-handoff", 0, viewer=2)
    compare_without_overlay("after-handoff", False, viewer=2)
    case("enemy")
    check("side-2-general", 18, viewer=2)
    compare_without_overlay("side-2-general", True, viewer=2)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New directory for screenshots, log and private profile")
    parser.add_argument("--reports-only", action="store_true", help="Skip screenshot capture and pixel checks")
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir()
    stage(out)
    log = out / "wesnoth.log"
    with (out / "xvfb.log").open("w") as xlog, record.process(
        ["Xvfb", "-displayfd", "1", "-screen", "0", record.SIZE + "x24", "-nolisten", "tcp"],
        stdout=sp.PIPE, stderr=xlog, text=True,
    ) as xvfb:
        if not select.select([xvfb.stdout], [], [], 5)[0]:
            raise RuntimeError("Xvfb did not start")
        number = xvfb.stdout.readline().strip()
        assert number.isdigit(), number
        env = {**os.environ, "DISPLAY": f":{number}", "SDL_VIDEODRIVER": "x11", "LC_ALL": "C.UTF-8"}
        with log.open("w") as stream, record.process([
            "stdbuf", "-oL", "wesnoth", "--debug", "--nocache", "--no-log-to-file", "--nosound", "--windowed",
            "--resolution", record.SIZE, "--userdata-dir", str(out / "userdata"), "--userconfig-dir",
            str(out / "config"), "--usercache-dir", str(out / "cache"), "--multiplayer", "--scenario",
            "CP_Aura_Fixture", "--era", "Crownstone_Pass_Era", "--turns", "6", "--rng-seed", "10",
            "--controller", "1:human", "--controller", "2:human", "--controller", "3:human",
        ], env=env, stdout=stream, stderr=sp.STDOUT) as engine:
            run(out, env, engine, log, args.reports_only)


if __name__ == "__main__":
    main()
