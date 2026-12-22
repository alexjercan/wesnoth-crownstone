"""Capture and encode one Aftershock rank on the pinned fixed-art gameplay."""

import argparse
from pathlib import Path
import subprocess

from record import FIXTURE, PINNED_REF, capture, stage
import clipframe

CROP = clipframe.crop("598:606:352:42")


def encode(ffmpeg, out, stem):
    def run(*args):
        subprocess.run([ffmpeg, "-nostdin", "-loglevel", "error", *args], check=True)

    # 80% playback speed, in the shared clip frame.
    video_filter = f"{CROP},setpts=1.25*PTS,fps={clipframe.FPS}"
    source = ("-ss", "0.4", "-i", str(out / "capture.mp4"), "-vf", video_filter, "-an")
    mp4, webm, poster = (str(out / f"{stem}.{ext}") for ext in ("mp4", "webm", "webp"))
    run(*source, "-c:v", "libx264", "-threads", "2", "-crf", "24", "-pix_fmt", "yuv420p",
        "-movflags", "+faststart", mp4)
    run(*source, "-c:v", "libvpx-vp9", "-threads", "2", "-b:v", "0", "-crf", "28", "-row-mt", "1", webm)
    run("-i", mp4, "-frames:v", "1", "-c:v", "libwebp", "-quality", "76", poster)
    for path in (mp4, webm, poster):
        run("-xerror", "-i", path, "-f", "null", "-")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rank", required=True, type=int, choices=range(1, 6))
    parser.add_argument("--ffmpeg", default="ffmpeg", help="FFmpeg executable with x11grab and video encoders")
    parser.add_argument("out", type=Path, help="empty output directory for logs, profile, and media")
    args = parser.parse_args()
    version = subprocess.run(["wesnoth", "--version"], capture_output=True, text=True, check=True)
    if "Battle for Wesnoth 1.18.8\n" not in version.stdout:
        parser.error("The fixture targets Battle for Wesnoth 1.18.8")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("The output directory must be empty")

    # Reuse the shared recorder and profile layout. Substitute only the private fixture.
    stage(out, "shieldbearer", None)
    fixture = out / "userdata/data/add-ons/wesnoth-crownstone/capture/hero-demos.lua"
    code = (FIXTURE / "aftershock.lua").read_text(encoding="utf-8")
    fixture.write_text(f"local rank = {args.rank}\n{code}", encoding="utf-8")
    stem = f"aftershock-rank-{args.rank}"
    (out / "capture-inputs.txt").write_text(f"{PINNED_REF}\n{stem}\n", encoding="utf-8")
    capture(out, args.ffmpeg, "shieldbearer")
    encode(args.ffmpeg, out, stem)


if __name__ == "__main__":
    main()
