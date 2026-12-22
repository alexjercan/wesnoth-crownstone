"""Record the #325 Archer proofs in the stock local Wesnoth GUI."""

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
SEED = 1
CASES = {"steady_aim": (4,), "woodcraft": (3, 4), "aimed_shot": (0, 4), "quiet_draw": (0, 4)}
CENTER, NORTH, SCOUT = (550, 414), (550, 270), (550, 126)
PARK, END = (80, 650), (1190, 773)


def event(name, action, settings=""):
    return f"""
    [event]
        name={name}
        first_time_only=no
        priority=-10
        [cp_archer_{action}]
{settings}
        [/cp_archer_{action}]
    [/event]
"""


def stage(out, case, rank, seed):
    addon = out / "userdata/data/add-ons/wesnoth-crownstone"
    (addon / "capture").mkdir(parents=True)
    archive = subprocess.check_output(["git", "archive", REF, *INPUTS], cwd=ROOT)
    clipframe.extract(archive, addon)
    copyfile(Path(__file__).with_suffix(".lua"), addon / "capture/archer-325.lua")
    path = addon / "scenarios/Crownstone_Pass.cfg"
    scenario = path.read_text().replace("    theme=CP_Equipment\n", "    turn_at=2\n    suppress_end_turn_confirmation=yes\n")
    scenario = scenario.replace("    {DEFAULT_SCHEDULE}", "    {DUSK}").replace("    {CP_BANK_LIGHTING}\n", "")
    if case != "woodcraft":
        scenario = scenario.replace("fog=yes", "fog=no")
    scenario, count = re.subn(r"(?ms)^        \[objectives\].*?^        \[/objectives\]\n", "", scenario)
    assert count == 1
    scenario, count = re.subn(r"    \{CP_(?:PLAYER|ARMY) ([3-8]) (sw|ne) .*?\}\n",
                             r"    [side]\n        side=\1\n        team_name=\2\n"
                             r"        controller=null\n        no_leader=yes\n"
                             r"        defeat_condition=never\n    [/side]\n", scenario)
    assert count == 6
    events = """
    [event]
        name=prestart
        priority=-10
        [lua]
            code=<<
                wesnoth.dofile("~add-ons/wesnoth-crownstone/capture/archer-325.lua")
                for _, unit in ipairs(wesnoth.units.find_on_map {}) do unit:erase() end
            >>
        [/lua]
    [/event]
"""
    events += event("side 1 turn 2 refresh", "setup", f"            case={case}\n            rank={rank}")
    for name, action in (("side 2 turn 2 refresh", "refresh"), ("select", "select"), ("moveto", "move"),
                         ("attack end", "attack_end"), ("side turn end", "end_turn")):
        events += event(name, action)
    events += event("attacker hits", "strike", "            hit=yes")
    events += event("attacker misses", "strike", "            hit=no")
    assert scenario.count("[/multiplayer]") == 1
    path.write_text(scenario.replace("[/multiplayer]", events + "[/multiplayer]"))
    (out / "config").mkdir()
    (out / "config/preferences").write_text(
        "animate_map=yes\ngrid=yes\nturbo=no\nidle_anim=no\nfullscreen=no\n"
        "xresolution=1280\nyresolution=800\nmaximized=no\nconfirm_end_turn=no\nscroll_to_leader=no\n"
    )
    (out / "capture-inputs.txt").write_text(f"{REF}\n{case} R{rank}\nseed={seed}\n")
    if case == "steady_aim":
        # The stock deterministic mode uses the saved stream instead of drawing
        # a random multiplayer action seed. It still rolls every native strike.
        saves = out / "userdata/saves"
        saves.mkdir()
        (saves / "Archer-start").write_text(
            'version="1.18.8"\ncampaign_type="multiplayer"\nera_id="Crownstone_Pass_Era"\n'
            'random_mode="deterministic"\n[carryover_sides_start]\n'
            f'    next_scenario="Crownstone_Pass"\n    random_seed="{seed:08x}"\n'
            '    random_calls=0\n[/carryover_sides_start]\n'
        )


