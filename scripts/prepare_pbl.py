#!/usr/bin/env python3
"""Write local Wesnoth publishing metadata for an unpacked Crownstone release."""

import argparse
from pathlib import Path
from string import Template

from package_release import ADDON, ROOT, VERSION


TEMPLATE = ROOT / "packaging/_server.pbl.in"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("addon_dir", type=Path, help=f"unpacked {ADDON} directory")
    parser.add_argument("--author", required=True, help="your Wesnoth forum username")
    parser.add_argument("--version", required=True, help="release version without the leading v")
    parser.add_argument("--replace", action="store_true", help="replace existing local _server.pbl metadata")
    args = parser.parse_args()

    author = args.author.strip()
    if not author or not author.isprintable() or any(char in author for char in '",'):
        parser.error("--author must be one forum username without quotes, commas, or control characters")
    if not VERSION.fullmatch("v" + args.version):
        parser.error("--version must be X.Y.Z with an optional -alpha.N, -beta.N, or -rc.N suffix")

    addon = args.addon_dir
    if (addon.name != ADDON or addon.is_symlink() or addon.resolve().is_relative_to(ROOT)
            or not (addon / "_main.cfg").is_file()):
        parser.error(f"expected an unpacked {ADDON} directory outside the source checkout, not a symlink")
    dest = addon / "_server.pbl"
    if dest.is_symlink():
        parser.error(f"refusing to write through symlink: {dest}")

    text = Template(TEMPLATE.read_text(encoding="utf-8")).substitute(author=author, version=args.version)
    try:
        with dest.open("w" if args.replace else "x", encoding="utf-8") as output:
            output.write(text)
    except FileExistsError:
        parser.error(f"{dest} already exists; use --replace to replace it")
    print(dest)


if __name__ == "__main__":
    main()
