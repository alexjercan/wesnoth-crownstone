#!/usr/bin/env python3
"""Render the Crownstone Pass terrain for the website map views.

Wesnoth draws maps/Crownstone_Pass.map with --screenshot in a private Xvfb
display. The window must be the size of the map, so the script writes a
temporary preferences file with that resolution. ImageMagick then writes:

- battlefield.webp: the full map, scaled down.
- jungle.webp: the forest between the lanes, around all neutral camps.
- southwest.webp and northeast.webp: each raised court.

The crops come from the map markers. views.json records each crop box and a
hash of the terrain, so the website build fails when the map terrain changes
and the images are stale. Markers do not change the terrain hash.

Needs Xvfb and ImageMagick on PATH. Run inside nix develop after terrain changes:
    python3 scripts/render_pass_map.py
"""

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MAP = ROOT / "maps/Crownstone_Pass.map"
OUT = ROOT / "web/src/site/content/pass-map"
# Pixel geometry of a --screenshot render at zoom 1. The render shows half of
# the border hexes, so hex (x, y) has its center at these pixels.
HEX_STEP_X = 54
HEX_HEIGHT = 72
ORIGIN_X = 9
BATTLEFIELD_WIDTH = 1100
CROP_WIDTH = 900
PAD = 150
SITES = ("gate", "barracks", "base_tower", "crownstone", "fountain", "fountain_spire_a", "fountain_spire_b")


def load_map():
    """Return the terrain rows and the markers: name -> (x, y)."""
    rows, markers = [], {}
    for y, line in enumerate(MAP.read_text(encoding="utf-8").splitlines()):
        row = []
        for x, cell in enumerate(line.split(",")):
            parts = cell.split()
            row.append(parts[-1])
            if len(parts) == 2:
                markers[parts[0]] = (x, y)
        rows.append(row)
    return rows, markers


def terrain_hash(rows):
    text = "\n".join(",".join(row) for row in rows) + "\n"
    return hashlib.sha256(text.encode()).hexdigest()


def center(x, y):
    return x * HEX_STEP_X + ORIGIN_X, y * HEX_HEIGHT + (HEX_HEIGHT // 2 if x % 2 == 0 else 0)


def crop(points, size):
    """A box around the hex centers, PAD pixels wide on each side, inside the image."""
    xs = [center(*p)[0] for p in points]
    ys = [center(*p)[1] for p in points]
    left, top = max(0, min(xs) - PAD), max(0, min(ys) - PAD)
    right, bottom = min(size[0], max(xs) + PAD), min(size[1], max(ys) + PAD)
    return [left, top, right - left, bottom - top]


def free_display():
    for number in range(90, 140):
        if not Path(f"/tmp/.X{number}-lock").exists() and not Path(f"/tmp/.X11-unix/X{number}").exists():
            return f":{number}"
    raise SystemExit("No free X display number")


def screenshot(size, target):
    with tempfile.TemporaryDirectory(prefix="crownstone-pass-render-") as temp:
        temp = Path(temp)
        (temp / "config").mkdir()
        (temp / "config/preferences").write_text(
            f"fullscreen=no\nmaximized=no\nxresolution={size[0]}\nyresolution={size[1]}\n"
            "sound=no\nmusic=no\nUI_sound=no\n")
        display = free_display()
        xvfb = subprocess.Popen(["Xvfb", display, "-screen", "0", f"{size[0]}x{size[1]}x24", "-nolisten", "tcp"],
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            time.sleep(1)
            env = dict(os.environ, DISPLAY=display, SDL_AUDIODRIVER="dummy", SDL_VIDEODRIVER="x11")
            env.pop("WAYLAND_DISPLAY", None)
            subprocess.run(
                ["wesnoth", "--userdata-dir", str(temp / "userdata"), "--userconfig-dir", str(temp / "config"),
                 "--usercache-dir", str(temp / "cache"), "--no-log-to-file", "--screenshot", str(MAP), str(target)],
                env=env, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=300)
        finally:
            xvfb.terminate()
            xvfb.wait()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if views.json does not match the map terrain")
    args = parser.parse_args()
    rows, markers = load_map()
    digest = terrain_hash(rows)
    if args.check:
        current = json.loads((OUT / "views.json").read_text(encoding="utf-8"))
        if current.get("terrain") != digest:
            print("The Pass map images are stale. Run scripts/render_pass_map.py.", file=sys.stderr)
            return 1
        print("Pass map images match the map terrain.")
        return 0
    for tool in ("Xvfb", "wesnoth", "magick"):
        if shutil.which(tool) is None:
            raise SystemExit(f"Missing {tool}. The script needs Xvfb and ImageMagick on PATH, and Wesnoth from nix develop.")
    # The render trims half a hex from the outer border on each axis.
    size = (len(rows[0]) * HEX_STEP_X - HEX_HEIGHT // 2, len(rows) * HEX_HEIGHT - HEX_HEIGHT // 2)
    camps = [p for name, p in markers.items() if name.startswith("camp_")]
    boxes = {
        "battlefield": [0, 0, *size],
        "jungle": crop(camps, size),
        "southwest": crop([markers[name] for name in markers if name.startswith("sw_") and name.endswith(SITES)], size),
        "northeast": crop([markers[name] for name in markers if name.startswith("ne_") and name.endswith(SITES)], size),
    }
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="crownstone-pass-image-") as temp:
        raw = Path(temp) / "map.png"
        screenshot(size, raw)
        actual = tuple(int(n) for n in subprocess.run(["magick", "identify", "-format", "%w %h", str(raw)],
                                                      capture_output=True, text=True, check=True).stdout.split())
        if actual != size:
            raise SystemExit(f"Expected a {size[0]}x{size[1]} render, got {actual[0]}x{actual[1]}")
        views = {}
        for name, (left, top, w, h) in boxes.items():
            target = OUT / f"{name}.webp"
            scale = (BATTLEFIELD_WIDTH if name == "battlefield" else CROP_WIDTH) / w
            out_w, out_h = (round(w * scale), round(h * scale)) if scale < 1 else (w, h)
            subprocess.run(["magick", str(raw), "-crop", f"{w}x{h}+{left}+{top}", "+repage",
                            "-resize", f"{out_w}x{out_h}!", "-strip", "-quality", "86", str(target)], check=True)
            views[name] = {"file": target.name, "box": [left, top, w, h], "width": out_w, "height": out_h}
    data = {
        "about": "Written by scripts/render_pass_map.py. Boxes are in render pixels of the full map.",
        "terrain": digest,
        "render": list(size),
        "hex": {"stepX": HEX_STEP_X, "height": HEX_HEIGHT, "originX": ORIGIN_X},
        "views": views,
    }
    (OUT / "views.json").write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    for name, view in views.items():
        print(f"wrote {view['file']}: {view['width']}x{view['height']} from {view['box']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