def capture(out, ffmpeg, case, rank, seed):
    log = out / "wesnoth.log"
    with ExitStack() as stack:
        xvfb = stack.enter_context(process(
            ["Xvfb", "-displayfd", "1", "-screen", "0", SIZE + "x24", "-nolisten", "tcp"],
            stdout=subprocess.PIPE, stderr=stack.enter_context((out / "xvfb.log").open("w")), text=True,
        ))
        if not select.select([xvfb.stdout], [], [], 5)[0] or not (number := xvfb.stdout.readline().strip()).isdigit():
            raise RuntimeError("Private Xvfb did not start")
        display = f":{number}"
        env = {**os.environ, "DISPLAY": display, "SDL_VIDEODRIVER": "x11", "LC_ALL": "C.UTF-8"}
        launch = (["--load", "Archer-start"] if case == "steady_aim" else
                  ["--multiplayer", "--scenario", "Crownstone_Pass", "--era", "Crownstone_Pass_Era",
                   *[arg for side in range(1, 9) for arg in ("--controller", f"{side}:{'human' if side <= 2 else 'null'}")]])
        engine = stack.enter_context(process(
            ["wesnoth", "--nocache", "--no-log-to-file", "--nosound", "--windowed", "--resolution", SIZE,
             "--userdata-dir", str(out / "userdata"), "--userconfig-dir", str(out / "config"),
             "--usercache-dir", str(out / "cache"), "--rng-seed", str(seed), *launch],
            env=env, stdout=stack.enter_context(log.open("w")), stderr=subprocess.STDOUT,
        ))

        def wait(message, timeout=8):
            wait_for("ARCHER " + message, engine, log, timeout)

        def click(point, pause=0.45):
            xdo("mousemove", *point, "click", 1)
            time.sleep(pause)

        def hover(point, pause=1.5):
            xdo("mousemove", *point)
            time.sleep(pause)

        def xdo(*args):
            subprocess.run(["xdotool", *map(str, args)], env=env, check=True)

        def end_turn(point):
            click(END, 0.9)
            click(PARK, 0.55)
            hover(point)

        def attack(origin, destination, confirm=False):
            click(origin)
            click(destination, 2.4)
            xdo("key", "Return" if confirm else "Escape")
            if not confirm:
                xdo("mousemove", *PARK)
            time.sleep(0.55)

        wait("READY", 60)
        xdo("search", "--sync", "--onlyvisible", "--name", "Battle for Wesnoth", "windowfocus")
        time.sleep(0.8)
        click(PARK)
        recorder = stack.enter_context(process(
            [ffmpeg, "-v", "error", "-f", "x11grab", "-framerate", "30", "-video_size", SIZE,
             "-i", display, "-an", "-c:v", "libx264", "-preset", "ultrafast", "-crf", "12",
             "-pix_fmt", "yuv420p", str(out / "capture.mp4")], stdin=subprocess.PIPE, text=True,
        ))
        if case == "steady_aim":
            hover(NORTH)
            attack(CENTER, NORTH, True)
            wait("PASS", 18)
            hover(NORTH, 2.1)
        elif case == "woodcraft":
            hover(CENTER)
            end_turn(CENTER)
            wait("OPPOSING VIEW")
            click(SCOUT)
            hover(NORTH, 1.7)
            if rank == 4:
                click(NORTH, 1.0)
                hover(CENTER, 2.0)
            wait("PASS")
        else:
            first = (CENTER, NORTH) if case == "aimed_shot" else (NORTH, CENTER)
            hover(first[0])
            attack(*first)
            end_turn(first[1])
            wait("OPPOSING VIEW")
            attack(*reversed(first))
            hover(first[1], 0.8)
        recorder.communicate("q\n", timeout=10)
        assert recorder.returncode == 0
        if case in ("aimed_shot", "quiet_draw"):
            end_turn(CENTER)
        wait("PASS")
    lines = log.read_text().splitlines()
    evidence = [line for line in lines if line.startswith("ARCHER ")]
    assert evidence.count("ARCHER PASS") == 1
    assert not any("error " in line.lower() for line in lines), log
    print("\n".join(evidence), flush=True)


def encode(out, ffmpeg, case, recordings):
    media = out / "media"
    media.mkdir(exist_ok=True)
    stem = media / ("archer-" + case.replace("_", "-") + "-rank-4")
    inputs = [arg for path in recordings for arg in ("-i", str(path))]
    filters = [f"[{i}:v]trim=start=0.25,setpts=PTS-STARTPTS[v{i}]" for i in range(len(recordings))]
    filters.append("".join(f"[v{i}]" for i in range(len(recordings)))
                   + f"concat=n={len(recordings)}:v=1:a=0,{clipframe.crop()},fps={clipframe.FPS}[v]")
    common = [ffmpeg, "-v", "error", "-nostdin", *inputs, "-filter_complex", ";".join(filters), "-map", "[v]", "-an"]
    subprocess.run([*common, "-c:v", "libx264", "-preset", "fast", "-crf", "21", "-pix_fmt", "yuv420p",
                    "-movflags", "+faststart", str(stem.with_suffix(".mp4"))], check=True)
    subprocess.run([*common, "-c:v", "libvpx-vp9", "-b:v", "0", "-crf", "27", "-row-mt", "1", "-cpu-used", "3",
                    str(stem.with_suffix(".webm"))], check=True)
    seek = ["-ss", "3.0"] if case in ("aimed_shot", "quiet_draw") else ["-sseof", "-1"]
    subprocess.run([ffmpeg, "-v", "error", "-nostdin", *seek, "-i", str(recordings[-1]),
                    "-vf", clipframe.crop(), "-frames:v", "1", "-c:v", "libwebp", "-quality", "84", str(stem.with_suffix(".webp"))], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    parser.add_argument("--case", choices=CASES)
    parser.add_argument("--seed", type=int, default=SEED)
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--no-encode", action="store_true", help="Keep raw takes only")
    args = parser.parse_args()
    assert "Battle for Wesnoth 1.18.8\n" in subprocess.check_output(["wesnoth", "--version"], text=True)
    for case, ranks in CASES.items():
        if args.case and args.case != case:
            continue
        recordings = []
        for rank in ranks:
            out = args.out.resolve() / f"{case}-r{rank}"
            stage(out, case, rank, args.seed)
            capture(out, args.ffmpeg, case, rank, args.seed)
            recordings.append(out / "capture.mp4")
        if not args.no_encode:
            encode(args.out, args.ffmpeg, case, recordings)


if __name__ == "__main__":
    main()
