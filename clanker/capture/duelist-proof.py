"""Record native Duelist proof pairs on private Wesnoth 1.18.8 boards."""

import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import select
from shutil import copyfile
import subprocess
import time

from record import FIXTURE, INPUTS, ROOT, SIZE, process, wait_for
import clipframe

REF = "cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e"
CASES = {
    "critical-strike-rank-4": [("critical_strike", 4, "no-proc"), ("critical_strike", 4, "proc")],
    "ghost-step-rank-3-zoc": [("ghost_step", 2, "path"), ("ghost_step", 3, "path")],
    "ghost-step-rank-4-concealment": [("ghost_step", 3, "fog"), ("ghost_step", 4, "fog")],
    "riposte-rank-4": [("riposte", 4, "reply-hit"), ("riposte", 4, "reply-miss")],
    "flurry-rank-4": [("flurry", 0, "forecast"), ("flurry", 4, "forecast")],
    "evasion-rank-4": [("evasion", 0, "forecast"), ("evasion", 4, "forecast")],
}
# Pixel centers at the pinned camera, 2x zoom and 1280x800 window.
START, GATE, SCOUT, GOAL = (550, 270), (550, 414), (550, 558), (550, 702)
END_TURN, PARK = (1188, 770), (1060, 680)


def event(name, action, attrs=""):
    return f"""
    [event]
        name={name}
        first_time_only=no
        [cp_duelist_capture_{action}]
{attrs}
        [/cp_duelist_capture_{action}]
    [/event]
"""


def stage(out, branch, rank, take, ref):
    addon = out / "userdata/data/add-ons/wesnoth-crownstone"
    addon.mkdir(parents=True)
    compact = "dev/scenarios/Crownstone_Pass_1v1.cfg"
    has_compact = subprocess.check_output(["git", "ls-tree", ref, compact], cwd=ROOT)
    inputs = (*INPUTS, "dev") if has_compact else INPUTS
    archive = subprocess.check_output(["git", "archive", ref, *inputs], cwd=ROOT)
    clipframe.extract(archive, addon)
    (addon / "capture").mkdir()
    copyfile(FIXTURE / "duelist-proof.lua", addon / "capture/duelist-proof.lua")
    (out / "capture-inputs.txt").write_text(f"{ref}\n{branch} R{rank} {take}\n", encoding="utf-8")
    scenario = addon / "scenarios/Crownstone_Pass_1v1.cfg"
    if has_compact:
        copyfile(addon / compact, scenario)
    text = scenario.read_text(encoding="utf-8")
    events = """
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/capture/duelist-proof.lua")>>
    [/lua]
    [event]
        name=prestart
        [set_variable]
            name=cp_hero_rework
            value=yes
        [/set_variable]
        [cp_duelist_capture_clear]
        [/cp_duelist_capture_clear]
        [modify_turns]
            current=2
        [/modify_turns]
    [/event]
"""
    events += event("side 1 turn 2 refresh", "setup", f"            branch={branch}\n            rank={rank}\n            take={take}")
    for name, action in [("side 2 turn 2 refresh", "opposing_view"), ("moveto", "move"), ("select", "select"),
                         ("attack end", "combat_end"), ("side turn end", "end_turn")]:
        events += event(name, action)
    for role in ("attacker", "defender"):
        for hit in (True, False):
            events += event(f"{role} {'hits' if hit else 'misses'}", "strike",
                            f"            role={role}\n            hit={'yes' if hit else 'no'}")
    assert text.count("[/multiplayer]") == 1
    scenario.write_text(text.replace("[/multiplayer]", events + "[/multiplayer]"), encoding="utf-8")
    (out / "config").mkdir()
    (out / "config/preferences").write_text(
        "animate_map=yes\ngrid=yes\nturbo=no\nidle_anim=no\nshow_ai_moves=no\nfullscreen=no\n"
        "xresolution=1280\nyresolution=800\nmaximized=no\nturn_dialog=no\nconfirm_end_turn=never\n"
        "autosavemax=0\nscroll_to_leader=no\n", encoding="utf-8",
    )


