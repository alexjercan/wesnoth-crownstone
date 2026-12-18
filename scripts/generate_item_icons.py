#!/usr/bin/env python3
"""Regenerate images/items/*.png from clanker/game-design.html using Inkscape."""

import argparse
from pathlib import Path
import re
import subprocess
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]
SVG_NS = "http://www.w3.org/2000/svg"


def approved_sprites():
    page = (ROOT / "clanker/game-design.html").read_text(encoding="utf-8")
    items = page.split('<section id="items">', 1)[1].split('<section id="economy">', 1)[0]
    definitions = re.search(r'<svg width="0"[^>]*>.*?</svg>', page, re.S)
    if definitions is None:
        raise ValueError("Missing approved SVG definitions")
    symbols = {
        symbol.attrib["id"]: symbol
        for symbol in ET.fromstring(definitions.group()).iter(f"{{{SVG_NS}}}symbol")
    }
    cards = re.findall(r'<article class="card [^"]+" id="([a-z0-9-]+)">(.*?)</article>', items, re.S)
    if len(cards) != 15 or len({item_id for item_id, _ in cards}) != 15:
        raise ValueError("Expected 15 distinct approved item cards")
    for item_id, card in cards:
        icon = re.search(r'<use href="#([^"]+)"\s*/>', card)
        if icon is None or icon.group(1) not in symbols:
            raise ValueError(f"Missing approved SVG symbol for {item_id}")
        symbol = symbols[icon.group(1)]
        if symbol.get("viewBox") != "0 0 16 16":
            raise ValueError(f"Expected a 16x16 sprite for {item_id}")
        yield item_id, symbol


def render(symbol):
    # Four output pixels per source pixel. Half a source pixel crops 2 output
    # pixels from each side of the original 64x64 tile, as on the proposal page.
    svg = ET.Element(f"{{{SVG_NS}}}svg", {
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
    args = parser.parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    ET.register_namespace("", SVG_NS)
    for item_id, symbol in approved_sprites():
        (args.output_dir / f"{item_id}.png").write_bytes(render(symbol))


if __name__ == "__main__":
    main()
