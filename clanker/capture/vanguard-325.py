"""Record issue #325 Vanguard proofs with real local GUI inputs."""

import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import re
import select
from shutil import copyfile
import subprocess
import time

from fireburst import INPUTS, ROOT, SIZE, process, wait_for
import clipframe

REF = "cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e"
CASES = (("hold_ground", 0), ("hold_ground", 4), ("iron_constitution", 4),
         ("anchor_stance", 0), ("anchor_stance", 4), ("intercept", 4))
POSTER_SEC = {"hold_ground": "4.55", "iron_constitution": "12.6",
              "anchor_stance": "3.3", "intercept": "18.5"}


def stage(out, case, rank, ref):
    addon = out / "userdata/data/add-ons/wesnoth-crownstone"
    (addon / "capture").mkdir(parents=True)
    archive = subprocess.check_output(["git", "archive", ref, *INPUTS], cwd=ROOT)
    clipframe.extract(archive, addon)
    copyfile(Path(__file__).with_suffix(".lua"), addon / "capture/vanguard-325.lua")
    path = addon / "scenarios/Crownstone_Pass.cfg"
    scenario = path.read_text().replace("    theme=CP_Equipment\n", "    suppress_end_turn_confirmation=yes\n")
    scenario = scenario.replace("    {DEFAULT_SCHEDULE}", "    {AFTERNOON}").replace("fog=yes", "fog=no")
    scenario, count = re.subn(r"(?ms)^        \[objectives\].*?^        \[/objectives\]\n", "", scenario)
    assert count == 1
    event = f"""
    [event]
        name=prestart
        [lua]
            code=<<
                wesnoth.dofile("~add-ons/wesnoth-crownstone/capture/vanguard-325.lua")
                for _, unit in ipairs(wesnoth.units.find_on_map {{}}) do unit:erase() end
            >>
        [/lua]
    [/event]
    [event]
        name=turn refresh
        [cp_vanguard_setup]
            case={case}
            rank={rank}
        [/cp_vanguard_setup]
    [/event]
"""
    for name, action in (("attack end", "attack_end"), ("attacker hits", "hit"),
                         ("enter hex", "enter"), ("turn refresh", "refresh")):
        event += f"""
    [event]
        name={name}
        first_time_only=no
        [cp_vanguard_{action}]
        [/cp_vanguard_{action}]
    [/event]
"""
    if case == "iron_constitution":
        event += """
    [event]
        name=start
        [set_menu_item]
            id=cp_capture_vanguard_buy
            description=Hero Upgrades
            [filter_location]
                x,y=16,24
            [/filter_location]
            [command]
                [cp_vanguard_buy]
                [/cp_vanguard_buy]
            [/command]
        [/set_menu_item]
    [/event]
"""
    assert scenario.count("[/multiplayer]") == 1
    path.write_text(scenario.replace("[/multiplayer]", event + "[/multiplayer]"))
    (out / "config").mkdir()
    (out / "config/preferences").write_text(
        "animate_map=yes\ngrid=yes\nturbo=no\nidle_anim=no\nshow_ai_moves=no\nfullscreen=no\n"
        "xresolution=1280\nyresolution=800\nmaximized=no\nconfirm_end_turn=no\n"
    )
    (out / "capture-inputs.txt").write_text(f"{ref}\n{case} R{rank}\nseed=10\n")


def capture(out, ffmpeg, case, rank):
    log = out / "wesnoth.log"
    with ExitStack() as stack:
        xvfb = stack.enter_context(process(
            ["Xvfb", "-displayfd", "1", "-screen", "0", SIZE + "x24", "-nolisten", "tcp"],
            stdout=subprocess.PIPE, stderr=stack.enter_context((out / "xvfb.log").open("w")), text=True,
        ))
        if not select.select([xvfb.stdout], [], [], 5)[0] or not (number := xvfb.stdout.readline().strip()).isdigit():
            raise RuntimeError("Private Xvfb did not start")
        display = f":{number}"
        engine = stack.enter_context(process(
            ["wesnoth", "--nocache", "--no-log-to-file", "--nosound", "--windowed", "--resolution", SIZE,
             "--userdata-dir", str(out / "userdata"), "--userconfig-dir", str(out / "config"),
             "--usercache-dir", str(out / "cache"), "--multiplayer", "--scenario", "Crownstone_Pass",
             "--era", "Crownstone_Pass_Era", "--turns", "6", "--rng-seed", "10",
             *[arg for side in range(1, 9) for arg in ("--controller", f"{side}:{'human' if side <= 2 else 'null'}")]],
            env={**os.environ, "DISPLAY": display, "SDL_VIDEODRIVER": "x11", "LC_ALL": "C.UTF-8"},
            stdout=stack.enter_context(log.open("w")), stderr=subprocess.STDOUT,
        ))
        wait_for("VANGUARD READY", engine, log, 60)
        time.sleep(1)
        xdo(display, "mousemove", 80, 650, "click", 1)
        time.sleep(0.35)
        recorder = stack.enter_context(process(
            [ffmpeg, "-v", "error", "-f", "x11grab", "-framerate", "30", "-video_size", SIZE,
             "-i", display, "-an", "-c:v", "libx264", "-preset", "ultrafast", "-crf", "12",
             "-pix_fmt", "yuv420p", str(out / "capture.mp4")], stdin=subprocess.PIPE, text=True,
        ))
        play(display, case)
        recorder.communicate("q\n", timeout=10)
        assert recorder.returncode == 0
        wait_for("VANGUARD PASS", engine, log, 4)
    evidence = [line for line in log.read_text().splitlines() if line.startswith("VANGUARD ")]
    assert evidence.count("VANGUARD PASS") == 1
    print("\n".join(evidence), flush=True)