def capture(out, ffmpeg, branch, rank, take):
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
        env = {**os.environ, "DISPLAY": display, "SDL_VIDEODRIVER": "x11", "SDL_MOUSE_FOCUS_CLICKTHROUGH": "1",
               "LC_ALL": "C.UTF-8"}
        engine_log = stack.enter_context(log.open("w"))
        engine = stack.enter_context(process(
            ["wesnoth", "--nocache", "--no-log-to-file", "--nosound", "--windowed", "--resolution", SIZE,
             "--userdata-dir", str(out / "userdata"), "--userconfig-dir", str(out / "config"),
             "--usercache-dir", str(out / "cache"), "--multiplayer", "--scenario", "Crownstone_Pass_1v1",
             "--era", "Crownstone_Pass_Era", "--rng-seed", "10",
             *[arg for side in range(1, 9) for arg in ("--controller", f"{side}:{'human' if side <= 2 else 'null'}")]],
            env=env, stdout=engine_log, stderr=subprocess.STDOUT,
        ))

        def xdo(*args):
            subprocess.run(["xdotool", *map(str, args)], check=True, env=env, timeout=30)

        def pointer(hex_center, click=False):
            xdo("mousemove", *hex_center)
            if click:
                time.sleep(0.18)
                xdo("click", 1)

        def wait(message, timeout=8):
            wait_for(f"DUELIST {message}", engine, log, timeout)

        def select_actor(origin):
            for _ in range(5):
                pointer(origin, click=True)
                time.sleep(0.55)
                if "DUELIST ACTOR SELECTED" in log.read_text(encoding="utf-8"):
                    break
            wait("ACTOR SELECTED")

        def still(name):
            subprocess.run([ffmpeg, "-v", "error", "-nostdin", "-f", "x11grab", "-draw_mouse", "0",
                            "-video_size", SIZE, "-i", display, "-frames:v", "1", str(out / f"{name}.png")], check=True)

        # Wait until the scenario is staged before taking focus on the private display.
        try:
            wait("READY", timeout=60)
            xdo("search", "--sync", "--onlyvisible", "--name", "Battle for Wesnoth", "windowfocus")
            time.sleep(0.8)
            pointer(PARK, click=True)
            still("board")
            recorder = stack.enter_context(process(
                [ffmpeg, "-v", "error", "-f", "x11grab", "-draw_mouse", "0", "-framerate", "30",
                 "-video_size", SIZE, "-i", display, "-an", "-c:v", "libx264", "-preset", "ultrafast",
                 "-crf", "14", "-pix_fmt", "yuv420p", str(out / "capture.mp4")], stdin=subprocess.PIPE, text=True,
            ))
            time.sleep(1.3)
            if take == "fog":
                pointer(END_TURN, click=True)
                pointer(PARK)
                wait("OPPOSING VIEW")
                time.sleep(1.7)
                still("opposing-view")
            if take in ("path", "fog"):
                origin = START if take == "path" else SCOUT
                destination = GOAL if take == "path" else GATE
                select_actor(origin)
                pointer(destination)
                still("preview")
                time.sleep(1.4)
                pointer(destination, click=True)
                wait("PASS")
                time.sleep(0.5)
                pointer(START if take == "fog" else (GATE if rank == 2 else GOAL))
                still("result")
                time.sleep(1.3)
            else:
                a, d = (GATE, START) if branch == "evasion" else (START, GATE)
                select_actor(a)
                pointer(d, click=True)
                time.sleep(0.5)
                if take == "forecast":
                    still("forecast")
                    time.sleep(2.4)
                else:
                    xdo("key", "Return")
                    wait("PASS", timeout=20)
                    time.sleep(0.5)
                    pointer(d)
                    still("result")
                    time.sleep(1.3)
            recorder.communicate("q\n", timeout=10)
            if recorder.returncode:
                raise SystemExit("FFmpeg failed to record the private display")
            if take == "forecast":
                xdo("key", "Escape")
                time.sleep(0.25)
                pointer(END_TURN, click=True)
                wait("PASS")
        except (SystemExit, subprocess.SubprocessError):
            still("failure")
            raise
    output = log.read_text(encoding="utf-8")
    if " error " in output:
        raise SystemExit(f"Wesnoth reported an error. See {log}")
    lines = [line for line in output.splitlines() if line.startswith("DUELIST ")]
    if lines.count("DUELIST PASS") != 1:
        raise SystemExit(f"Expected exactly one PASS in {log}")
    print("\n".join(lines), flush=True)


