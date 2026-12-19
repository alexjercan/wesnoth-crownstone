"""Record a pinned Crownstone Pass ability fixture on a private Xvfb display."""

import argparse
from contextlib import contextmanager, ExitStack
import os
from pathlib import Path
from shutil import copyfile
import select
import subprocess
import time

FIXTURE = Path(__file__).resolve().parent
ROOT = FIXTURE.parents[1]
SIZE = "1280x800"
HERO_DEMOS = (
    "vanguard", "archer", "pyromancer", "shieldbearer", "duelist", "rider", "general", "frostcaller", "lightkeeper",
)
PINNED_REF = "686426205ae3e072ca5620748ef1642b3ecac02b"
DEMO_REFS = {
    "archer": "6debd3a23b835acd43af7111c1487d5a4d2852df",
    "pyromancer": "2c80966a730b578ba04c7d2202af6511ce1561bc",
}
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
            code=<<wesnoth.dofile("~add-ons/wesnoth_moba/capture/{fixture}.lua")>>
        [/lua]
        [{action}]
            {parameter}
        [/{action}]
    [/event]
"""


def stage(out, demo, rank):
    is_fan = demo == "javelin-fan"
    fixture = "javelin-fan" if is_fan else "hero-demos"
    action = "cp_capture_javelin_fan" if is_fan else "cp_capture_hero_demo"
    addon = out / "userdata/data/add-ons/wesnoth_moba"
    addon.mkdir(parents=True)
    # Archive committed inputs, never link into the work tree being verified in parallel.
    revision = DEMO_REFS.get(demo, PINNED_REF)
    archive = subprocess.check_output(["git", "archive", revision, *INPUTS], cwd=ROOT)
    subprocess.run(["tar", "-xf", "-", "-C", str(addon)], input=archive, check=True)
    (addon / "capture").mkdir()
    copyfile(FIXTURE / f"{fixture}.lua", addon / f"capture/{fixture}.lua")
    description = f"{demo} rank {rank}" if is_fan else demo
    (out / "capture-inputs.txt").write_text(f"{revision}\n{description}\n", encoding="utf-8")
    path = addon / "scenarios/Crownstone_Pass.cfg"
    scenario = path.read_text(encoding="utf-8")
    assert scenario.count("[/multiplayer]") == 1
    parameter = f"rank={rank}" if is_fan else f"demo={demo}"
    events = EVENTS.format(fixture=fixture, action=action, parameter=parameter)
    path.write_text(scenario.replace("[/multiplayer]", events + "[/multiplayer]"), encoding="utf-8")
    config = out / "config"
    config.mkdir()
    (config / "preferences").write_text(
        "animate_map=yes\ngrid=yes\nturbo=no\nidle_anim=no\nshow_ai_moves=no\nfullscreen=no\n"
        "xresolution=1280\nyresolution=800\nmaximized=no\n",
        encoding="utf-8",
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
        text = log.read_text(encoding="utf-8")
        if " error " in text or engine.poll() is not None:
            break
        if marker in text:
            return
        time.sleep(0.05)
    raise SystemExit(f"Did not reach {marker}. See {log}")


def capture(out, ffmpeg, demo):
    marker = "JAVELIN FAN" if demo == "javelin-fan" else f"ABILITY DEMO {demo}"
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
            print(line)


def main(fan_only=False):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, help="empty output directory for the profile, logs, and raw recording")
    if not fan_only:
        parser.add_argument("--demo", choices=HERO_DEMOS, required=True)
    else:
        parser.add_argument("--rank", type=int, choices=(1, 4, 5), default=4)
    parser.add_argument("--ffmpeg", default="ffmpeg", help="FFmpeg executable with x11grab and libx264")
    args = parser.parse_args()
    version = subprocess.run(["wesnoth", "--version"], capture_output=True, text=True, check=True)
    if "Battle for Wesnoth 1.18.8\n" not in version.stdout:
        parser.error("The fixture targets Battle for Wesnoth 1.18.8")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("The output directory must be empty")
    demo = "javelin-fan" if fan_only else args.demo
    stage(out, demo, args.rank if fan_only else None)
    capture(out, args.ffmpeg, demo)


if __name__ == "__main__":
    main()
