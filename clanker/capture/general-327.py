"""Capture General and Guard Aura in the stock Wesnoth 1.18.8 GUI."""

import argparse
from contextlib import contextmanager, ExitStack
import os
from pathlib import Path
import select
from shutil import copyfile
import subprocess as sp
import time

import record
import clipframe

CASES = {
    "grand-rally-rank-4": ("grand-rally", 4),
    "grand-rally-rank-5": ("grand-rally", 5),
    "reserve-orders-rank-4": ("reserve-orders", 4),
    "good-fortune-rank-4": ("good-fortune", 4),
    "formation-rank-4": ("formation", 4),
    "leadership": ("leadership", 4),
    "shieldbearer-guard-aura-rank-4": ("guard-aura", 4),
}
MARKER = "GENERAL #327 "
EVENTS = """
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/capture/general-327.lua")>>
    [/lua]
    [event]
        name=start
        [cp_capture_general_clear]
        [/cp_capture_general_clear]
    [/event]
    [event]
        name=turn refresh
        priority=-100
        first_time_only=no
        [cp_capture_general_refresh]
            case={case}
            rank={rank}
        [/cp_capture_general_refresh]
    [/event]
    [event]
        name=moveto
        [filter]
            id=aura_source
        [/filter]
        [cp_capture_general_move]
        [/cp_capture_general_move]
    [/event]
"""


def stage(out, stem, revision):
    case, rank = CASES[stem]
    addon = out / "userdata/data/add-ons/wesnoth-crownstone"
    addon.mkdir(parents=True)
    archive = sp.check_output(["git", "archive", revision, *record.INPUTS], cwd=record.ROOT)
    clipframe.extract(archive, addon)
    (addon / "capture").mkdir()
    copyfile(record.FIXTURE / "general-327.lua", addon / "capture/general-327.lua")
    scenario = addon / "scenarios/Crownstone_Pass.cfg"
    text = scenario.read_text(encoding="utf-8")
    assert text.count("[/multiplayer]") == 1
    assert text.count("theme=CP_Equipment") == 1
    scenario.write_text(text.replace("[/multiplayer]", EVENTS.format(case=case, rank=rank)
                                     + "[/multiplayer]"), encoding="utf-8")
    (out / "config").mkdir()
    (out / "config/preferences").write_text(
        'animate_map=yes\ngrid=yes\nturbo=no\nidle_anim=no\nshow_ai_moves=no\nfullscreen=no\n'
        'xresolution=1280\nyresolution=800\nmaximized=no\nshow_tips=no\n'
        'scroll_to_leader=no\nturn_bell=no\nconfirm_end_turn=no\nconfirm_no_moves=no\n', encoding="utf-8",
    )
    (out / "capture-inputs.txt").write_text(f"{revision}\n{stem}\n", encoding="utf-8")


class UI:
    def __init__(self, out, env):
        self.out, self.env = out, env

    def xd(self, *args):
        sp.run(["xdotool", *map(str, args)], check=True, env=self.env)

    def hover(self, x, y):
        self.xd("mousemove", x, y)

    def click(self, x, y):
        self.hover(x, y)
        time.sleep(0.18)
        self.xd("click", 1)

    def show(self, name, hold):
        time.sleep(0.25)
        sp.run(["import", "-window", "root", "-quality", "92", str(self.out / f"{name}.jpg")],
               check=True, env=self.env)
        time.sleep(hold)


