"""Record and encode all five Sweeping Spear ranks with private profiles."""

import argparse
from pathlib import Path
from shutil import copyfile
import subprocess
import sys

sys.dont_write_bytecode = True
from record import EVENTS, FIXTURE, INPUTS, ROOT, capture
import clipframe

PINNED_REF = "6e2599e5e33c34eb782b2342726da71e361a2a19"
DEMO = "sweeping-spear"
CROP = clipframe.crop("448:624:328:32")


def stage(out, rank, archive):
    addon = out / "userdata/data/add-ons/wesnoth-crownstone"
    addon.mkdir(parents=True)
    clipframe.extract(archive, addon)
    (addon / "capture").mkdir()
    copyfile(FIXTURE / f"{DEMO}.lua", addon / f"capture/{DEMO}.lua")
    scenario = addon / "scenarios/Crownstone_Pass.cfg"
    text = scenario.read_text(encoding="utf-8")
    assert text.count("[/multiplayer]") == 1
    events = EVENTS.format(fixture=DEMO, action="cp_capture_sweeping_spear", parameter=f"rank={rank}")
    scenario.write_text(text.replace("[/multiplayer]", events + "[/multiplayer]"), encoding="utf-8")
    (out / "capture-inputs.txt").write_text(f"{PINNED_REF}\n{DEMO} rank {rank}\n", encoding="utf-8")
    (out / "config").mkdir()
    (out / "config/preferences").write_text(
        "animate_map=yes\ngrid=yes\nturbo=no\nidle_anim=no\nshow_ai_moves=no\nfullscreen=no\n"
        "xresolution=1280\nyresolution=800\nmaximized=no\n", encoding="utf-8",
    )


def encode(ffmpeg, raw, stem):
    def ff(*args):
        subprocess.run([ffmpeg, "-nostdin", "-v", "error", *args], check=True)

    # Show the native 30 fps sequence at two-thirds speed, in the shared clip frame.
    source = ("-ss", "0.4", "-i", raw, "-vf", f"{CROP},setpts=1.5*PTS,fps={clipframe.FPS}", "-an")
    for extension, options in (
        ("mp4", ("-c:v", "libx264", "-crf", "21", "-pix_fmt", "yuv420p", "-movflags", "+faststart")),
        ("webm", ("-c:v", "libvpx-vp9", "-crf", "25", "-b:v", "0", "-row-mt", "1")),
    ):
        clip = stem.with_suffix(f".{extension}")
        ff(*source, *options, clip)
        ff("-xerror", "-i", clip, "-f", "null", "-")
    poster = stem.with_suffix(".webp")
    ff("-i", stem.with_suffix(".mp4"), "-frames:v", "1", "-c:v", "libwebp", "-quality", "85", poster)
    ff("-xerror", "-i", poster, "-f", "null", "-")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, help="empty directory for private profiles, logs, and media")
    parser.add_argument("--rank", type=int, choices=range(1, 6), help="record just one rank")
    parser.add_argument("--ffmpeg", default="ffmpeg", help="FFmpeg executable with x11grab and all three encoders")
    args = parser.parse_args()
    version = subprocess.check_output(["wesnoth", "--version"], text=True)
    if "Battle for Wesnoth 1.18.8\n" not in version:
        parser.error("The fixture targets Battle for Wesnoth 1.18.8")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("The output directory must be empty")
    archive = subprocess.check_output(["git", "archive", PINNED_REF, *INPUTS], cwd=ROOT)
    media = out / "media"
    media.mkdir()
    for rank in [args.rank] if args.rank else range(1, 6):
        run = out / f"rank-{rank}"
        stage(run, rank, archive)
        capture(run, args.ffmpeg, DEMO)
        encode(args.ffmpeg, run / "capture.mp4", media / f"{DEMO}-rank-{rank}")


if __name__ == "__main__":
    main()
