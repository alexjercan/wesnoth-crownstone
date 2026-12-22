#!/usr/bin/env python3
"""Regenerate or check the cp254 item PNGs from the SVGs in web/src/site/content/item-icons/ with Inkscape."""

import argparse
from pathlib import Path
import subprocess
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]
ITEM_PREFIX = "cp254-"
ITEM_COUNT = 41
ICONS = ROOT / "web/src/site/content/item-icons"


def approved_sprites():
    files = sorted(ICONS.glob("*.svg"))
    if len(files) != ITEM_COUNT:
        raise ValueError(f"Expected {ITEM_COUNT} item SVGs in {ICONS.relative_to(ROOT)}, found {len(files)}")
    for path in files:
        icon = ET.parse(path).getroot()
        if icon.get("viewBox") != "0 0 16 16":
            raise ValueError(f"Expected a 16x16 sprite in {path.name}")
        # Drop the SVG namespace, so render() writes plain tag names.
        for node in icon.iter():
            node.tag = node.tag.rsplit("}", 1)[-1]
        yield f"{ITEM_PREFIX}{path.stem}.png", icon


def render(symbol):
    # Keep the shop's 60x60 icon size. Scale each source pixel to four pixels
    # and trim two pixels of transparent padding from each edge of the tile.
    svg = ET.Element("svg", {
        "xmlns": "http://www.w3.org/2000/svg",
        "width": "60", "height": "60", "viewBox": "0.5 0.5 15 15",
        "shape-rendering": "crispEdges",
    })
    svg.extend(symbol)
    return subprocess.run(
        ["inkscape", "--pipe", "--export-type=png", "--export-filename=-"],
        input=ET.tostring(svg), stdout=subprocess.PIPE, check=True,
    ).stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, default=ROOT / "images/items")
    parser.add_argument("--check", action="store_true", help="compare generated PNG bytes without writing files")
    args = parser.parse_args()
    sprites = dict(approved_sprites())
    if not args.check:
        args.output_dir.mkdir(parents=True, exist_ok=True)
    problems = []
    for name, symbol in sprites.items():
        path = args.output_dir / name
        png = render(symbol)
        if not args.check:
            path.write_bytes(png)
        elif not path.is_file():
            problems.append(f"Missing: {path}")
        elif path.read_bytes() != png:
            problems.append(f"Out of date: {path}")
    if args.check:
        for path in sorted(args.output_dir.glob(f"{ITEM_PREFIX}*.png")):
            if path.name not in sprites:
                problems.append(f"Unexpected: {path}")
    if problems:
        parser.exit(1, "\n".join(problems) + "\n")
    print(f"{'Checked' if args.check else 'Generated'} {len(sprites)} item PNGs in {args.output_dir}")


if __name__ == "__main__":
    main()