@contextmanager
def game(out):
    log = out / "wesnoth.log"
    with ExitStack() as stack:
        xlog = stack.enter_context((out / "xvfb.log").open("w"))
        xvfb = stack.enter_context(record.process(
            ["Xvfb", "-displayfd", "1", "-screen", "0", record.SIZE + "x24", "-nolisten", "tcp"],
            stdout=sp.PIPE, stderr=xlog, text=True,
        ))
        if not select.select([xvfb.stdout], [], [], 5)[0] or not (number := xvfb.stdout.readline().strip()).isdigit():
            raise SystemExit(f"Xvfb did not start. See {out / 'xvfb.log'}")
        env = {**os.environ, "DISPLAY": f":{number}", "SDL_VIDEODRIVER": "x11", "LC_ALL": "C.UTF-8"}
        engine_log = stack.enter_context(log.open("w"))
        engine = stack.enter_context(record.process(
            ["stdbuf", "-oL", "wesnoth", "--nocache", "--no-log-to-file", "--nosound", "--windowed",
             "--resolution", record.SIZE, "--userdata-dir", str(out / "userdata"), "--userconfig-dir",
             str(out / "config"), "--usercache-dir", str(out / "cache"), "--multiplayer", "--scenario",
             "Crownstone_Pass", "--era", "Crownstone_Pass_Era", "--turns", "6", "--rng-seed", "10",
             "--controller", "1:human", "--controller", "2:human", "--controller", "3:null", "--controller", "4:null",
             "--controller", "5:null", "--controller", "6:null", "--controller", "7:null", "--controller", "8:null"],
            env=env, stdout=engine_log, stderr=sp.STDOUT,
        ))
        yield UI(out, env), engine, log


def hex_point(x, y):
    # The fixture centers (16,24) at its fixed zoom on the 1280x800 equipment theme.
    return 549 + 75 * (x - 16), 413 + 100 * (y - 24) - (50 if x % 2 else 0)


def show_forecast(ui, attacker, defender, name):
    ui.click(*hex_point(*attacker))
    ui.hover(*hex_point(*defender))
    time.sleep(0.35)  # Keep the stock attack-from preview in the recording.
    ui.click(*hex_point(*defender))
    ui.show(name, 2.3)
    ui.xd("key", "Escape")  # Close the stock Attack Enemy dialog without attacking.
    time.sleep(0.25)


def hover_hp(ui, xy, name, hold=1.6):
    ui.hover(*hex_point(*xy))
    ui.show(name, hold)


def end_turn(ui, engine, log, side, turn):
    ui.click(1190, 772)
    record.wait_for(f"{MARKER}refresh side={side} turn={turn}", engine, log, 12)
    time.sleep(0.6)
    if side == 2 and turn == 1:
        ui.click(640, 400)  # Dismiss the first-turn scenario objectives for side 2.
        time.sleep(0.35)


def demonstrate(ui, engine, log, case):
    if case == "grand-rally":
        five, six = (16, 23), (17, 26)
        hover_hp(ui, five, "01-five-before")
        hover_hp(ui, six, "01-six-before", 1.0)
        show_forecast(ui, five, (17, 23), "02-five-forecast")
        show_forecast(ui, six, (18, 26), "03-six-forecast")
        end_turn(ui, engine, log, 2, 1)
        end_turn(ui, engine, log, 1, 2)
        hover_hp(ui, six, "04-six-after")
        hover_hp(ui, five, "05-five-after", 2.5)
    elif case == "reserve-orders":
        shield, archer = (15, 24), (17, 24)
        hover_hp(ui, shield, "01-shield-before")
        hover_hp(ui, archer, "02-archer-before")
        end_turn(ui, engine, log, 2, 1)
        end_turn(ui, engine, log, 1, 2)
        hover_hp(ui, archer, "03-archer-after")
        hover_hp(ui, shield, "04-shield-after", 2.5)
    else:
        ally, enemy = (16, 24), (17, 24)
        defensive = case in ("formation", "guard-aura")
        source, target = (enemy, ally) if defensive else (ally, enemy)
        show_forecast(ui, source, target, "01-outside")
        if defensive:
            end_turn(ui, engine, log, 1, 2)
        ui.click(*hex_point(14, 24))
        ui.hover(*hex_point(15, 24))
        time.sleep(0.5)
        ui.click(*hex_point(15, 24))
        record.wait_for(f"{MARKER}MOVED aura source", engine, log, 10)
        ui.click(*hex_point(15, 24))
        hover_hp(ui, ally, "02-aura-recipient", 1.15)
        ui.hover(1114, 550)  # Selected-source legend.
        time.sleep(0.85)
        ui.show("02-coverage-tooltip", 1.0)
        ui.click(*hex_point(*ally))
        ui.hover(1114, 550)  # The laurel is first when no coverage is selected.
        time.sleep(0.85)
        ui.show("02-aura-tooltip", 1.25)
        if defensive:
            end_turn(ui, engine, log, 2, 2)
        # Leave the result dialog open through the last frame for the poster.
        ui.click(*hex_point(*source))
        ui.hover(*hex_point(*target))
        time.sleep(0.35)
        ui.click(*hex_point(*target))
        ui.show("03-inside", 2.5)


