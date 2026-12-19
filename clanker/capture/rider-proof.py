"""Record native Rider proofs twice on fresh Wesnoth 1.18.8 boards per case."""

import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import select
import shutil
import subprocess
import time

from record import FIXTURE, INPUTS, ROOT, process, wait_for

REF = "cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e"
SECOND_WIND_R4_REF = "6eaca012cf55eab03e381f511b59af729f01964c"
SIZE = "1024x768"
CASES = {"momentum": (4, 5), "recon": (0, 1), "trailblazer": (0, 4), "second_wind": (0, 4)}
SCENARIO = '''
[multiplayer]
    id=CP_Rider_Proof
    name="Rider Proof"
    map_file="~add-ons/wesnoth_moba/maps/rider-proof.map"
    turns=-1
    random_start_time=no
    victory_when_enemies_defeated=no
    {{AFTERNOON}}
    {{DUSK}}
    {{FIRST_WATCH}}
    [side]
        side=1
        team_name=sw
        controller=human
        no_leader=yes
        defeat_condition=never
        fog={fog}
        gold=0
    [/side]
    [side]
        side=2
        team_name=ne
        controller=human
        no_leader=yes
        defeat_condition=never
        fog={fog}
        gold=0
    [/side]
    {{CP_MATCH_EVENTS 1,2}}
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth_moba/capture/rider-proof.lua")>>
    [/lua]
    [event]
        name=side 1 turn 1 refresh
        [cp_rider_proof_setup]
            case={case}
            rank={rank}
        [/cp_rider_proof_setup]
        [cp_rider_proof_fog]
        [/cp_rider_proof_fog]
    [/event]
    [event]
        name=side 1 turn refresh
        first_time_only=no
        priority=-10
        [cp_rider_proof_fog]
        [/cp_rider_proof_fog]
    [/event]
    [event]
        name=die
        first_time_only=no
        priority=-10
        [cp_rider_proof_kill]
        [/cp_rider_proof_kill]
    [/event]
    [event]
        name=enter hex
        first_time_only=no
        [cp_rider_proof_move]
        [/cp_rider_proof_move]
    [/event]
    [event]
        name=moveto
        first_time_only=no
        [cp_rider_proof_arrive]
        [/cp_rider_proof_arrive]
    [/event]
[/multiplayer]
'''


def stage(out, case, rank):
    addon = out / "userdata/data/add-ons/wesnoth_moba"
    addon.mkdir(parents=True)
    ref = SECOND_WIND_R4_REF if (case, rank) == ("second_wind", 4) else REF
    archive = subprocess.check_output(["git", "archive", ref, *INPUTS], cwd=ROOT)
    subprocess.run(["tar", "-xf", "-", "-C", str(addon)], input=archive, check=True)
    (addon / "capture").mkdir()
    shutil.copyfile(FIXTURE / "rider-proof.lua", addon / "capture/rider-proof.lua")

    # Use the committed event wiring, except for the initial full-match structure/draft deployment.
    # The stage has no reserves, waves, towers, shroud overrides, villages or healing terrain.
    cfg = addon / "scenarios/Crownstone_Pass.cfg"
    initial_deployment = "        [cp_setup]\n        [/cp_setup]\n"
    text = cfg.read_text()
    assert text.count(initial_deployment) == 1
    text = text.replace(initial_deployment, "").replace("[objectives]\n", "[objectives]\n            silent=yes\n")
    cfg.write_text(text + SCENARIO.format(
        fog="yes" if case == "recon" else "no", case=case, rank=rank,
    ))
    # The outer row and column on each edge are map borders, not playable hexes.
    fill = "Xv" if case == "trailblazer" else "Gg"
    terrain = [[fill] * 16 for _ in range(11)]
    if case == "trailblazer":
        terrain[5][4:8] = ["Gg", "Gg^Fds", "Ss", "Gg"]
    for x, label in ((1, "1"), (2, "sw_fountain"), (13, "ne_fountain"), (14, "2")):
        terrain[1][x] = label + " " + fill
    (addon / "maps/rider-proof.map").write_text("\n".join(", ".join(row) for row in terrain) + "\n")
    (out / "capture-inputs.txt").write_text(f"{ref}\nWesnoth 1.18.8\n{case} R{rank}\n")
    config = out / "config"
    config.mkdir()
    (config / "preferences").write_text(
        "animate_map=yes\ngrid=yes\nturbo=no\nidle_anim=no\nfullscreen=no\n"
        "xresolution=1024\nyresolution=768\nmaximized=no\n",
    )


class Board:
    def __init__(self, display):
        self.env = {**os.environ, "DISPLAY": display, "SDL_VIDEODRIVER": "x11", "LC_ALL": "C.UTF-8"}

    def input(self, *args):
        subprocess.run(["xdotool", *map(str, args)], env=self.env, check=True)

    def hover(self, x, y):
        self.input("mousemove", 70 + 54 * (x - 1), 98 + 72 * (y - 1) + 36 * ((x - 1) % 2))

    def click(self, x, y):
        self.hover(x, y)
        self.input("click", 1)


