"""Record the #327 Lightkeeper proofs from the pinned Crownstone add-on."""

import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import re
import select
from shutil import copyfile
import subprocess
import time

from record import process

FIXTURE = Path(__file__).resolve().parent
ROOT = FIXTURE.parents[1]
SIZE = "1024x768"
GUIDING_SEED = 191
REF = "cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e"
INPUTS = ("_main.cfg", "scenarios", "data", "eras", "gui", "images", "lua", "maps", "units")
CASES = ("blind4", "blind5", "guiding", "beacon", "rescue0", "rescue4")
EVENTS = """
    [event]
        name=prestart
        [set_variable]
            name=cp_lightkeeper_capture
            value={case}
        [/set_variable]
        [lua]
            code=<<wesnoth.dofile("~add-ons/wesnoth_moba/capture/lightkeeper.lua")>>
        [/lua]
        [cp_lightkeeper_board][/cp_lightkeeper_board]
    [/event]
    [event]
        name=turn refresh
        first_time_only=no
        priority=-10
        [cp_lightkeeper_check_turn][/cp_lightkeeper_check_turn]
    [/event]
    [event]
        name=moveto
        first_time_only=no
        [cp_lightkeeper_move][/cp_lightkeeper_move]
    [/event]
    [event]
        name=attacker hits
        first_time_only=no
        priority=-10
        [cp_lightkeeper_strike]
            hit=yes
        [/cp_lightkeeper_strike]
    [/event]
    [event]
        name=attacker misses
        first_time_only=no
        priority=-10
        [cp_lightkeeper_strike]
            hit=no
        [/cp_lightkeeper_strike]
    [/event]
    [event]
        name=attack end
        first_time_only=no
        priority=-10
        [cp_lightkeeper_attack_end][/cp_lightkeeper_attack_end]
    [/event]
"""


def stage(out, case, seed):
    addon = out / "userdata/data/add-ons/wesnoth_moba"
    addon.mkdir(parents=True)
    archive = subprocess.check_output(["git", "archive", REF, *INPUTS], cwd=ROOT)
    subprocess.run(["tar", "-xf", "-", "-C", str(addon)], input=archive, check=True)
    (addon / "capture").mkdir()
    copyfile(FIXTURE / "lightkeeper.lua", addon / "capture/lightkeeper.lua")
    (out / "capture-inputs.txt").write_text(f"{REF}\n{case}\nseed={seed}\n", encoding="utf-8")
    path = addon / "scenarios/Crownstone_Pass.cfg"
    scenario = path.read_text(encoding="utf-8")
    # Keep CP_MATCH_EVENTS intact. Use a constant neutral phase, and start past
    # the first-turn hero draft, but before any lane wave can spawn.
    for old, new in (
        ("    theme=CP_Equipment\n    {CP_MATCH_SETTINGS}",
         "    theme=Default\n    turn_at=2\n    {DUSK}\n    victory_when_enemies_defeated=no"),
        ("    {CP_BANK_LIGHTING}\n", ""),
        ("        [objectives]\n            side={HERO_SIDES}",
         "        [objectives]\n            silent=yes\n            side={HERO_SIDES}"),
        ("[/multiplayer]", EVENTS.format(case=case) + "[/multiplayer]"),
    ):
        assert scenario.count(old) == 1, old
        scenario = scenario.replace(old, new)
    scenario = scenario.replace("        fog=yes", "        fog=no")
    if case == "guiding":
        # Stock multiplayer combat otherwise asks a random device for each
        # action seed, independent of --rng-seed. A start-of-scenario save
        # selects the engine's deterministic stream without replacing rolls.
        saves = out / "userdata/saves"
        saves.mkdir()
        (saves / "Lightkeeper-start").write_text(
            f'version="1.18.8"\ncampaign_type="multiplayer"\nera_id="Crownstone_Pass_Era"\n'
            f'random_mode="deterministic"\n[carryover_sides_start]\n'
            f'    next_scenario="Crownstone_Pass"\n    random_seed="{seed:08x}"\n'
            '    random_calls=0\n[/carryover_sides_start]\n', encoding="utf-8",
        )
        scenario, count = re.subn(r"    \{CP_(?:PLAYER|ARMY) ([3-8]) (sw|ne) .*?\}\n",
                                 r"    [side]\n        side=\1\n        team_name=\2\n"
                                 r"        controller=null\n        no_leader=yes\n"
                                 r"        defeat_condition=never\n    [/side]\n", scenario)
        assert count == 6
    path.write_text(scenario, encoding="utf-8")
    (out / "config").mkdir()
    (out / "config/preferences").write_text(
        f"animate_map=yes\ngrid=yes\nturbo=no\nidle_anim=no\nshow_ai_moves=no\nfullscreen=no\n"
        f"xresolution={SIZE.split('x')[0]}\nyresolution={SIZE.split('x')[1]}\nmaximized=no\n"
        "confirm_no_moves=no\nconfirm_end_turn=no\n", encoding="utf-8",
    )


