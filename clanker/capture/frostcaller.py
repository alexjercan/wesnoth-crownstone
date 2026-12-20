"""Capture the Frostcaller proofs with a pinned add-on and native Wesnoth input."""

import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import select
import subprocess
import time

from record import FIXTURE, INPUTS, ROOT, SIZE, process, wait_for

REVISION = "cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e"
RANKS = {"frozen-crossing": (0, 4), "cold-snap": (0, 4), "winter-dread": (4, 5),
         "frost-mend": (3, 4), "rime-armor": (4,)}
PREFIX = "FROSTCALLER "
EVENTS = """
    [lua]
        code=<<
            capture_case, capture_rank, capture_lethal = "{case}", {rank}, {lethal}
            wesnoth.dofile("~add-ons/wesnoth-crownstone/capture/frostcaller.lua")
        >>
    [/lua]
"""


def stage(out, case, rank, revision, lethal):
    addon = out / "userdata/data/add-ons/wesnoth-crownstone"
    addon.mkdir(parents=True)
    dev = ("dev",) if subprocess.run(["git", "cat-file", "-e", f"{revision}:dev"], cwd=ROOT).returncode == 0 else ()
    archive = subprocess.check_output(["git", "archive", revision, *INPUTS, *dev], cwd=ROOT)
    subprocess.run(["tar", "-xf", "-", "-C", str(addon)], input=archive, check=True)
    (addon / "capture").mkdir()
    (addon / "capture/frostcaller.lua").write_bytes((FIXTURE / "frostcaller.lua").read_bytes())
    path = addon / "scenarios/Crownstone_Pass_1v1.cfg"
    source = addon / "dev" / path.relative_to(addon) if dev else path
    text = source.read_text(encoding="utf-8")
    events = EVENTS.format(case=case, rank=rank, lethal=str(lethal).lower())
    for event, action in (("prestart", "prestart"), ("turn refresh", "refresh"),
                          ("side 2 turn 2", "before_second_rider_refresh"),
                          ("attack end", "attack_end"), ("moveto", "moveto")):
        schedule = """
        [replace_schedule]
            {DAWN}
        [/replace_schedule]""" if event == "prestart" else ""
        events += f"""
    [event]
        name={event}
        first_time_only=no{schedule}
        [cp_capture_frost_{action}]
        [/cp_capture_frost_{action}]
    [/event]
"""
    assert text.count("[/multiplayer]") == 1 and text.count("    theme=CP_Equipment\n") == 1
    text = text.replace("    theme=CP_Equipment\n", "")  # Keep the stock theme.
    path.write_text(text.replace("[/multiplayer]", events + "[/multiplayer]"), encoding="utf-8")
    config = out / "config"
    config.mkdir()
    (config / "preferences").write_text(
        "animate_map=yes\ngrid=yes\nturbo=no\nidle_anim=no\nfullscreen=no\nmouse_scrolling=no\n"
        "xresolution=1280\nyresolution=800\nmaximized=no\nshow_turn_dialog=no\n",
        encoding="utf-8",
    )
    (out / "capture-inputs.txt").write_text(f"{revision}\n{case} rank {rank}; lethal={lethal}\n", encoding="utf-8")


class Board:
    def __init__(self, display, engine, log, case):
        self.center = (622, 364) if case == "winter-dread" else (547, 414)
        self.engine = engine
        self.log = log
        self.env = {**os.environ, "DISPLAY": display}

    def input(self, *args):
        subprocess.run(["xdotool", *map(str, args)], check=True, env=self.env)

    def hold(self, seconds):
        time.sleep(seconds)
        if self.engine.poll() is not None or " error " in self.log.read_text(encoding="utf-8"):
            raise SystemExit(f"Wesnoth stopped. See {self.log}")

    def wait(self, marker):
        wait_for(PREFIX + marker, self.engine, self.log, 15)

    def hover(self, x, y):
        # Stock 1280x800 theme, 100 px native hex art at this zoom.
        cx, cy = self.center
        self.input("mousemove", cx + 75 * (x - 15), cy + 100 * (y - 8) + (0 if x % 2 else 50))

    def click(self, x, y):
        self.hover(x, y)
        self.input("click", 1)

    def key(self, key):
        self.input("key", key)

    def end_turn(self):
        self.input("mousemove", 1191, 773)
        self.hold(0.1)
        self.input("click", 1)
        self.hold(0.85)

    def combat_panel(self, x, y, tx, ty):
        self.click(x, y)
        self.hold(0.2)
        self.click(tx, ty)
        self.hold(0.45)


