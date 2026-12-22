"""Record the #326 Shieldbearer comparisons in private Wesnoth 1.18.8 profiles."""

import argparse
import json
from contextlib import ExitStack
import os
from pathlib import Path
import select
from shutil import copyfile
import subprocess as sp
import time

from record import FIXTURE, INPUTS, ROOT, SIZE, process, wait_for
import clipframe

REF = "cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e"
CASES = ("shield-lock", "heavy-footing", "shock", "guard-aura")
EVENTS = """
    [event]
        name=side 1 turn 1 refresh
        [lua]
            code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/capture/shieldbearer-326.lua")>>
        [/lua]
        [cp_capture_shield_setup]
            case={case}
            rank={rank}
        [/cp_capture_shield_setup]
    [/event]
    [event]
        name=attacker hits
        first_time_only=no
        [cp_capture_shield_hit]
        [/cp_capture_shield_hit]
    [/event]
    [event]
        name=attack end
        [cp_capture_shield_result]
        [/cp_capture_shield_result]
    [/event]
    [event]
        name=side 2 turn 1 refresh
        [cp_capture_shield_refresh]
        [/cp_capture_shield_refresh]
    [/event]
"""


def stage(out, case, rank):
    addon = out / "userdata/data/add-ons/wesnoth-crownstone"
    addon.mkdir(parents=True)
    archive = sp.check_output(["git", "archive", REF, *INPUTS], cwd=ROOT)
    clipframe.extract(archive, addon)
    (addon / "capture").mkdir()
    copyfile(FIXTURE / "shieldbearer-326.lua", addon / "capture/shieldbearer-326.lua")
    path = addon / "scenarios/Crownstone_Pass.cfg"
    cfg = path.read_text().replace("theme=CP_Equipment", "theme=Default")
    cfg = cfg.replace("        canrecruit=yes\n", "        no_leader=yes\n")
    cfg = cfg.replace("        fog=yes\n", "        fog=no\n")
    cfg = cfg.replace("    {CP_BANK_LIGHTING}\n", "")
    # This is a fixed stage, not a match. Keep the refresh and combat hooks.
    start = cfg.index("    [event]\n        name=prestart\n        [cp_setup]")
    end = cfg.index("    [/event]", start) + len("    [/event]\n")
    cfg = cfg[:start] + """    [event]
        name=prestart
        [objectives]
            silent=yes
        [/objectives]
    [/event]
""" + cfg[end:]
    cfg = cfg.replace("[/multiplayer]", EVENTS.format(case=case, rank=rank) + "[/multiplayer]")
    path.write_text(cfg)
    (out / "capture-inputs.txt").write_text(f"{REF}\n{case} take {rank}\n")
    (out / "config").mkdir()
    (out / "config/preferences").write_text(
        "animate_map=no\ngrid=yes\nturbo=no\nidle_anim=no\nshow_ai_moves=no\nfullscreen=no\n"
        "xresolution=1280\nyresolution=800\nmaximized=no\nconfirm_no_moves=no\n"
    )


def record(out, case, rank, ffmpeg):
    log = out / "wesnoth.log"
    with ExitStack() as stack:
        xvfb = stack.enter_context(process(
            ["Xvfb", "-displayfd", "1", "-screen", "0", SIZE + "x24", "-nolisten", "tcp"],
            stdout=sp.PIPE, stderr=stack.enter_context((out / "xvfb.log").open("w")), text=True,
        ))
        assert select.select([xvfb.stdout], [], [], 5)[0]
        display = ":" + xvfb.stdout.readline().strip()
        env = {**os.environ, "DISPLAY": display, "SDL_VIDEODRIVER": "x11", "LC_ALL": "C.UTF-8"}
        sp.run(["xdotool", "mousemove", "40", "100"], env=env, check=True)
        recorder = stack.enter_context(process(
            [ffmpeg, "-loglevel", "error", "-f", "x11grab", "-draw_mouse", "0", "-framerate", "30",
             "-video_size", SIZE, "-i", display, "-an", "-c:v", "libx264", "-threads", "2", "-preset", "ultrafast",
             "-crf", "12", "-pix_fmt", "yuv420p", out / "capture.mp4"], stdin=sp.PIPE, text=True,
        ))
        engine = stack.enter_context(process(
            ["wesnoth", "--nocache", "--no-log-to-file", "--nosound", "--windowed", "--resolution", SIZE,
             "--userdata-dir", out / "userdata", "--userconfig-dir", out / "config", "--usercache-dir", out / "cache",
             "--multiplayer", "--scenario", "Crownstone_Pass", "--era", "Crownstone_Pass_Era", "--rng-seed", "10",
             "--turns", "6", "--controller", "1:human", "--controller", "2:human",
             *[arg for i in range(3, 9) for arg in ("--controller", f"{i}:null")]],
            env=env, stdout=stack.enter_context(log.open("w")), stderr=sp.STDOUT,
        ))

        def wait(marker):
            wait_for("SHIELDBEARER " + marker, engine, log, 35)

        def click(x, y):
            sp.run(["xdotool", "mousemove", str(x), str(y), "click", "1"], env=env, check=True)

        def hover_defender():
            sp.run(["xdotool", "mousemove", "480", "415", "mousemove", "548", "414"], env=env, check=True)

        marks = {}
        wait("READY")
        time.sleep(1)
        click(150, 500)  # Dismiss the initial objectives overlay.
        hover_defender()
        marks["board"] = time.monotonic()
        time.sleep(2)
        click(548, 486)
        time.sleep(0.35)
        click(548, 414)
        marks["dialog"] = time.monotonic()
        if case != "guard-aura":
            time.sleep(0.7)
            marks["attack"] = time.monotonic()
            sp.run(["xdotool", "key", "Return"], env=env, check=True)
        if case == "shield-lock":
            wait("END TURN")
            hover_defender()
            time.sleep(2.4)
            click(1190, 770)
            time.sleep(0.8)
            sp.run(["xdotool", "key", "Return"], env=env, check=True)
        wait("PASS")
        if case != "guard-aura":
            hover_defender()
        time.sleep(3)
        end = time.monotonic()
        recorder.communicate("q\n", timeout=10)
        assert recorder.returncode == 0
        (out / "seconds-before-end.json").write_text(json.dumps({key: end - t for key, t in marks.items()}))
    for line in log.read_text().splitlines():
        if line.startswith("SHIELDBEARER "):
            print(line)


