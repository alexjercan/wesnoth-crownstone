"""Run with Python 3 and ImageMagick 7: python3 images/units/zombie-archer.py CORE_IMAGES

CORE_IMAGES is the Wesnoth 1.18.8 data/core/images directory.
"""

import argparse
from pathlib import Path
import subprocess

SIZE = 72
ZOMBIE = "units/undead/zombie.png"
ARCHER = "units/undead-skeletal/archer/archer-bow.png"

# Inclusive x spans in the stock bow frame, from row 34 through row 42.
# Omit the skeleton's fingers, which interrupt the bow at the grip.
BOW_SPANS = (
    ((30, 32),),
    ((30, 36),),
    ((31, 35), (37, 41)),
    ((31, 35), (42, 43), (46, 48)),
    ((30, 41), (49, 54)),
    ((35, 43), (47, 47), (53, 54)),
    ((48, 53),),
    ((47, 52),),
    ((49, 51),),
)


def load_rgba(path):
    pixels = subprocess.check_output(["magick", str(path), "-depth", "8", "rgba:-"])
    if len(pixels) != SIZE * SIZE * 4:
        raise ValueError(f"Expected a {SIZE}x{SIZE} sprite: {path}")
    return pixels


def offset(x, y):
    return (y * SIZE + x) * 4


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("core_images", type=Path)
    args = parser.parse_args()

    sprite = bytearray(load_rgba(args.core_images / ZOMBIE))
    archer = load_rgba(args.core_images / ARCHER)
    for y, spans in enumerate(BOW_SPANS, start=34):
        for left, right in spans:
            for x in range(left, right + 1):
                src = offset(x, y)
                pixel = archer[src:src + 4]
                if pixel[3] != 255:
                    raise ValueError(f"Expected an opaque bow pixel at {x},{y}")
                # Turn the bow 90 degrees clockwise around the stock grip.
                # Map grip (45, 40) to the zombie's hand at (45, 40).
                dst = offset(85 - y, x - 5)
                sprite[dst:dst + 4] = pixel

    output = Path(__file__).with_suffix(".png")
    subprocess.run(
        ["magick", "-size", f"{SIZE}x{SIZE}", "-depth", "8", "rgba:-",
         "-strip", f"PNG32:{output}"],
        input=sprite,
        check=True,
    )


if __name__ == "__main__":
    main()