def drive(board, case, rank):
    if case in ("frozen-crossing", "cold-snap"):
        crossing = case == "frozen-crossing"
        x = 12 if crossing else 13
        board.hover(x, 8)
        board.hold(1.0)
        board.hover(x + 1, 8)
        board.hold(1.3)
        board.combat_panel(x, 8, x + 1, 8)
        board.key("Return")
        board.wait("opener frost")
        board.hover(x + 1, 8)
        board.hold(1.5)
        if not crossing:
            board.combat_panel(15, 8, 14, 8)
            board.key("Return")
            board.wait("PASS")
            board.hover(14, 8)
            board.hold(2.0)
        else:
            board.end_turn()
            board.wait("Rider refresh t1")
            board.hover(13, 8)
            board.hold(1.6)
            if rank == 4:
                board.input("mousemove", 1271, 355)
                board.hold(2.0)
            board.click(13, 8)
            board.hover(17, 8)
            board.hold(1.3)
            board.hover(19, 8)
            board.hold(1.9)
            board.end_turn()
            board.wait("SIDE ONE t2")
            board.end_turn()
            board.wait("Rider refresh t2")
            board.hover(13, 8)
            board.hold(1.5)
            board.click(13, 8)
            board.hover(19, 8)
            board.hold(1.9)
            board.click(19, 8)
            board.wait("PASS")
            board.hover(19, 8)
            board.hold(2.0)
    elif case == "frost-mend":
        board.hover(14, 8)
        board.hold(1.0)
        board.hover(15, 8)
        board.hold(2.0)
        board.end_turn()  # The empty opposing side passes automatically.
        board.wait("PASS")
        board.hover(15, 8)
        board.hold(2.6)
        board.hover(13, 8)
        board.hold(1.5)
        board.hover(16, 8)
        board.hold(1.5)
    else:
        dread = case == "winter-dread"
        x = 12 if dread else 13
        board.hover(x, 8)
        board.hold(1.6)
        board.end_turn()
        board.wait("forecast t1")
        board.combat_panel(15, 7, 15, 8)
        board.hold(2.7)
        board.key("Escape")
        board.end_turn()
        board.wait("active side 1 t2")
        board.click(x, 8)
        board.hold(0.25)
        board.click(11 if dread else 14, 8)
        board.wait("caster moved")
        board.hover(11 if dread else 14, 8)
        board.hold(1.4)
        board.end_turn()
        board.wait("PASS")
        board.combat_panel(15, 7, 15, 8)
        board.hold(2.7)