class Take:
    def __init__(self, case, out, env, engine):
        self.case, self.out, self.env, self.engine = case, out, env, engine
        self.log = out / "wesnoth.log"

    def wait(self, marker, timeout=12):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            text = self.log.read_text(encoding="utf-8")
            if " error " in text or self.engine.poll() is not None:
                break
            if f"LIGHTKEEPER {self.case} {marker}" in text.splitlines():
                return
            time.sleep(0.05)
        raise RuntimeError(f"Did not reach {marker}. See {self.log}")

    def input(self, *args):
        subprocess.run(["xdotool", *map(str, args)], env=self.env, check=True)

    def hover(self, hex_xy):
        x, y = hex_xy
        # 72 px stock hex zoom, centered by the fixture on (16,24).
        self.input("mousemove", 420 + (x - 16) * 54, 396 + (y - 24) * 72 - (x % 2) * 36)

    def click(self, hex_xy):
        self.hover(hex_xy)
        time.sleep(0.12)
        self.input("click", 1)

    def pair(self, source, destination, preview=0.35):
        self.click(source)
        self.hover(destination)
        time.sleep(preview)
        self.input("click", 1)

    def end_turn(self, marker):
        self.input("mousemove", 930, 741, "click", 1)
        self.wait(marker)
        time.sleep(0.45)
        if marker in ("INNER", "BEFORE HEAL"):
            self.input("key", "Return")
            time.sleep(0.25)

    def dialog(self, source, target, attack=False, hold_open=False):
        self.pair(source, target)
        time.sleep(2.15 if hold_open else 1.7)
        if hold_open:
            return
        if attack:
            self.input("mousemove", 634, 583, "click", 1)
        else:
            self.input("mousemove", 756, 583, "click", 1)
        time.sleep(0.35)

    def play(self):
        time.sleep(1.1)
        if self.case == "guiding":
            target, archer, light = (16, 24), (16, 25), (15, 24)
            self.dialog(archer, target)
            self.dialog(light, target, attack=True)
            self.wait("MARKED")
            time.sleep(0.95)
            self.dialog(archer, target, attack=True)
            self.wait("PASS")
            time.sleep(0.9)
            self.dialog(archer, target, hold_open=True)
        elif self.case.startswith("rescue"):
            start = (12, 22)
            reach = 9 if self.case == "rescue4" else 5
            self.hover(start)
            self.end_turn("BEFORE HEAL")
            self.hover(start)
            time.sleep(0.75)
            self.end_turn("MEND")
            self.hover(start)
            time.sleep(1.1)
            self.end_turn("AFTER HEAL")
            self.hover(start)
            time.sleep(1.1)
            self.pair(start, (12 + reach, 22 + reach // 2), preview=1.5)
            self.wait("PASS")
            time.sleep(1.5)
        else:
            blind = self.case.startswith("blind")
            attacker, defender = ((18, 24), (18, 25)) if blind else ((16, 23), (16, 24))
            if blind:
                self.pair((14, 24), (15, 24), preview=0.55)
                time.sleep(0.9)
            self.end_turn("INNER")
            self.dialog(attacker, defender)
            self.end_turn("MOVE OUT")
            self.pair((15, 24), (14, 24), preview=0.55)
            time.sleep(0.9)
            self.end_turn("PASS")
            self.dialog(attacker, defender, hold_open=True)
        time.sleep(0.35)


def capture(out, case, seed, ffmpeg):
    stage(out, case, seed)
    with ExitStack() as stack:
        xlog = stack.enter_context((out / "xvfb.log").open("w"))
        xvfb = stack.enter_context(process(
            ["Xvfb", "-displayfd", "1", "-screen", "0", SIZE + "x24", "-nolisten", "tcp"],
            stdout=subprocess.PIPE, stderr=xlog, text=True,
        ))
        if not select.select([xvfb.stdout], [], [], 5)[0] or not (number := xvfb.stdout.readline().strip()).isdigit():
            raise RuntimeError(f"Xvfb did not start. See {out / 'xvfb.log'}")
        display = f":{number}"
        env = {**os.environ, "DISPLAY": display, "SDL_VIDEODRIVER": "x11", "LC_ALL": "C.UTF-8"}
        engine_log = stack.enter_context((out / "wesnoth.log").open("w"))
        active = (1, 3) if case.startswith("rescue") else (1, 2)
        controllers = [arg for side in range(1, 9)
                       for arg in ("--controller", f"{side}:{'human' if side in active else 'null'}")]
        if case == "guiding":
            launch = ["--load", "Lightkeeper-start", "--log-debug=random", "--log-info=engine"]
        else:
            launch = ["--multiplayer", "--scenario", "Crownstone_Pass", "--era", "Crownstone_Pass_Era", *controllers]
        engine = stack.enter_context(process(
            ["wesnoth", "--nocache", "--no-log-to-file", "--nosound", "--windowed", "--resolution", SIZE,
             "--userdata-dir", str(out / "userdata"), "--userconfig-dir", str(out / "config"),
             "--usercache-dir", str(out / "cache"), "--rng-seed", str(seed), *launch],
            env=env, stdout=engine_log, stderr=subprocess.STDOUT,
        ))
        take = Take(case, out, env, engine)
        take.wait("READY", 60)
        time.sleep(0.65)
        take.input("key", "Return")
        time.sleep(0.3)
        progress = out / "ffmpeg-progress.txt"
        recorder = stack.enter_context(process(
            [ffmpeg, "-v", "error", "-progress", str(progress), "-stats_period", "0.1",
             "-f", "x11grab", "-draw_mouse", "0", "-framerate", "30", "-video_size", SIZE,
             "-i", display, "-an", "-c:v", "libx264", "-preset", "ultrafast", "-threads", "2",
             "-crf", "12", "-pix_fmt", "yuv420p", str(out / "capture.mp4")], stdin=subprocess.PIPE, text=True,
        ))
        deadline = time.monotonic() + 8
        while not progress.exists() or "progress=continue" not in progress.read_text(encoding="utf-8"):
            if recorder.poll() is not None or time.monotonic() > deadline:
                raise RuntimeError("FFmpeg did not start capturing the board")
            time.sleep(0.05)
        take.play()
        take.wait("PASS")
        recorder.communicate("q\n", timeout=10)
        if recorder.returncode:
            raise RuntimeError("FFmpeg capture failed")
    lines = take.log.read_text(encoding="utf-8").splitlines()
    if lines.count(f"LIGHTKEEPER {case} PASS") != 1 or any(" error " in line for line in lines):
        raise RuntimeError(f"Invalid capture log: {take.log}")
    for line in lines:
        if line.startswith("LIGHTKEEPER "):
            print(line, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, help="empty output directory")
    parser.add_argument("--case", required=True, choices=CASES)
    parser.add_argument("--ffmpeg", default="ffmpeg", help="FFmpeg with x11grab and media encoders")
    args = parser.parse_args()
    version = subprocess.run(["wesnoth", "--version"], capture_output=True, text=True, check=True)
    if "Battle for Wesnoth 1.18.8\n" not in version.stdout:
        parser.error("The fixture targets Battle for Wesnoth 1.18.8")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("The output directory must be empty")
    capture(out, args.case, GUIDING_SEED if args.case == "guiding" else 31, args.ffmpeg)


if __name__ == "__main__":
    main()
