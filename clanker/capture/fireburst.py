"""Record all five native Fireburst ranks from the fixed-art commit."""

import argparse
from contextlib import contextmanager, ExitStack
import os
from pathlib import Path
import select
from shutil import copyfile
import subprocess
import time

FIXTURE = Path(__file__).resolve().parent
ROOT = FIXTURE.parents[1]
SIZE = "1280x800"
REF = "6e2599e5e33c34eb782b2342726da71e361a2a19"
INPUTS = ("_main.cfg", "scenarios", "data", "eras", "gui", "images", "lua", "maps", "units")
EVENTS = """
    [event]
        name=prestart
        [set_variable]
            name=cp_hero_rework
            value=yes
        [/set_variable]
    [/event]
    [event]
        name=side 1 turn 2
        [lua]
            code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/capture/fireburst.lua")>>
        [/lua]
        [cp_capture_fireburst]
            rank={rank}
        [/cp_capture_fireburst]
    [/event]
"""


def stage(out, rank):
    addon = out / "userdata/data/add-ons/wesnoth-crownstone"
    addon.mkdir(parents=True)
    archive = subprocess.check_output(["git", "archive", REF, *INPUTS], cwd=ROOT)
    subprocess.run(["tar", "-xf", "-", "-C", str(addon)], input=archive, check=True)
    (addon / "capture").mkdir()
    copyfile(FIXTURE / "fireburst.lua", addon / "capture/fireburst.lua")
    (out / "capture-inputs.txt").write_text(f"{REF}\nFireburst rank {rank}\n", encoding="utf-8")
    path = addon / "scenarios/Crownstone_Pass.cfg"
    scenario = path.read_text(encoding="utf-8")
    assert scenario.count("[/multiplayer]") == 1
    path.write_text(scenario.replace("[/multiplayer]", EVENTS.format(rank=rank) + "[/multiplayer]"), encoding="utf-8")
    (out / "config").mkdir()
    (out / "config/preferences").write_text(
        "animate_map=yes\ngrid=yes\nturbo=no\nidle_anim=no\nshow_ai_moves=no\nfullscreen=no\n"
        "xresolution=1280\nyresolution=800\nmaximized=no\n", encoding="utf-8",
    )


@contextmanager
def process(args, **kwargs):
    proc = subprocess.Popen(args, **kwargs)
    try:
        yield proc
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()


def wait_for(marker, engine, log, timeout):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        lines = log.read_text(encoding="utf-8").splitlines()
        if any(" error " in line for line in lines) or engine.poll() is not None:
            break
        if marker in lines:
            return
        time.sleep(0.05)
    raise SystemExit(f"Did not reach {marker}. See {log}")


def capture(out, ffmpeg, rank):
    marker = f"FIREBURST {rank}"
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
        engine = stack.enter_context(process(
            ["wesnoth", "--nocache", "--no-log-to-file", "--nosound", "--windowed", "--resolution", SIZE,
             "--userdata-dir", str(out / "userdata"), "--userconfig-dir", str(out / "config"),
             "--usercache-dir", str(out / "cache"), "--multiplayer", "--scenario", "Crownstone_Pass",
             "--era", "Crownstone_Pass_Era", "--turns", "6", "--rng-seed", "10",
             "--controller", "1:ai", "--controller", "2:ai", "--controller", "3:null",
             "--controller", "4:null", "--controller", "5:null", "--controller", "6:null"],
            env={**os.environ, "DISPLAY": display, "SDL_VIDEODRIVER": "x11", "LC_ALL": "C.UTF-8"},
            stdout=engine_log, stderr=subprocess.STDOUT,
        ))
        wait_for(f"{marker} READY", engine, log, 60)
        recorder = stack.enter_context(process(
            [ffmpeg, "-loglevel", "error", "-f", "x11grab", "-draw_mouse", "0", "-framerate", "30",
             "-video_size", SIZE, "-i", display, "-an", "-c:v", "libx264", "-preset", "ultrafast",
             "-crf", "12", "-pix_fmt", "yuv420p", str(out / "capture.mp4")],
            stdin=subprocess.PIPE, text=True,
        ))
        wait_for(f"{marker} PASS", engine, log, 25)
        recorder.communicate("q\n", timeout=10)
        if recorder.returncode:
            raise SystemExit("FFmpeg capture failed. Use an FFmpeg build with x11grab and libx264.")
    for line in log.read_text(encoding="utf-8").splitlines():
        if line.startswith(marker):
            print(line, flush=True)


def encode(raw, destination, ffmpeg, rank):
    stem = destination / f"fireburst-rank-{rank}"
    common = [ffmpeg, "-v", "error", "-nostdin", "-ss", "0.4", "-i", str(raw),
              "-vf", "crop=480:550:350:30,setpts=1.25*PTS,fps=24", "-t", "5.75", "-an"]
    mp4, webm, poster = (stem.with_suffix(f".{ext}") for ext in ("mp4", "webm", "webp"))
    subprocess.run([*common, "-c:v", "libx264", "-crf", "22", "-pix_fmt", "yuv420p",
                    "-movflags", "+faststart", str(mp4)], check=True)
    subprocess.run([*common, "-c:v", "libvpx-vp9", "-b:v", "0", "-crf", "26", "-row-mt", "1",
                    str(webm)], check=True)
    subprocess.run([ffmpeg, "-v", "error", "-nostdin", "-i", str(mp4), "-frames:v", "1",
                    "-c:v", "libwebp", "-quality", "82", str(poster)], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, help="empty output directory for private profiles, logs, and media")
    parser.add_argument("--rank", type=int, choices=range(1, 6), help="record just one rank")
    parser.add_argument("--ffmpeg", default="ffmpeg", help="FFmpeg executable with x11grab and media encoders")
    args = parser.parse_args()
    version = subprocess.run(["wesnoth", "--version"], capture_output=True, text=True, check=True)
    if "Battle for Wesnoth 1.18.8\n" not in version.stdout:
        parser.error("The fixture targets Battle for Wesnoth 1.18.8")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("The output directory must be empty")
    media = out / "media"
    media.mkdir()
    for rank in [args.rank] if args.rank else range(1, 6):
        case = out / f"rank-{rank}"
        stage(case, rank)
        capture(case, args.ffmpeg, rank)
        encode(case / "capture.mp4", media, args.ffmpeg, rank)


if __name__ == "__main__":
    main()
