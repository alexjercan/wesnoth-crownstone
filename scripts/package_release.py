#!/usr/bin/env python3
"""Build the public Wesnoth add-on ZIP from tracked runtime files."""

import argparse
from pathlib import Path
import re
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]
ADDON = "wesnoth-crownstone"
PUBLIC_PATHS = ("_main.cfg", "eras", "gui", "images", "lua", "maps", "scenarios", "units")
LEGAL_FILES = ("LICENSE", "LICENSE.txt", "COPYING", "COPYING.txt", "NOTICE", "NOTICE.txt")
VERSION = re.compile(r"v(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)(?:-(?:alpha|beta|rc)\.[1-9][0-9]*)?")
REQUIRED = {"_main.cfg", "scenarios/Crownstone_Pass.cfg", "scenarios/Crownstone_Pass_Lake.cfg"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("version", help="version tag, e.g. v0.1.0 or v0.1.0-rc.1")
    parser.add_argument("--output-dir", type=Path, default=Path("dist"))
    args = parser.parse_args()
    if not VERSION.fullmatch(args.version):
        parser.error("expected vMAJOR.MINOR.PATCH with an optional -alpha.N, -beta.N, or -rc.N")

    tracked = subprocess.check_output(
        ["git", "ls-files", "-z", "--", *PUBLIC_PATHS, *LEGAL_FILES], cwd=ROOT,
    ).decode("utf-8").split("\0")
    paths = sorted({name for name in tracked if name and not name.lower().endswith(".pbl")})
    missing = REQUIRED.difference(paths)
    if missing:
        parser.error(f"missing public files: {', '.join(sorted(missing))}")
    for name in paths:
        path = ROOT / name
        if path.is_symlink() or not path.is_file() or not path.resolve().is_relative_to(ROOT):
            parser.error(f"expected a regular file inside the repository: {name}")

    args.output_dir.mkdir(parents=True, exist_ok=True)
    dest = args.output_dir / f"{ADDON}-{args.version}.zip"
    with zipfile.ZipFile(dest, "w") as archive:
        for name in paths:
            entry = zipfile.ZipInfo(f"{ADDON}/{name}")
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, (ROOT / name).read_bytes(), zipfile.ZIP_DEFLATED)
    print(dest)


if __name__ == "__main__":
    main()