def xdo(display, *args):
    subprocess.run(["xdotool", *map(str, args)], env={**os.environ, "DISPLAY": display}, check=True)


def play(display, case):
    def click(x, y, pause=0.45):
        xdo(display, "mousemove", x, y, "click", 1)
        time.sleep(pause)

    def key(name, pause=0.45):
        xdo(display, "key", name)
        time.sleep(pause)

    def attack(start, stop, confirm):
        click(*start)
        click(*stop, pause=1.6 if confirm else 2.4)
        if confirm:
            xdo(display, "mousemove", *start)
        key("Return" if confirm else "Escape", 4.0 if confirm else 0.6)

    def hover(point, pause=1.5):
        xdo(display, "mousemove", *point)
        time.sleep(pause)

    def end_turn(point):
        click(1190, 773, pause=0.9)
        click(80, 650, pause=0.6)
        hover(point)

    center, target = (550, 414), (550, 270)
    hover(center)
    if case == "hold_ground":
        attack(center, target, True)
        hover((490, 414), 0.15)
        hover(center)
        end_turn(center)
        end_turn(center)
    elif case == "iron_constitution":
        xdo(display, "click", 3)
        time.sleep(0.7)
        click(620, 431, pause=0.7)
        for _ in range(4):
            key("Down", 1.15)
            key("Return", 0.65)
        hover(target, 0.4)
        hover(center)
    elif case == "anchor_stance":
        attack(target, center, False)
        end_turn(center)
        attack(center, target, False)
        hover(center)
    else:
        end_turn(center)
        attack(target, center, False)
        end_turn(center)
        click(766, 414)
        hover((658, 342), 0.9)
        click(658, 342, pause=1.25)
        end_turn(center)
        attack(target, center, False)
        hover(center)
    time.sleep(1.35)


def encode(out, ffmpeg, case, recordings):
    media = out / "media"
    media.mkdir(exist_ok=True)
    stem = media / ("vanguard-" + case.replace("_", "-") + "-rank-4")
    inputs = [arg for path in recordings for arg in ("-i", str(path))]
    filters = []
    for i in range(len(recordings)):
        filters.append(f"[{i}:v]trim=start=0.25,setpts=PTS-STARTPTS[v{i}]")
    filters.append("".join(f"[v{i}]" for i in range(len(recordings)))
                   + f"concat=n={len(recordings)}:v=1:a=0,{clipframe.crop()},fps={clipframe.FPS}[v]")
    common = [ffmpeg, "-v", "error", "-nostdin", *inputs, "-filter_complex", ";".join(filters),
              "-map", "[v]", "-an"]
    mp4, webm, poster = (stem.with_suffix(f".{ext}") for ext in ("mp4", "webm", "webp"))
    subprocess.run([*common, "-c:v", "libx264", "-preset", "fast", "-crf", "21", "-pix_fmt", "yuv420p",
                    "-movflags", "+faststart", str(mp4)], check=True)
    subprocess.run([*common, "-c:v", "libvpx-vp9", "-b:v", "0", "-crf", "27", "-row-mt", "1",
                    "-cpu-used", "3", str(webm)], check=True)
    subprocess.run([ffmpeg, "-v", "error", "-nostdin", "-ss", POSTER_SEC[case], "-i", str(recordings[-1]),
                    "-vf", clipframe.crop(), "-frames:v", "1", "-c:v", "libwebp", "-quality", "84", str(poster)], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    parser.add_argument("--case", choices=sorted({case for case, _ in CASES}))
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--ref", default=REF, help="Git revision or tree to record")
    parser.add_argument("--no-encode", action="store_true", help="Keep raw takes only")
    args = parser.parse_args()
    version = subprocess.check_output(["wesnoth", "--version"], text=True)
    assert "Battle for Wesnoth 1.18.8\n" in version
    recordings = {}
    for case, rank in CASES:
        if args.case is None or case == args.case:
            out = args.out.resolve() / f"{case}-r{rank}"
            ref = subprocess.check_output(["git", "rev-parse", "--verify", args.ref], cwd=ROOT, text=True).strip()
            stage(out, case, rank, ref)
            capture(out, args.ffmpeg, case, rank)
            recordings.setdefault(case, []).append(out / "capture.mp4")
    if not args.no_encode:
        for case, paths in recordings.items():
            encode(args.out, args.ffmpeg, case, paths)


if __name__ == "__main__":
    main()
