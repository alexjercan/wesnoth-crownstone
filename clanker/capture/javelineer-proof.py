"""Record matched stock GUI Javelineer proofs on Wesnoth 1.18.8."""

import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import select
from shutil import copyfile
import subprocess as sp
import time

import record
import clipframe

PIN = "cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e"
CASES = ("kite", "set-javelin", "pinpoint-throw", "javelin-quiver")
PREFIX = "JAVELINEER "


def event(name, code):
    return f"\n[event]\n    name={name}\n    first_time_only=no\n{code}\n[/event]\n"


def stage(out, case, take, ref):
    addon = out / "userdata/data/add-ons/wesnoth-crownstone"
    addon.mkdir(parents=True)
    archive = sp.check_output(["git", "archive", ref, *record.INPUTS], cwd=record.ROOT)
    clipframe.extract(archive, addon)
    (addon / "capture").mkdir()
    copyfile(record.FIXTURE / "javelineer-proof.lua", addon / "capture/javelineer-proof.lua")
    scenario = addon / "scenarios/Crownstone_Pass.cfg"
    text = scenario.read_text(encoding="utf-8")
    assert text.count("[/multiplayer]") == 1 and text.count("theme=CP_Equipment") == 1
    events = event("prestart", f"""    [lua]
        code=<<wesnoth.dofile('~add-ons/wesnoth-crownstone/capture/javelineer-proof.lua')>>
    [/lua]
    [cp_javelineer_stage]
        proof={case}
        take={take}
    [/cp_javelineer_stage]""")
    for name, action, attrs in (
        ("turn refresh", "refresh", ""),
        ("moveto", "move", ""),
        ("pre attack", "pre_attack", ""),
        ("attacker hits", "hit", "role=A"),
        ("defender hits", "hit", "role=D"),
        ("attack end", "end_attack", ""),
        ("side turn end", "end_turn", ""),
    ):
        events += event(name, f"    [cp_javelineer_{action}]\n        {attrs}\n    [/cp_javelineer_{action}]")
    scenario.write_text(text.replace("theme=CP_Equipment", "theme=Default").replace(
        "[/multiplayer]", events + "[/multiplayer]"), encoding="utf-8")
    (out / "config").mkdir()
    (out / "config/preferences").write_text(
        "animate_map=yes\ngrid=yes\nturbo=no\nidle_anim=no\nshow_ai_moves=no\nfullscreen=no\n"
        "xresolution=1280\nyresolution=800\nmaximized=no\nconfirm_no_moves=no\nconfirm_end_turn=no\n"
        "skip_mp_side_init=yes\nscroll_threshold=1\n", encoding="utf-8",
    )
    (out / "capture-inputs.txt").write_text(f"{ref}\nWesnoth 1.18.8; seed 10\n{case} {take}\n", encoding="utf-8")


