"""Capture #370 from a private snapshot of the current Wesnoth worktree."""

import argparse
from contextlib import ExitStack
import hashlib
import os
from pathlib import Path
import select
from shutil import copyfile, copytree
import subprocess as sp
import time

import record


EVENTS = """
    [event]
        name=side 1 turn 2
        [lua]
            code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/capture/shop-feedback-370.lua")>>
        [/lua]
        [cp_shop_feedback_capture_setup]
            mode={mode}
        [/cp_shop_feedback_capture_setup]
    [/event]
    [event]
        name=turn refresh
        first_time_only=no
        [filter_condition]
            [variable]
                name=turn_number
                equals=2
            [/variable]
        [/filter_condition]
        [cp_shop_feedback_capture_refresh]
        [/cp_shop_feedback_capture_refresh]
    [/event]
"""


def stage(out, mode, seed):
    addon = out / "userdata/data/add-ons/wesnoth-crownstone"
    addon.mkdir(parents=True)
    for name in record.INPUTS:
        source = record.ROOT / name
        if source.is_dir():
            copytree(source, addon / name)
        else:
            copyfile(source, addon / name)
    fixture = addon / "capture"
    fixture.mkdir()
    copyfile(record.FIXTURE / "shop-feedback-370.lua", fixture / "shop-feedback-370.lua")
    path = addon / "scenarios/Crownstone_Pass.cfg"
    scenario = path.read_text(encoding="utf-8")
    assert scenario.count("[/multiplayer]") == 1
    path.write_text(scenario.replace("[/multiplayer]", EVENTS.format(mode=mode) + "[/multiplayer]"), encoding="utf-8")
    revision = sp.check_output(["git", "rev-parse", "HEAD"], cwd=record.ROOT, text=True).strip()
    (out / "capture-inputs.txt").write_text(f"{revision}\n{mode} seed={seed}\n" + "".join(
        f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.relative_to(addon)}\n"
        for p in sorted(addon.rglob("*")) if p.is_file()), encoding="utf-8")
    (out / "config").mkdir()
    (out / "config/preferences").write_text(
        "animate_map=no\ngrid=yes\nturbo=no\nidle_anim=no\nshow_ai_moves=no\nfullscreen=no\n"
        "show_tips=no\nscroll_to_leader=no\nmusic=no\nUI_sound=no\nturn_bell=no\nsample_rate=44100\n",
        encoding="utf-8",
    )


def capture(out, mode, ffmpeg, seed):
    log = out / "wesnoth.log"
    pcm = out / "sdl-audio.raw"
    video = out / "screen.mp4"
    with ExitStack() as stack:
        xlog = stack.enter_context((out / "xvfb.log").open("w"))
        xvfb = stack.enter_context(record.process(
            ["Xvfb", "-displayfd", "1", "-screen", "0", record.SIZE + "x24", "-nolisten", "tcp"],
            stdout=sp.PIPE, stderr=xlog, text=True,
        ))
        if not select.select([xvfb.stdout], [], [], 5)[0] or not (number := xvfb.stdout.readline().strip()).isdigit():
            raise RuntimeError("Private Xvfb did not start")
        display = f":{number}"
        env = {**os.environ, "DISPLAY": display, "SDL_VIDEODRIVER": "x11", "LC_ALL": "C.UTF-8",
               "SDL_AUDIODRIVER": "disk", "SDL_DISKAUDIOFILE": str(pcm)}
        stream = stack.enter_context(log.open("w"))
        engine = stack.enter_context(record.process([
            "wesnoth", "--nocache", "--no-log-to-file", "--windowed", "--resolution", record.SIZE,
            "--userdata-dir", str(out / "userdata"), "--userconfig-dir", str(out / "config"),
            "--usercache-dir", str(out / "cache"), "--multiplayer", "--scenario", "Crownstone_Pass",
            "--era", "Crownstone_Pass_Era", "--turns", "6", "--rng-seed", str(seed),
            "--controller", "1:ai", "--controller", "2:ai", "--controller", "3:null", "--controller", "4:null",
            "--controller", "5:null", "--controller", "6:null",
        ], env=env, stdout=stream, stderr=sp.STDOUT))
        record.wait_for("SHOP370 READY", engine, log, 45)
        # SDL's disk backend writes the stereo signed 16-bit mixer output. Start
        # the audio near the first frame; allow one mixer buffer of uncertainty.
        audio_offset = pcm.stat().st_size / (44100 * 2 * 2) if pcm.exists() else None
        recorder = stack.enter_context(record.process([
            ffmpeg, "-loglevel", "error", "-f", "x11grab", "-draw_mouse", "0", "-framerate", "30",
            "-video_size", record.SIZE, "-i", display, "-an", "-c:v", "libx264", "-preset", "veryfast",
            "-crf", "24", "-pix_fmt", "yuv420p", str(video),
        ], stdin=sp.PIPE, text=True))
        if mode == "status":
            for name in ("sidebar", "inspect"):
                record.wait_for("SHOP370 " + name.upper(), engine, log, 10)
                time.sleep(0.35)
                sp.run(["magick", "import", "-window", "root", str(out / (name + ".png"))], env=env, check=True)
                if name == "sidebar":
                    # At 1280x800 this is the native status report's overflow indicator.
                    sp.run(["xdotool", "mousemove", "1271", "355"], env=env, check=True)
                    time.sleep(0.65)
                    sp.run(["magick", "import", "-window", "root", str(out / "sidebar-tooltip.png")],
                           env=env, check=True)
                    sp.run(["xdotool", "mousemove", "1095", "790"], env=env, check=True)
            time.sleep(0.6)
            sp.run(["xdotool", "key", "Escape"], env=env, check=True)
        record.wait_for("SHOP370 PASS", engine, log, 15)
        recorder.communicate("q\n", timeout=10)
        if recorder.returncode:
            raise RuntimeError("FFmpeg video capture failed")
    result = out / (mode + ".mp4")
    if audio_offset is None:
        video.rename(result)
    else:
        sp.run([ffmpeg, "-loglevel", "error", "-i", str(video), "-ss", str(audio_offset),
                "-f", "s16le", "-ar", "44100", "-ac", "2", "-i", str(pcm),
                "-map", "0:v", "-map", "1:a", "-c:v", "copy", "-c:a", "aac", "-b:a", "96k",
                "-shortest", "-movflags", "+faststart", str(result)], check=True)
    for line in log.read_text(encoding="utf-8").splitlines():
        if line.startswith("SHOP370"):
            print(line)
    print(result)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("heal", "strike", "status"))
    parser.add_argument("output", type=Path, help="New directory for evidence, logs, and the private profile")
    parser.add_argument("--ffmpeg", default="ffmpeg", help="FFmpeg with x11grab, libx264, and AAC")
    parser.add_argument("--seed", type=int, default=10)
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir()
    stage(out, args.mode, args.seed)
    capture(out, args.mode, args.ffmpeg, args.seed)


if __name__ == "__main__":
    main()