def capture(out, ffmpeg, stem):
    case, rank = CASES[stem]
    with game(out) as (ui, engine, log):
        record.wait_for(f"{MARKER}READY {case} R{rank}", engine, log, 60)
        time.sleep(1)
        ui.click(640, 400)  # Dismiss the first-turn scenario objectives for side 1.
        time.sleep(0.35)
        defensive = case in ("formation", "guard-aura")
        if defensive:
            end_turn(ui, engine, log, 2, 1)
        general = {"grand-rally": (11, 24), "reserve-orders": (16, 24)}.get(case, (14, 24))
        ui.hover(*hex_point(*general))
        with record.process(
            [ffmpeg, "-v", "error", "-f", "x11grab", "-draw_mouse", "1", "-framerate", "30",
             "-video_size", record.SIZE, "-i", ui.env["DISPLAY"], "-an", "-c:v", "libx264",
             "-threads", "2", "-preset", "ultrafast", "-crf", "12", "-pix_fmt", "yuv420p",
             str(out / "capture.mp4")], stdin=sp.PIPE, text=True,
        ) as recorder:
            if not defensive:
                ui.click(*hex_point(*general))
            ui.show("00-general-ranks", 1.65)
            demonstrate(ui, engine, log, case)
            record.wait_for(f"{MARKER}PASS {case} R{rank}", engine, log, 5)
            recorder.communicate("q\n", timeout=10)
            assert recorder.returncode == 0, "Recorder failed"
    lines = [line for line in log.read_text(encoding="utf-8").splitlines() if line.startswith(MARKER)]
    assert sum(line.startswith(MARKER + "PASS ") for line in lines) == 1
    print("\n".join(lines))


def encode(out, ffmpeg, stem):
    mp4, webm, webp = [str(out / f"{stem}.{ext}") for ext in ("mp4", "webm", "webp")]
    common = [ffmpeg, "-v", "error", "-i", str(out / "capture.mp4"), "-vf", f"{clipframe.crop()},fps={clipframe.FPS}",
              "-an", "-pix_fmt", "yuv420p"]
    sp.run(common + ["-c:v", "libx264", "-threads", "2", "-crf", "20", "-movflags", "+faststart", mp4],
           check=True)
    sp.run(common + ["-c:v", "libvpx-vp9", "-threads", "2", "-crf", "24", "-b:v", "0", "-row-mt", "1",
                     "-cpu-used", "4", webm], check=True)
    case, _ = CASES[stem]
    poster = "01-five-before" if case == "grand-rally" else (
        "04-shield-after" if case == "reserve-orders" else "02-aura-recipient")
    sp.run([ffmpeg, "-v", "error", "-i", str(out / f"{poster}.jpg"), "-vf", clipframe.crop(), "-frames:v", "1", "-c:v", "libwebp",
            "-quality", "86", webp], check=True)
    for media in (mp4, webm, webp):
        sp.run([ffmpeg, "-v", "error", "-xerror", "-i", media, "-f", "null", "-"], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, help="empty directory for a fresh profile, take and logs")
    parser.add_argument("--case", choices=CASES, required=True)
    parser.add_argument("--revision", default="HEAD", help="Git revision for game inputs")
    parser.add_argument("--ffmpeg", default="ffmpeg", help="FFmpeg with x11grab, libx264, libvpx-vp9 and libwebp")
    args = parser.parse_args()
    version = sp.check_output(["wesnoth", "--version"], text=True)
    if "Battle for Wesnoth 1.18.8\n" not in version:
        parser.error("The fixture targets Battle for Wesnoth 1.18.8")
    if "x11grab" not in sp.check_output([args.ffmpeg, "-hide_banner", "-devices"], text=True):
        parser.error("Select an FFmpeg build with x11grab using --ffmpeg")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("The output directory must be empty")
    revision = sp.check_output(["git", "rev-parse", args.revision], cwd=record.ROOT, text=True).strip()
    stage(out, args.case, revision)
    capture(out, args.ffmpeg, args.case)
    encode(out, args.ffmpeg, args.case)


if __name__ == "__main__":
    main()
