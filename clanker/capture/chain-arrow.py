"""Capture one real Wesnoth Chain Arrow rank from the fixed-art revision."""

import argparse
from pathlib import Path
from shutil import copyfile
import subprocess

import record

PINNED_REF = "6e2599e5e33c34eb782b2342726da71e361a2a19"


def stage(out, rank):
    addon = out / "userdata/data/add-ons/wesnoth-crownstone"
    addon.mkdir(parents=True)
    archive = subprocess.check_output(
        ["git", "archive", PINNED_REF, *record.INPUTS], cwd=record.ROOT,
    )
    subprocess.run(["tar", "-xf", "-", "-C", str(addon)], input=archive, check=True)
    (addon / "capture").mkdir()
    copyfile(record.FIXTURE / "chain-arrow.lua", addon / "capture/chain-arrow.lua")
    scenario = addon / "scenarios/Crownstone_Pass.cfg"
    text = scenario.read_text(encoding="utf-8")
    assert text.count("[/multiplayer]") == 1
    events = record.EVENTS.format(fixture="chain-arrow", action="cp_capture_chain_arrow", parameter=f"rank={rank}")
    scenario.write_text(text.replace("[/multiplayer]", events + "[/multiplayer]"), encoding="utf-8")
    (out / "config").mkdir()
    (out / "config/preferences").write_text(
        "animate_map=yes\ngrid=yes\nturbo=no\nidle_anim=no\nshow_ai_moves=no\nfullscreen=no\n"
        "xresolution=1280\nyresolution=800\nmaximized=no\n",
        encoding="utf-8",
    )
    (out / "capture-inputs.txt").write_text(f"{PINNED_REF}\nchain-arrow rank {rank}\n", encoding="utf-8")


def encode(out, ffmpeg, rank):
    if rank == 5:
        title = "Tenfold Volley  |  Rank 5  |  10 bounces"
    else:
        count = "1 bounce" if rank == 1 else f"{rank} bounces"
        title = f"Chain Arrow Rank {rank}  |  {count}"
    filters = (
        "crop=502:462:245:28,pad=502:510:0:48:0x171b19,"
        f"drawtext=font=DejaVu Sans:text='{title}':fontsize=21:fontcolor=0xf4ebcf:x=(w-tw)/2:y=13,"
        "setpts=1.25*PTS,fps=24"
    )
    common = [ffmpeg, "-v", "error", "-ss", "0.6", "-i", str(out / "capture.mp4"), "-vf", filters, "-an"]
    stem = out / f"chain-arrow-rank-{rank}"
    mp4 = str(stem.with_suffix(".mp4"))
    subprocess.run(common + ["-c:v", "libx264", "-crf", "20", "-pix_fmt", "yuv420p",
                             "-movflags", "+faststart", mp4], check=True)
    subprocess.run(common + ["-c:v", "libvpx-vp9", "-b:v", "0", "-crf", "24", "-row-mt", "1",
                             str(stem.with_suffix(".webm"))], check=True)
    subprocess.run([ffmpeg, "-v", "error", "-i", mp4, "-frames:v", "1", "-c:v", "libwebp",
                    "-quality", "83", str(stem.with_suffix(".webp"))], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, help="empty directory for a private profile, logs and recording")
    parser.add_argument("--rank", required=True, type=int, choices=range(1, 6))
    parser.add_argument("--ffmpeg", default="ffmpeg", help="FFmpeg with x11grab, drawtext, libx264, libvpx and libwebp")
    args = parser.parse_args()
    version = subprocess.check_output(["wesnoth", "--version"], text=True)
    if "Battle for Wesnoth 1.18.8\n" not in version:
        parser.error("The fixture targets Battle for Wesnoth 1.18.8")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("The output directory must be empty")
    stage(out, args.rank)
    record.capture(out, args.ffmpeg, "chain-arrow")
    encode(out, args.ffmpeg, args.rank)


if __name__ == "__main__":
    main()
