#!/usr/bin/env python3
"""Run AI-vs-AI hero matches and keep each log for scripts/train_ai_trees.py.

Each match is `scripts/smoke_test.py --hero-ai`: six AI heroes, 45 turns. A
match takes several minutes.

    nix develop --command python3 scripts/collect_ai_matches.py --matches 20 --out /tmp/claude-1000/ai-matches
"""

import argparse
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--matches", type=int, default=10)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    start = len(list(args.out.glob("*.log")))
    for index in range(start, start + args.matches):
        began = time.monotonic()
        result = subprocess.run([sys.executable, str(ROOT / "scripts/smoke_test.py"), "--hero-ai"],
                                cwd=ROOT, capture_output=True, text=True)
        log = args.out / f"match-{index:03d}.log"
        log.write_text(result.stdout + result.stderr, encoding="utf-8")
        status = "passed" if result.returncode == 0 else f"exit {result.returncode}"
        print(f"{log.name}: {status}, {time.monotonic() - began:.0f} s", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
