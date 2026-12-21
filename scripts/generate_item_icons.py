#!/usr/bin/env python3
"""Regenerate or check the cp254 item PNGs from clanker/game-design.html with Inkscape."""

import argparse
from pathlib import Path
import re
import subprocess
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]
ITEM_PREFIX = "cp254-"
ITEM_COUNT = 41


def approved_sprites():
    page = (ROOT / "clanker/game-design.html").read_text(encoding="utf-8")
    items = page.split('<section id="items" class="item-catalog">', 1)[1].split('<section id="mechanics">', 1)[0]
    definitions = re.search(r'<svg class="sprite-sheet"[^>]*>.*?</svg>', page, re.S)
    if definitions is None:
        raise ValueError("Missing approved SVG sprite sheet")
    symbols = {
        symbol.attrib["id"]: symbol
        for symbol in ET.fromstring(definitions.group()).iter("symbol")
    }
    cards = re.findall(r'<article class="card [^"]+" id="([a-z0-9-]+)">(.*?)</article>', items, re.S)
    if len(cards) != ITEM_COUNT or len({item_id for item_id, _ in cards}) != ITEM_COUNT:
        raise ValueError(f"Expected {ITEM_COUNT} distinct approved item cards")
    for item_id, card in cards:
        icon = re.search(r'<use href="#([^"]+)"\s*/>', card)
        if icon is None or icon.group(1) not in symbols:
            raise ValueError(f"Missing approved SVG symbol for {item_id}")
        symbol = symbols[icon.group(1)]
        if symbol.get("viewBox") != "0 0 16 16":
            raise ValueError(f"Expected a 16x16 sprite for {item_id}")
        yield f"{ITEM_PREFIX}{item_id}.png", symbol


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