def encode(ffmpeg, control, result, destination, case):
    slow = ",setpts=1.25*PTS" if case in ("riposte-rank-4", "critical-strike-rank-4") else ""
    timing = f",{clipframe.crop()}{slow},fps={clipframe.FPS}"
    common = [ffmpeg, "-v", "error", "-nostdin", "-ss", "0.4", "-i", str(control),
              "-ss", "0.4", "-i", str(result), "-filter_complex",
              f"[0:v]setpts=PTS-STARTPTS[a];[1:v]setpts=PTS-STARTPTS[b];[a][b]concat=n=2:v=1:a=0{timing}[v]",
              "-map", "[v]", "-an", "-threads", "4"]
    mp4, webm, poster = (destination.with_suffix(f".{ext}") for ext in ("mp4", "webm", "webp"))
    subprocess.run([*common, "-c:v", "libx264", "-crf", "22", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
                    str(mp4)], check=True)
    subprocess.run([*common, "-c:v", "libvpx-vp9", "-b:v", "0", "-crf", "28", "-row-mt", "1", "-cpu-used", "2",
                    str(webm)], check=True)
    subprocess.run([ffmpeg, "-v", "error", "-nostdin", "-sseof", "-1", "-i", str(mp4),
                    "-frames:v", "1", "-c:v", "libwebp", "-quality", "84", str(poster)], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, help="empty output directory for private profiles, logs, and media")
    parser.add_argument("--case", choices=CASES, action="append", help="record just the named proof pair(s)")
    parser.add_argument("--ffmpeg", default="ffmpeg", help="FFmpeg with x11grab, H.264, VP9, and WebP")
    parser.add_argument("--ref", help="Git revision or tree for non-Ghost Step pairs")
    parser.add_argument("--ghost-step-ref", default="HEAD", help="Git revision or tree for the Ghost Step pairs")
    parser.add_argument("--capture-only", action="store_true", help="skip final encoding for an assertion repeat")
    args = parser.parse_args()
    version = subprocess.run(["wesnoth", "--version"], capture_output=True, text=True, check=True)
    if "Battle for Wesnoth 1.18.8\n" not in version.stdout:
        parser.error("The fixture targets Battle for Wesnoth 1.18.8")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("The output directory must be empty")
    if not args.capture_only:
        (out / "media").mkdir()
    for case in args.case or CASES:
        paths = []
        for role, (branch, rank, take) in zip(("control", "result"), CASES[case]):
            path = out / case / role
            if branch == "ghost_step":
                ref = args.ghost_step_ref
            else:
                ref = args.ref or ("HEAD" if branch == "critical_strike" else REF)
            revision = subprocess.check_output(["git", "rev-parse", "--verify", ref], cwd=ROOT, text=True).strip()
            stage(path, branch, rank, take, revision)
            capture(path, args.ffmpeg, branch, rank, take)
            paths.append(path / "capture.mp4")
        if not args.capture_only:
            encode(args.ffmpeg, *paths, out / "media" / f"duelist-{case}", case)


if __name__ == "__main__":
    main()