def capture(out, ff, case, take):
    log = out / "wesnoth.log"
    with ExitStack() as stack:
        xlog = stack.enter_context((out / "xvfb.log").open("w"))
        xvfb = stack.enter_context(record.process(
            ["Xvfb", "-displayfd", "1", "-screen", "0", record.SIZE + "x24", "-nolisten", "tcp"],
            stdout=sp.PIPE, stderr=xlog, text=True,
        ))
        if not select.select([xvfb.stdout], [], [], 5)[0] or not (number := xvfb.stdout.readline().strip()).isdigit():
            raise RuntimeError(f"Xvfb did not start: {out}")
        display = f":{number}"
        env = {**os.environ, "DISPLAY": display, "SDL_VIDEODRIVER": "x11", "LC_ALL": "C.UTF-8"}
        elog = stack.enter_context(log.open("w"))
        game = stack.enter_context(record.process(
            ["wesnoth", "--nocache", "--no-log-to-file", "--nosound", "--windowed", "--resolution", record.SIZE,
             "--userdata-dir", str(out / "userdata"), "--userconfig-dir", str(out / "config"),
             "--usercache-dir", str(out / "cache"), "--multiplayer", "--scenario", "Crownstone_Pass",
             "--era", "Crownstone_Pass_Era", "--turns", "4", "--rng-seed", "10",
             *[arg for side in range(1, 9) for arg in ("--controller", f"{side}:{'human' if side <= 2 else 'null'}")]],
            env=env, stdout=elog, stderr=sp.STDOUT,
        ))

        def wait(marker, timeout=15):
            record.wait_for(PREFIX + marker, game, log, timeout)

        def mouse(point, click=False):
            args = ["xdotool", "mousemove", "--sync", *map(str, point)]
            if click:
                args += ["sleep", "0.15", "click", "1"]
            sp.run(args, env=env, check=True, timeout=5)

        def key(name):
            sp.run(["xdotool", "key", name], env=env, check=True, timeout=5)

        def frame(name):
            sp.run([ff, "-v", "error", "-f", "x11grab", "-video_size", record.SIZE,
                    "-i", display, "-frames:v", "1", str(out / f"{name}.png")], check=True)

        wait("SIDE side=1 turn=1", 60)
        time.sleep(1.7)
        key("Escape")  # Dismiss the stock scenario objectives.
        time.sleep(0.35)
        frame("initial")
        recorder = stack.enter_context(record.process(
            [ff, "-v", "error", "-f", "x11grab", "-draw_mouse", "1", "-framerate", "30",
             "-video_size", record.SIZE, "-i", display, "-an", "-c:v", "libx264", "-threads", "3",
             "-preset", "ultrafast", "-crf", "12", "-pix_fmt", "yuv420p", str(out / "raw.mp4")],
            stdin=sp.PIPE, text=True,
        ))
        time.sleep(1.7)
        end_turn = (1191, 773)
        if case == "pinpoint-throw":
            # Give both local human sides their normal refresh, with no moves.
            mouse(end_turn, True)
            time.sleep(0.65)
            frame("end-turn-one")
            key("Return")
            wait("SIDE side=2 turn=1")
            time.sleep(1.5)
            frame("side-two")
            mouse(end_turn, True)
            time.sleep(0.65)
            frame("end-turn-two")
            key("Return")
        wait("READY")
        time.sleep(0.4)
        frame("ready")
        if case == "kite":
            firing, aim, start, retreat = (548, 616), (548, 716), (548, 116), (548, 216)
            mouse(start, True)
            mouse(firing)
            time.sleep(1.3)
            mouse(firing, True)
            wait("APPROACH")
            time.sleep(0.7)
        else:
            firing, aim, start = (548, 416), (548, 516), (548, 316)
        if case == "pinpoint-throw":
            mouse(start, True)
            mouse(firing, True)
            wait("FORECAST")
            time.sleep(1)
            if take == "result":
                mouse((1272, 354))
                time.sleep(1.7)
                frame("pinpoint-tooltip")
        if case != "kite":
            mouse(aim if case == "set-javelin" else firing)
            time.sleep(1.2)  # Keep the native sidebar rank and stats readable.
        mouse(firing, True)
        mouse(aim, True)
        time.sleep(2.6)
        frame("forecast")
        if case in ("kite", "set-javelin"):
            mouse((767, 599), True)  # Stock Attack button.
            wait("AFTER")
            time.sleep(1.2)
            if case == "kite":
                # The engine centers the camera on combat before the first strike.
                firing, retreat = (548, 466), (548, 66)
            mouse(firing if case == "kite" else aim, case == "kite")
            time.sleep(1.8)
            frame("after")
            if case == "kite":
                mouse(retreat)
                time.sleep(1.8)
                mouse(retreat, True)
                if take == "result":
                    wait("PASS")
                time.sleep(1.2)
                # After the move the engine scrolls back toward the retreat.
                mouse((548, 216) if take == "result" else firing)
                time.sleep(1.9)
                frame("retreat")
        recorder.communicate("q\n", timeout=10)
        if recorder.returncode:
            raise RuntimeError(f"FFmpeg failed: {out}")
        if case in ("pinpoint-throw", "javelin-quiver"):
            key("Escape")
            time.sleep(0.4)
        if case in ("pinpoint-throw", "javelin-quiver") or (case == "kite" and take == "control"):
            mouse(end_turn, True)
            time.sleep(0.7)
            frame("end-check")
            key("Return")
        wait("PASS")
        lines = [line for line in log.read_text(encoding="utf-8").splitlines() if line.startswith(PREFIX)]
        assert lines.count(PREFIX + "PASS") == 1 and not any(" error " in line for line in log.read_text().splitlines())
        print("\n".join(lines), flush=True)


def encode(out, ff, case):
    stem = out / f"javelineer-{case}-rank-4"
    concat = out / "inputs.txt"
    concat.write_text("file 'control/raw.mp4'\nfile 'result/raw.mp4'\n", encoding="utf-8")
    mp4, webm, webp = [str(stem.with_suffix(ext)) for ext in (".mp4", ".webm", ".webp")]
    # The shared clip frame at the top right keeps the turn, dialog and unit sidebar.
    crop = clipframe.crop("1024:640:256:0")
    common = [ff, "-v", "error", "-f", "concat", "-safe", "1", "-i", str(concat), "-vf", f"{crop},fps={clipframe.FPS}", "-an"]
    sp.run(common + ["-c:v", "libx264", "-threads", "4", "-crf", "18", "-pix_fmt", "yuv420p",
                     "-movflags", "+faststart", mp4], check=True)
    sp.run(common + ["-c:v", "libvpx-vp9", "-threads", "4", "-b:v", "0", "-crf", "25", "-row-mt", "1",
                     webm], check=True)
    poster = out / "result" / ("after.png" if case == "kite" else "forecast.png")
    sp.run([ff, "-v", "error", "-i", str(poster), "-vf", crop, "-frames:v", "1", "-c:v", "libwebp",
            "-quality", "90", webp], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, help="empty directory for two isolated takes and offline media")
    parser.add_argument("--case", choices=CASES, required=True)
    parser.add_argument("--ffmpeg", default="ffmpeg", help="FFmpeg with x11grab, libx264, libvpx-vp9 and libwebp")
    parser.add_argument("--ref", default=PIN, help="Git revision or tree to record")
    args = parser.parse_args()
    if "Battle for Wesnoth 1.18.8\n" not in sp.check_output(["wesnoth", "--version"], text=True):
        parser.error("The fixture targets Battle for Wesnoth 1.18.8")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("The output directory must be empty")
    ref = sp.check_output(["git", "rev-parse", "--verify", args.ref], cwd=record.ROOT, text=True).strip()
    for take in ("control", "result"):
        stage(out / take, args.case, take, ref)
        capture(out / take, args.ffmpeg, args.case, take)
    encode(out, args.ffmpeg, args.case)


if __name__ == "__main__":
    main()
