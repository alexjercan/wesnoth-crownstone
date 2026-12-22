"""Shared add-on staging and the fixed frame for published skill demo clips."""

from pathlib import Path
import subprocess

SCREEN_W, SCREEN_H = 1280, 800
# Every published demo clip is this crop of the 1280x800 capture, at 1:1 scale.
FRAME_W, FRAME_H = 1024, 640
FPS = 30
OLD_ADDON = "wesnoth_moba"
ADDON = "wesnoth-crownstone"


def extract(archive, addon):
    """Unpack a git archive of the add-on into addon.

    Revisions before 44f5e37 load their own files from the old add-on folder
    name. Point those paths at the staged folder.
    """
    subprocess.run(["tar", "-xf", "-", "-C", str(addon)], input=archive, check=True)
    for path in Path(addon).rglob("*"):
        if path.suffix not in (".cfg", ".lua") or not path.is_file():
            continue
        text = path.read_text(encoding="utf-8")
        if OLD_ADDON in text:
            path.write_text(text.replace(OLD_ADDON, ADDON), encoding="utf-8")


def crop(area=None, screen=(SCREEN_W, SCREEN_H)):
    """FFmpeg crop filter for the fixed frame.

    area is the old "w:h:x:y" crop. The frame centers on it and stays inside
    the screen. Without an area, the frame keeps the right edge of the window,
    so the whole unit sidebar shows, and centers vertically.
    """
    width, height = screen
    if area:
        w, h, x, y = (int(v) for v in area.split(":"))
        cx, cy = x + w // 2, y + h // 2
    else:
        cx, cy = width - FRAME_W // 2, height // 2
    left = min(max(cx - FRAME_W // 2, 0), width - FRAME_W)
    top = min(max(cy - FRAME_H // 2, 0), height - FRAME_H)
    return f"crop={FRAME_W}:{FRAME_H}:{left}:{top}"


def encode(ffmpeg, raws, stem, area=None, start=0.4, poster=0.5, slow=1.0):
    """Encode raw captures, cut together in order, into stem.mp4, .webm and .webp."""
    probe = subprocess.check_output(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
                                     "stream=width,height", "-of", "csv=p=0", str(raws[0])], text=True)
    screen = tuple(int(v) for v in probe.strip().split(","))
    frame = crop(area, screen)
    speed = f",setpts={slow}*PTS" if slow != 1.0 else ""
    inputs = [arg for raw in raws for arg in ("-ss", str(start), "-i", str(raw))]
    parts = [f"[{i}:v]{frame},setpts=PTS-STARTPTS[p{i}]" for i in range(len(raws))]
    graph = ";".join(parts) + ";" + "".join(f"[p{i}]" for i in range(len(raws)))
    graph += f"concat=n={len(raws)}:v=1:a=0{speed},fps={FPS}[v]"
    common = [ffmpeg, "-v", "error", "-nostdin", *inputs, "-filter_complex", graph, "-map", "[v]", "-an"]
    stem = Path(stem)
    mp4, webm, webp = (str(stem.with_suffix(ext)) for ext in (".mp4", ".webm", ".webp"))
    subprocess.run([*common, "-c:v", "libx264", "-crf", "21", "-pix_fmt", "yuv420p", "-movflags", "+faststart", mp4],
                   check=True)
    subprocess.run([*common, "-c:v", "libvpx-vp9", "-b:v", "0", "-crf", "27", "-row-mt", "1", webm], check=True)
    subprocess.run([ffmpeg, "-v", "error", "-nostdin", "-ss", str(poster), "-i", mp4, "-frames:v", "1",
                    "-c:v", "libwebp", "-quality", "84", webp], check=True)
    for path in (mp4, webm, webp):
        subprocess.run([ffmpeg, "-v", "error", "-xerror", "-i", path, "-f", "null", "-"], check=True)


def main():
    import argparse
    parser = argparse.ArgumentParser(description="Encode raw captures into one demo clip in the shared frame.")
    parser.add_argument("stem", help="output path without extension")
    parser.add_argument("raws", nargs="+", help="raw capture.mp4 files, cut together in order")
    parser.add_argument("--area", help='old crop "w:h:x:y" to center the frame on')
    parser.add_argument("--start", type=float, default=0.4, help="seconds to trim from each raw capture")
    parser.add_argument("--poster", type=float, default=0.5, help="poster time in the finished clip")
    parser.add_argument("--slow", type=float, default=1.0, help="playback slow-down factor")
    parser.add_argument("--ffmpeg", default="ffmpeg")
    args = parser.parse_args()
    encode(args.ffmpeg, args.raws, args.stem, args.area, args.start, args.poster, args.slow)


if __name__ == "__main__":
    main()
