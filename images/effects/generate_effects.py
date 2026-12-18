"""Write the original combat effect frames beside this script.

Run with Python 3: python3 images/effects/generate_effects.py

The script uses only the standard library. It writes:
- cleave-arc-DIR-[1~5].png: 144 x 144 halo frames for Sweeping Spear, one set
  for each facing. Frames 1-3 sweep clockwise, frames 4-5 fade.
- burn-flame-[1~3].png: 72 x 72 low flames for the Burning unit halo.

The colors and the 8 x 8 flame come from clanker/art-proposals.html.
"""

import math
from pathlib import Path
import struct
import zlib

HERE = Path(__file__).resolve().parent

# Pixel-space angle of each facing, clockwise from north. The hex grid is
# 72 px high and 54 px wide between centers, so the diagonals are not 60 deg.
DIAGONAL = math.degrees(math.atan2(54, 36))
FACINGS = {
    "n": 0.0,
    "ne": DIAGONAL,
    "se": 180.0 - DIAGONAL,
    "s": 180.0,
    "sw": 180.0 + DIAGONAL,
    "nw": 360.0 - DIAGONAL,
}

ARC_EDGE = (0x96, 0x62, 0x3E)
ARC_BODY = (0xF4, 0xC7, 0x78)
ARC_LIGHT = (0xFF, 0xF0, 0xC0)

# The flame symbol, as (color, path) layers drawn in order.
FLAME = (
    ((0x54, 0x2D, 0x28), "M4 0h1v1h1v3h1v1h1v2H7v1H1V7H0V4h1V3h1v1h1V2h1z"),
    ((0xCE, 0x54, 0x2B), "M4 2h1v3h1V4h1v3H6v1H2V7H1V5h1v1h1V4h1z"),
    ((0xFF, 0xA5, 0x44), "M4 4h1v2h1v1H2V6h1V5h1z"),
    ((0xFF, 0xDF, 0xA0), "M4 6h1v1H4z"),
)


def write_png(path, width, height, pixels):
    """Write RGBA rows. pixels[y][x] is an (r, g, b, a) tuple."""
    raw = bytearray()
    for row in pixels:
        raw.append(0)
        for r, g, b, a in row:
            raw += bytes((r, g, b, a))

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    path.write_bytes(data)


def blank(size):
    return [[(0, 0, 0, 0)] * size for _ in range(size)]


def upscale(pixels, factor):
    result = []
    for row in pixels:
        wide = [p for p in row for _ in range(factor)]
        result.extend(list(wide) for _ in range(factor))
    return result


def path_polygons(path):
    """Parse an SVG path with M, H, V, h, v and z commands."""
    polygons, points = [], []
    x = y = 0
    tokens = []
    number = ""
    for char in path:
        if char.isalpha():
            if number:
                tokens.append(float(number))
                number = ""
            tokens.append(char)
        elif char in " ,":
            if number:
                tokens.append(float(number))
                number = ""
        else:
            number += char
    if number:
        tokens.append(float(number))
    i = 0
    while i < len(tokens):
        command = tokens[i]
        i += 1
        if command == "M":
            if points:
                polygons.append(points)
            x, y = tokens[i], tokens[i + 1]
            i += 2
            points = [(x, y)]
        elif command in "HhVv":
            value = tokens[i]
            i += 1
            if command == "H":
                x = value
            elif command == "h":
                x += value
            elif command == "V":
                y = value
            else:
                y += value
            points.append((x, y))
        elif command == "z":
            polygons.append(points)
            points = []
    if points:
        polygons.append(points)
    return polygons


def inside(polygons, px, py):
    """Even-odd test, which matches the symbol's fill-rule for these shapes."""
    hit = False
    for points in polygons:
        for (x1, y1), (x2, y2) in zip(points, points[1:] + points[:1]):
            if (y1 > py) != (y2 > py) and px < x1 + (py - y1) * (x2 - x1) / (y2 - y1):
                hit = not hit
    return hit


def flame_grid():
    grid = [[None] * 8 for _ in range(8)]
    for color, path in FLAME:
        polygons = path_polygons(path)
        for y in range(8):
            for x in range(8):
                if inside(polygons, x + 0.5, y + 0.5):
                    grid[y][x] = color
    return grid


def flame_variants():
    """Return three flicker shapes: the symbol, its mirror and a lower copy."""
    base = flame_grid()
    mirror = [list(reversed(row)) for row in base]
    lower = [[None] * 8] + [list(row) for row in base[:7]]
    # Keep the base row so the shorter flame still sits on the ground.
    lower[7] = list(base[7])
    return base, mirror, lower


def burn_frames():
    shapes = flame_variants()
    frames = []
    for phase in range(3):
        canvas = blank(72)
        # A larger flame at the right foot and a smaller one at the left.
        for shape, left, top, scale in (
            (shapes[phase], 38, 48, 2),
            (shapes[(phase + 1) % 3], 22, 55, 1),
        ):
            for y, row in enumerate(shape):
                for x, color in enumerate(row):
                    if color is None:
                        continue
                    for dy in range(scale):
                        for dx in range(scale):
                            canvas[top + y * scale + dy][left + x * scale + dx] = color + (255,)
        frames.append(canvas)
    return frames


def arc_frame(center, reveal, alpha):
    """Draw at half size, then double each pixel for the pixel-art look.

    reveal is the drawn fraction of the arc. The arc spans 150 degrees around
    the facing and sweeps clockwise.
    """
    size, mid = 72, 36.0
    start, span = center - 75.0, 150.0
    head = start + span * reveal
    canvas = blank(size)
    for y in range(size):
        for x in range(size):
            dx, dy = x + 0.5 - mid, y + 0.5 - mid
            radius = math.hypot(dx, dy)
            if not 18.0 <= radius < 28.0:
                continue
            angle = math.degrees(math.atan2(dx, -dy))
            offset = (angle - start) % 360.0
            if offset > span * reveal:
                continue
            along = offset / span
            # The tail is thin and the leading edge is thick.
            half = 1.5 + 2.5 * min(1.0, along / max(reveal, 0.01))
            depth = radius - 23.0
            if abs(depth) > half:
                continue
            if abs(depth) > half - 1.0:
                color = ARC_EDGE
            elif depth < -0.2 and head - (start + offset) < 30.0:
                color = ARC_LIGHT
            else:
                color = ARC_BODY
            canvas[y][x] = color + (alpha,)
    return upscale(canvas, 2)


def main():
    stages = ((0.34, 255), (0.67, 255), (1.0, 255), (1.0, 150), (1.0, 70))
    for name, angle in FACINGS.items():
        for index, (reveal, alpha) in enumerate(stages, 1):
            write_png(HERE / f"cleave-arc-{name}-{index}.png", 144, 144, arc_frame(angle, reveal, alpha))
    for index, frame in enumerate(burn_frames(), 1):
        write_png(HERE / f"burn-flame-{index}.png", 72, 72, frame)


if __name__ == "__main__":
    main()