def capture(out, ffmpeg, case, rank, save, audio=False):
    if audio:
        try:
            from native_audio import game_audio, start_recorder
        except ModuleNotFoundError as error:
            raise SystemExit("--audio needs the #369 native_audio module on PYTHONPATH.") from error
    log = out / "wesnoth.log"
    with ExitStack() as stack:
        xlog = stack.enter_context((out / "xvfb.log").open("w"))
        xvfb = stack.enter_context(process(
            ["Xvfb", "-displayfd", "1", "-screen", "0", SIZE + "x24", "-nolisten", "tcp"],
            stdout=subprocess.PIPE, stderr=xlog, text=True,
        ))
        if not select.select([xvfb.stdout], [], [], 5)[0] or not (number := xvfb.stdout.readline().strip()).isdigit():
            raise SystemExit(f"Xvfb did not start. See {out / 'xvfb.log'}")
        display = f":{number}"
        engine_log = stack.enter_context(log.open("w"))
        env = {**os.environ, "DISPLAY": display, "SDL_VIDEODRIVER": "x11", "LC_ALL": "C.UTF-8"}
        sound_args, env = game_audio(stack, process, out, env, audio) if audio else (["--nosound"], env)
        command = ["wesnoth", "--nocache", "--no-log-to-file", *sound_args, "--windowed", "--resolution", SIZE,
                   "--userdata-dir", str(out / "userdata"), "--userconfig-dir", str(out / "config"),
                   "--usercache-dir", str(out / "cache"), "--multiplayer", "--scenario", "Crownstone_Pass_1v1",
                   "--era", "Crownstone_Pass_Era", "--turns", "6", "--rng-seed", "10"]
        for side in range(1, 9):
            command.extend(("--controller", f"{side}:{'human' if side <= 2 else 'null'}"))
        engine = stack.enter_context(process(
            command, env=env,
            stdout=engine_log, stderr=subprocess.STDOUT,
        ))
        wait_for(PREFIX + "READY", engine, log, 60)
        board = Board(display, engine, log, case)
        board.hold(1.0)
        board.input("search", "--onlyvisible", "--name", "Battle for Wesnoth", "windowfocus", "%1")
        if audio:
            recorder = start_recorder(stack, process, out, ffmpeg, display, SIZE, env, audio)
        else:
            recorder = stack.enter_context(process(
                [ffmpeg, "-loglevel", "error", "-f", "x11grab", "-draw_mouse", "0", "-framerate", "30",
                 "-video_size", SIZE, "-i", display, "-an", "-c:v", "libx264", "-threads", "2", "-preset", "ultrafast",
                 "-crf", "12", "-pix_fmt", "yuv420p", str(out / "capture.mp4")],
                stdin=subprocess.PIPE, text=True,
            ))
        try:
            board.hold(0.4)
            drive(board, case, rank)
        finally:
            recorder.communicate("q\n", timeout=10)
        if recorder.returncode:
            raise SystemExit("FFmpeg capture failed. Use an FFmpeg build with x11grab and libx264.")
        if save:
            board.key("colon")
            board.input("type", "save FrostcallerProof")
            board.key("Return")
            board.hold(1.5)
            if not list((out / "userdata/saves").glob("*FrostcallerProof*")):
                raise SystemExit(f"Save not found. See {log}")
    entries = [line for line in log.read_text(encoding="utf-8").splitlines() if line.startswith(PREFIX)]
    if entries.count(PREFIX + "PASS") != 1:
        raise SystemExit(f"Expected exactly one PASS. See {log}")
    print(*entries, sep="\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--case", choices=RANKS, required=True)
    parser.add_argument("--rank", type=int, required=True)
    parser.add_argument("--revision", default=REVISION, help="committed add-on revision to stage")
    parser.add_argument("--lethal", action="store_true", help="Cold Snap rank 4 with only 2 HP left after the bow hit")
    parser.add_argument("--save", action="store_true", help="save the completed take for replay verification")
    parser.add_argument("--audio", action="store_true", help="reuse the #369 native audio recorder")
    parser.add_argument("--ffmpeg", required=True, help="FFmpeg executable with x11grab and libx264")
    parser.add_argument("out", type=Path, help="an empty directory for the profile, logs, and raw recording")
    args = parser.parse_args()
    if args.rank not in RANKS[args.case]:
        parser.error(f"Ranks for {args.case}: {RANKS[args.case]}")
    if args.lethal and (args.case, args.rank) != ("cold-snap", 4):
        parser.error("--lethal requires Cold Snap rank 4")
    version = subprocess.run(["wesnoth", "--version"], capture_output=True, text=True, check=True)
    if "Battle for Wesnoth 1.18.8\n" not in version.stdout:
        parser.error("The fixture targets Battle for Wesnoth 1.18.8")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("The output directory must be empty")
    revision = subprocess.check_output(["git", "rev-parse", args.revision], cwd=ROOT, text=True).strip()
    stage(out, args.case, args.rank, revision, args.lethal)
    capture(out, args.ffmpeg, args.case, args.rank, args.save, args.audio)


if __name__ == "__main__":
    main()