def export(case, control, result, out, ffmpeg):
    inputs, filters, parts = [], [], []
    crop = clipframe.crop({"guard-aura": "688:510:296:150", "shield-lock": "860:704:420:96"}.get(case, "388:400:354:226"))
    for i, take in enumerate((control, result)):
        raw = take / "capture.mp4"
        duration = float(sp.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                                          "-of", "csv=p=0", raw], text=True))
        marks = json.loads((take / "seconds-before-end.json").read_text())
        inputs += ["-i", raw]
        start = duration - marks["board"] + 0.28
        if case == "guard-aura":
            spans = [(start, duration - 0.12)]
        else:
            # Skip the setup-only combat dialog with forced hit chances.
            spans = [(start, start + 1.4), (duration - marks["attack"] + 0.12, duration - 0.22)]
        source = f"[{i}:v]"
        if len(spans) == 2:
            filters.append(f"{source}split[base{i}][fight{i}]")
            sources = [f"[base{i}]", f"[fight{i}]"]
        else:
            sources = [source]
        for (start, end), source in zip(spans, sources):
            label = f"[s{len(parts)}]"
            filters.append(f"{source}trim=start={start:.3f}:end={end:.3f},setpts=PTS-STARTPTS,{crop}{label}")
            parts.append(label)
    filters.append("".join(parts) + f"concat=n={len(parts)}:v=1:a=0,fps={clipframe.FPS}[v]")
    stem = out / f"shieldbearer-{case}-rank-4"
    for ext, codec in (("mp4", ["-c:v", "libx264", "-crf", "20", "-movflags", "+faststart"]),
                       ("webm", ["-c:v", "libvpx-vp9", "-crf", "28", "-b:v", "0", "-row-mt", "1"])):
        sp.run([ffmpeg, "-v", "error", *inputs, "-filter_complex_threads", "2", "-filter_complex", ";".join(filters),
                "-map", "[v]", "-an", "-pix_fmt", "yuv420p", "-threads", "2", *codec, stem.with_suffix(f".{ext}")],
               check=True)
    sp.run([ffmpeg, "-v", "error", "-i", stem.with_suffix(".mp4"), "-frames:v", "1", "-c:v", "libwebp",
            "-threads", "2", "-quality", "82", stem.with_suffix(".webp")], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ffmpeg", default="ffmpeg")
    commands = parser.add_subparsers(dest="command", required=True)
    capture = commands.add_parser("capture")
    capture.add_argument("case", choices=CASES)
    capture.add_argument("rank", type=int, choices=(0, 4))
    capture.add_argument("out", type=Path)
    publish = commands.add_parser("export")
    publish.add_argument("case", choices=CASES)
    publish.add_argument("control", type=Path)
    publish.add_argument("result", type=Path)
    publish.add_argument("out", type=Path)
    args = parser.parse_args()
    if args.command == "export":
        export(args.case, args.control, args.result, args.out, args.ffmpeg)
        return
    assert "Battle for Wesnoth 1.18.8\n" in sp.check_output(["wesnoth", "--version"], text=True)
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("The output directory must be empty")
    stage(out, args.case, args.rank)
    record(out, args.case, args.rank, args.ffmpeg)


if __name__ == "__main__":
    main()