def combat(board, case, rank, check):
    count = rank + 1 if case == "momentum" else 2
    for i in range(count):
        x = 3 + i
        board.click(x if i == 0 else x - 1, 5)
        if i:
            board.click(x, 5)
            time.sleep(0.55)
            board.click(x, 5)
        board.click(x, 4)
        time.sleep(0.65 if i == 0 else 0.30)
        board.input("key", "Return")
        check(f"RIDER kill {i + 1} at", 10)
        board.hover(x, 5)
        time.sleep(1.50)
    if case == "momentum" and rank == 4:
        # Show the unspent sixth creep, then return to the exhausted Rider.
        board.hover(8, 4)
        time.sleep(0.85)
        board.hover(7, 5)
        time.sleep(0.85)


def trailblazer(board, check):
    board.click(4, 5)
    board.hover(7, 5)
    time.sleep(2.2)
    board.input("click", 1)
    check("RIDER PASS", 8)
    board.hover(7, 5)
    time.sleep(2.0)


def recon(board, check):
    check("RIDER fog: afternoon", 5)
    for phase in ("dusk", "first_watch"):
        board.input("mousemove", 931, 742, "click", 1)
        time.sleep(0.80)
        board.input("key", "Return")
        time.sleep(0.65)
        board.input("mousemove", 931, 742, "click", 1)
        time.sleep(0.80)
        board.input("key", "Return")
        check(f"RIDER fog: {phase}", 6)
        board.hover(12, 4)
        time.sleep(1.6)


def capture(out, case, rank, ffmpeg, manual):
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
        board = Board(display)
        engine_log = stack.enter_context(log.open("w"))
        engine = stack.enter_context(process([
            "wesnoth", "--nocache", "--no-log-to-file", "--nosound", "--windowed", "--resolution", SIZE,
            "--userdata-dir", str(out / "userdata"), "--userconfig-dir", str(out / "config"),
            "--usercache-dir", str(out / "cache"), "--multiplayer", "--scenario", "CP_Rider_Proof",
            "--era", "Crownstone_Pass_Era", "--rng-seed", "10", "--controller", "1:human",
            "--controller", "2:human",
        ], env=board.env, stdout=engine_log, stderr=subprocess.STDOUT))
        print(f"{case} R{rank}: {out} on {display}", flush=True)

        def check(marker, timeout):
            wait_for(marker, engine, log, timeout)

        check("RIDER READY", 40)
        board.input("key", "Return")
        time.sleep(1.1)
        if manual:
            input("Private board ready. Press Enter here to close it.\n")
            return
        board.hover(12, 4) if case == "recon" else board.hover(4 if case == "trailblazer" else 3, 5)
        recorder = stack.enter_context(process([
            ffmpeg, "-loglevel", "error", "-f", "x11grab", "-draw_mouse", "0", "-framerate", "30",
            "-video_size", SIZE, "-i", display, "-an", "-c:v", "libx264", "-threads", "2", "-preset", "ultrafast",
            "-crf", "12", "-pix_fmt", "yuv420p", str(out / "capture.mp4"),
        ], stdin=subprocess.PIPE, text=True))
        time.sleep(2.2)
        if case in ("momentum", "second_wind"):
            combat(board, case, rank, check)
        elif case == "trailblazer":
            trailblazer(board, check)
        else:
            recon(board, check)
        check("RIDER PASS", 6)
        recorder.communicate("q\n", timeout=10)
        assert recorder.returncode == 0
    results = [line for line in log.read_text().splitlines() if line.startswith("RIDER ")]
    assert sum(line.startswith("RIDER PASS ") for line in results) == 1
    print("\n".join(results), flush=True)
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("case", choices=CASES)
    parser.add_argument("out", type=Path, help="empty directory for isolated profiles, logs and recordings")
    parser.add_argument("--rank", type=int, help="run only this rank, including repeats")
    parser.add_argument("--ffmpeg", default="ffmpeg", help="FFmpeg with x11grab and libx264")
    parser.add_argument("--manual", action="store_true", help="open one board without driving or recording it")
    args = parser.parse_args()
    version = subprocess.run(["wesnoth", "--version"], capture_output=True, text=True, check=True)
    if "Battle for Wesnoth 1.18.8\n" not in version.stdout:
        parser.error("The fixture targets Battle for Wesnoth 1.18.8")
    if args.rank is not None and args.rank not in CASES[args.case]:
        parser.error(f"Rank must be one of {CASES[args.case]}")
    if args.manual and args.rank is None:
        parser.error("--manual needs --rank")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("The output directory must be empty")
    for rank in CASES[args.case] if args.rank is None else (args.rank,):
        evidence = []
        for take in (1, 2):
            run = out / f"r{rank}-take{take}"
            stage(run, args.case, rank)
            evidence.append(capture(run, args.case, rank, args.ffmpeg, args.manual))
            if args.manual:
                return
        assert evidence[0] == evidence[1], f"R{rank} takes disagree"


if __name__ == "__main__":
    main()
