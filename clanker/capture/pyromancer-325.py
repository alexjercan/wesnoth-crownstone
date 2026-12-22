"""Record issue #325 Pyromancer proofs with real local GUI inputs."""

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
CASES = (("cinderfield", 4), ("ember_brand", 4), ("backdraft", 0), ("backdraft", 4), ("spellshield", 4))


def stage(out, case, rank, revision):
    addon = out / "userdata/data/add-ons/wesnoth-crownstone"
    (addon / "capture").mkdir(parents=True)
    archive = subprocess.check_output(["git", "archive", revision, *INPUTS], cwd=ROOT)
    clipframe.extract(archive, addon)
    copyfile(Path(__file__).with_suffix(".lua"), addon / "capture/pyromancer-325.lua")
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
                wesnoth.dofile("~add-ons/wesnoth-crownstone/capture/pyromancer-325.lua")
                for _, unit in ipairs(wesnoth.units.find_on_map {{}}) do unit:erase() end
            >>
        [/lua]
    [/event]
    [event]
        name=turn refresh
        [cp_pyro_setup]
            case={case}
            rank={rank}
        [/cp_pyro_setup]
    [/event]
"""
    for name, action in (("attack end", "attack_end"), ("defender hits", "reply"),
                         ("enter hex", "enter"), ("turn refresh", "refresh")):
        event += f"""
    [event]
        name={name}
        first_time_only=no
        [cp_pyro_{action}]
        [/cp_pyro_{action}]
    [/event]
"""
    assert scenario.count("[/multiplayer]") == 1
    path.write_text(scenario.replace("[/multiplayer]", event + "[/multiplayer]"))
    (out / "config").mkdir()
    (out / "config/preferences").write_text(
        "animate_map=yes\ngrid=yes\nturbo=no\nidle_anim=no\nshow_ai_moves=no\nfullscreen=no\n"
        "xresolution=1280\nyresolution=800\nmaximized=no\nconfirm_end_turn=no\nmouse_scrolling=no\n"
    )
    (out / "capture-inputs.txt").write_text(f"{revision}\n{case} R{rank}\nseed=10\n")


def capture(out, ffmpeg, case, rank, save):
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
        wait_for("PYRO READY", engine, log, 60)
        time.sleep(1)
        xdo(display, "mousemove", 80, 650, "click", 1)
        time.sleep(0.35)
        recorder = stack.enter_context(process(
            [ffmpeg, "-v", "error", "-f", "x11grab", "-framerate", "30", "-video_size", SIZE,
             "-i", display, "-an", "-c:v", "libx264", "-preset", "ultrafast", "-crf", "12",
             "-pix_fmt", "yuv420p", str(out / "capture.mp4")], stdin=subprocess.PIPE, text=True,
        ))
        play(display, case)
        wait_for("PYRO PASS", engine, log, 12)
        recorder.communicate("q\n", timeout=10)
        assert recorder.returncode == 0
        if save:
            xdo(display, "key", "colon", "type", "save PyromancerProof")
            xdo(display, "key", "Return")
            time.sleep(1.5)
            if not list((out / "userdata/saves").glob("*PyromancerProof*")):
                raise SystemExit(f"Save not found. See {log}")
    evidence = [line for line in log.read_text().splitlines() if line.startswith("PYRO ")]
    assert evidence.count("PYRO PASS") == 1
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
        key("Return" if confirm else "Escape", 4.0 if confirm else 0.6)

    def show_brand():
        xdo(display, "mousemove", *target)
        time.sleep(0.3)
        xdo(display, "mousemove", 1272, 354)
        time.sleep(2.0)

    def end_turn():
        xdo(display, "mousemove", 1190, 773)
        time.sleep(0.2)
        xdo(display, "click", 1)
        time.sleep(0.9)
        click(80, 650, pause=1.2)  # Dismiss the first-turn objectives if shown.

    caster, target, first, second = (550, 414), (550, 270), (442, 198), (658, 198)
    time.sleep(1.7)
    if case == "backdraft":
        attack(target, caster, True)
    elif case == "spellshield":
        attack(target, caster, False)
        attack(second, caster, False)
        end_turn()
        end_turn()
        attack(target, caster, False)
        attack(second, caster, False)
    else:
        attack(caster, target, True)
        if case == "ember_brand":
            show_brand()
        end_turn()
        if case == "cinderfield":
            click(*target)
            click(550, 126, pause=0.9)
            click(*first)
            click(*target, pause=1.9)
            click(*target)
            click(442, 342, pause=0.9)
            click(*second)
            click(*target, pause=1.9)
        else:
            show_brand()
            end_turn()
            end_turn()
            xdo(display, "mousemove", *target)
    time.sleep(1.8)


def encode(out, ffmpeg, case, recordings, poster_at):
    media = out / "media"
    media.mkdir(exist_ok=True)
    stem = media / (case.replace("_", "-") + "-rank-4")
    inputs = [arg for path in recordings for arg in ("-i", str(path))]
    filters = []
    for i in range(len(recordings)):
        filters.append(f"[{i}:v]trim=start=0.25,setpts=PTS-STARTPTS[v{i}]")
    filters.append("".join(f"[v{i}]" for i in range(len(recordings)))
                   + f"concat=n={len(recordings)}:v=1:a=0,{clipframe.crop()},fps={clipframe.FPS}[v]")
    common = [ffmpeg, "-v", "error", "-nostdin", *inputs, "-filter_complex", ";".join(filters),
              "-map", "[v]", "-an"]
    mp4, webm, poster = (stem.with_suffix(f".{ext}") for ext in ("mp4", "webm", "webp"))
    subprocess.run([*common, "-c:v", "libx264", "-crf", "21", "-pix_fmt", "yuv420p",
                    "-movflags", "+faststart", str(mp4)], check=True)
    subprocess.run([*common, "-c:v", "libvpx-vp9", "-b:v", "0", "-crf", "27", "-row-mt", "1",
                    str(webm)], check=True)
    subprocess.run([ffmpeg, "-v", "error", "-nostdin", "-ss", str(poster_at), "-i", str(mp4), "-frames:v", "1",
                    "-c:v", "libwebp", "-quality", "84", str(poster)], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    parser.add_argument("--case", choices=sorted({case for case, _ in CASES}))
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--revision", default=REF, help="committed add-on revision to stage")
    parser.add_argument("--poster-at", type=float, default=0, help="poster timestamp in the encoded clip")
    parser.add_argument("--save", action="store_true", help="save the completed take for replay verification")
    args = parser.parse_args()
    version = subprocess.check_output(["wesnoth", "--version"], text=True)
    assert "Battle for Wesnoth 1.18.8\n" in version
    revision = subprocess.check_output(["git", "rev-parse", args.revision], cwd=ROOT, text=True).strip()
    recordings = {}
    for case, rank in CASES:
        if args.case is None or case == args.case:
            out = args.out.resolve() / f"{case}-r{rank}"
            stage(out, case, rank, revision)
            capture(out, args.ffmpeg, case, rank, args.save)
            recordings.setdefault(case, []).append(out / "capture.mp4")
    for case, paths in recordings.items():
        encode(args.out, args.ffmpeg, case, paths, args.poster_at)


if __name__ == "__main__":
    main()
