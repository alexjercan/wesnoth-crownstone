"""Re-record the published skill demo clips in the shared 1024x640 frame.

Each job runs its capture driver at the driver's pinned revision in its own
empty directory, then collects the finished media. Drivers without an encode
step use clipframe.encode with their documented crop, trim and poster time.
Run from the repository root:

    python3 clanker/capture/rerecord_published.py --ffmpeg FFMPEG OUT [--only NAME ...]
"""

import argparse
from pathlib import Path
import shutil
import subprocess
import sys

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import clipframe  # noqa: E402

PIN = "cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e"


def run(script, *args):
    subprocess.run([sys.executable, "-B", str(HERE / script), *map(str, args)], check=True)


def collect(source_dir, names, media):
    for name in names:
        for ext in ("mp4", "webm", "webp"):
            shutil.copyfile(Path(source_dir) / f"{name}.{ext}", media / f"{name}.{ext}")


def jobs(ff):
    """Name -> function(work, media). Each name matches the published clip stems."""
    table = {}
    for rank in range(1, 6):
        table[f"aftershock-rank-{rank}"] = lambda w, m, r=rank: (
            run("aftershock.py", "--rank", r, "--ffmpeg", ff, w), collect(w, [f"aftershock-rank-{r}"], m))
        table[f"chain-arrow-rank-{rank}"] = lambda w, m, r=rank: (
            run("chain-arrow.py", "--rank", r, "--ffmpeg", ff, w), collect(w, [f"chain-arrow-rank-{r}"], m))
    table["sweeping-spear-rank-1"] = lambda w, m: (
        run("sweeping-spear.py", "--rank", 1, "--ffmpeg", ff, w), collect(w / "media", ["sweeping-spear-rank-1"], m))
    table["archer-aimed-shot-rank-4"] = lambda w, m: (
        run("archer-325.py", "--case", "aimed_shot", "--ffmpeg", ff, w), collect(w / "media", ["archer-aimed-shot-rank-4"], m))
    table["vanguard-anchor-stance-rank-4"] = lambda w, m: (
        run("vanguard-325.py", "--case", "anchor_stance", "--ffmpeg", ff, w),
        collect(w / "media", ["vanguard-anchor-stance-rank-4"], m))
    table["spellshield-rank-4"] = lambda w, m: (
        run("pyromancer-325.py", "--case", "spellshield", "--ffmpeg", ff, w), collect(w / "media", ["spellshield-rank-4"], m))
    table["duelist-evasion-rank-4"] = lambda w, m: (
        run("duelist-proof.py", "--case", "evasion-rank-4", "--ref", PIN, "--ffmpeg", ff, w),
        collect(w / "media", ["duelist-evasion-rank-4"], m))
    for case in ("formation-rank-4", "good-fortune-rank-4", "shieldbearer-guard-aura-rank-4"):
        table[case] = lambda w, m, c=case: (
            run("general-327.py", "--case", c, "--revision", PIN, "--ffmpeg", ff, w), collect(w, [c], m))
    table["javelineer-pinpoint-throw-rank-4"] = lambda w, m: (
        run("javelineer-proof.py", "--case", "pinpoint-throw", "--ffmpeg", ff, w),
        collect(w, ["javelineer-pinpoint-throw-rank-4"], m))
    # Lightkeeper: crop, trim and poster from lightkeeper.md.
    for case, stem, area, poster in (("beacon", "beacon-rank-4", "696:520:164:124", 3.3),
                                     ("guiding", "guiding-light-rank-4", "668:520:174:124", 11.2)):
        table[stem] = lambda w, m, c=case, s=stem, a=area, p=poster: (
            run("lightkeeper.py", "--case", c, "--ffmpeg", ff, w),
            clipframe.encode(ff, [w / "capture.mp4"], m / s, a, 0.4, p))
    # Frostcaller: crop and trim from frostcaller.md.
    table["frostcaller-rime-armor-rank-4"] = lambda w, m: (
        run("frostcaller.py", "--case", "rime-armor", "--rank", 4, "--ffmpeg", ff, w),
        clipframe.encode(ff, [w / "capture.mp4"], m / "frostcaller-rime-armor-rank-4", "980:520:300:146", 0.3, 0.65))
    # Rider: take 1 of each rank, crop and poster from rider-proof.md.
    for case, rank, area, poster in (("recon", 0, "914:768:110:0", 9.4), ("recon", 1, "914:768:110:0", 9.4),
                                     ("trailblazer", 0, "864:280:160:248", 2.8),
                                     ("trailblazer", 4, "864:280:160:248", 2.8)):
        stem = f"rider-{case}-rank-{rank}"
        table[stem] = lambda w, m, c=case, r=rank, s=stem, a=area, p=poster: (
            run("rider-proof.py", c, w, "--rank", r, "--ffmpeg", ff),
            clipframe.encode(ff, [w / f"r{r}-take1" / "capture.mp4"], m / s, a, 0.4, p))
    return table


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("out", type=Path, help="empty directory for the takes and the finished media")
    parser.add_argument("--ffmpeg", required=True, help="FFmpeg with x11grab, libx264, libvpx-vp9 and libwebp")
    parser.add_argument("--only", nargs="+", help="re-record only these clip stems")
    args = parser.parse_args()
    table = jobs(args.ffmpeg)
    names = args.only or list(table)
    unknown = [name for name in names if name not in table]
    if unknown:
        parser.error("unknown clips: " + ", ".join(unknown))
    out = args.out.resolve()
    media = out / "media"
    media.mkdir(parents=True, exist_ok=True)
    failed = []
    for name in names:
        work = out / "takes" / name
        if (media / f"{name}.mp4").exists():
            print(f"SKIP {name}: already encoded", flush=True)
            continue
        if work.exists():
            shutil.rmtree(work)
        work.mkdir(parents=True)
        try:
            table[name](work, media)
            print(f"DONE {name}", flush=True)
        except (subprocess.CalledProcessError, SystemExit, RuntimeError, AssertionError, FileNotFoundError) as error:
            print(f"FAIL {name}: {error}", flush=True)
            failed.append(name)
    print(f"{len(names) - len(failed)} of {len(names)} clips encoded in {media}")
    if failed:
        print("FAILED: " + " ".join(failed))
        sys.exit(1)


if __name__ == "__main__":
    main()
