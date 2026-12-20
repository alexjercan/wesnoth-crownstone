"""Launch the compact Crownstone Pass 1v1 in a temporary local profile."""

from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
COMPACT_ID = "Crownstone_Pass_1v1"
COMPACT_CFG = Path(f"scenarios/{COMPACT_ID}.cfg")


def stage_compact(profile):
    addon = profile / "userdata/data/add-ons/wesnoth-crownstone"
    (addon / "scenarios").mkdir(parents=True)
    for name in ("_main.cfg", "eras", "gui", "images", "lua", "maps", "units", "dev"):
        (addon / name).symlink_to(ROOT / name)
    for scenario in (ROOT / "scenarios").glob("*.cfg"):
        (addon / "scenarios" / scenario.name).symlink_to(scenario)
    # The normal add-on only includes scenarios/. Stage the dev config there
    # after the standard config that defines the macros it uses.
    (addon / COMPACT_CFG).write_bytes((ROOT / "dev" / COMPACT_CFG).read_bytes())
    return addon


def profile_options(profile):
    return ["--nocache", "--userdata-dir", str(profile / "userdata"),
            "--userconfig-dir", str(profile / "config"), "--usercache-dir", str(profile / "cache")]


def main():
    with TemporaryDirectory(prefix="crownstone-dev-") as temp_dir:
        profile = Path(temp_dir)
        stage_compact(profile)
        return subprocess.call([
            "wesnoth", *profile_options(profile), "--multiplayer", "--scenario", COMPACT_ID,
            "--era", "Crownstone_Pass_Era", "--controller", "1:human", "--controller", "2:human",
        ])


if __name__ == "__main__":
    raise SystemExit(main())
