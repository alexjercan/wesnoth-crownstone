"""Verify the Crownstone Pass base geometry: four tower lines, a raised rear court and a jungle entrance."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import re
import shutil
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

from check_compact_map import adjacent, connected, distance, load

ROOT = Path(__file__).resolve().parents[1]
MAP = ROOT / "maps/Crownstone_Pass.map"
SIZE = 40
LANES = ("north", "south")
BLOCKED = ("^Xm", "^Qhux")


def mirror(p):
    return SIZE + 1 - p[0], SIZE + 1 - p[1]


def passable(tile):
    return not (tile.endswith(BLOCKED) or tile.startswith(("X", "Qx")) or tile in ("Wo", "Wog"))


def check_geometry():
    generated = MAP.read_bytes()
    subprocess.run([sys.executable, str(ROOT / "scripts/generate_map.py")], check=True)
    assert MAP.read_bytes() == generated, "Regenerate Crownstone Pass"
    terrain, locations, size = load(MAP)
    assert size == (SIZE, SIZE)
    inside = {p for p in terrain if 1 <= p[0] <= SIZE and 1 <= p[1] <= SIZE}
    open_hexes = {p for p in inside if passable(terrain[p])}
    # Both teams get the same movement map and mirrored markers.
    assert all((p in open_hexes) == (mirror(p) in open_hexes) for p in inside)
    assert all(terrain[p].endswith("^Qhh") == terrain[mirror(p)].endswith("^Qhh") for p in inside)
    swap = {"north": "south", "south": "north"}
    for name, p in locations.items():
        if name.startswith("sw_"):
            parts = name[3:].split("_", 1)
            if parts[0] in swap:
                parts[0] = swap[parts[0]]
            assert locations["ne_" + "_".join(parts)] == mirror(p), name
    structures = {p for name, p in locations.items()
                  if name.endswith(("tower", "gate", "barracks", "crownstone", "fountain"))}
    for team in ("sw", "ne"):
        crown = locations[f"{team}_crownstone"]
        guards = [locations[f"{team}_{lane}_base_tower"] for lane in LANES]
        # The raised court is the bluff paving joined to the Crownstone.
        court = connected(crown, {p for p in inside if terrain[p].endswith("^Qhh") and terrain[p].startswith(("Rrc", "Urb"))})
        fountain = locations[f"{team}_fountain"]
        sites = [locations[f"{team}_{lane}_{site}"] for lane in LANES for site in ("gate", "barracks")]
        assert all(p in court for p in guards + sites + [fountain]), team
        # The two guards stand one hex apart, both next to the Crownstone.
        assert distance(*guards) == 2 and all(distance(g, crown) == 1 for g in guards), team
        ramps = {n for p in court for n in adjacent(p) if terrain[n] == "Rr"} - court
        assert len(ramps) == 6, (team, sorted(ramps))
        # A dirt track at the court corner leads into the jungle.
        track = {n for p in court for n in adjacent(p) if terrain[n] == "Re"} - court
        assert len(track) == 3, (team, sorted(track))
        entrances = ramps | track
        # Without the ramps and the track, nothing outside reaches the rear court.
        enclosure = connected(crown, open_hexes - entrances)
        assert not any(locations[f"{team}_{lane}_wave"] in enclosure for lane in LANES), team
        # Cliffs close the fountain pocket. It opens onto one exit hex, next to the Crownstone.
        pocket = connected(fountain, {p for p in open_hexes if distance(p, fountain) <= 2})
        assert all(locations[f"{team}_fountain_spire_{s}"] in pocket for s in "ab"), team
        exits = {n for p in pocket for n in adjacent(p)
                 if n in open_hexes and n not in pocket and n not in structures}
        assert len(exits) == 1 and distance(next(iter(exits)), crown) == 1, (team, sorted(exits))
        for lane in LANES:
            prefix = f"{team}_{lane}"
            gate, barracks, wave = (locations[f"{prefix}_{site}"] for site in ("gate", "barracks", "wave"))
            # The barracks stands on the court edge, so cliffs and its gate
            # close some sides. The open hexes around it are its attack hexes.
            ring = [n for n in adjacent(barracks) if n in open_hexes and n not in structures]
            assert len(ring) >= 3, (prefix, ring)
            assert distance(gate, barracks) == 1, prefix
            assert all(distance(n, gate) <= 3 for n in ring), prefix
            # The gate stands on the court edge with its ramp just outside. No
            # guard aura reaches the gate, the barracks or the hexes around it.
            assert any(distance(gate, r) == 1 for r in ramps), prefix
            assert all(distance(n, g) >= 4 for n in ring + [gate] for g in guards), prefix
            # A wave spawns with room to spread and reaches its barracks and both guards.
            free = open_hexes - structures
            spawn = connected(wave, free)
            assert sum(distance(wave, p) <= 2 for p in spawn) >= 12, prefix
            assert all(n in spawn for n in ring), prefix
            for g in guards:
                assert any(n in spawn for n in adjacent(g)), (prefix, g)
            # Each lane court reaches the rear court through its own ramp.
            outside = free - court
            assert any(r in connected(wave, outside) for r in ramps), prefix
        # The track joins the jungle without a lane road.
        jungle = connected(next(iter(track)), {p for p in open_hexes - court if terrain[p] not in ("Rr", "Rrc")})
        assert track <= jungle and len(jungle) >= 20, team
    print(f"Crownstone Pass geometry passed: {len(locations)} markers, four tower lines per base, raised rear courts, fountain pockets, jungle entrances.")


def run(lane, public_addon):
    """Play the scenario with scripted checks. LANE is north, south or legacy."""
    events = f"""
    # Keep the stock RCA AI. These checks script the siege themselves.
    [event]
        name=prestart
        [set_variable]
            name=cp_hero_ai_off
            value=yes
        [/set_variable]
    [/event]
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/pass_siege.lua")>>
    [/lua]
    [event]
        name=turn refresh
        first_time_only=no
        [cp_pass_verify_refresh]
            lane={lane}
        [/cp_pass_verify_refresh]
    [/event]
    [event]
        name=side turn end
        first_time_only=no
        [cp_pass_verify_end]
            lane={lane}
        [/cp_pass_verify_end]
    [/event]
"""
    with TemporaryDirectory(prefix="crownstone-pass-") as temp_dir:
        profile = Path(temp_dir)
        addon = profile / "userdata/data/add-ons/wesnoth-crownstone"
        (addon / "scenarios").mkdir(parents=True)
        for name in ("_main.cfg", "eras", "gui", "images", "lua", "units"):
            (addon / name).symlink_to(public_addon / name)
        shutil.copytree(public_addon / "maps", addon / "maps")
        if lane == "legacy":
            # A map from before the barracks gates: no gate markers.
            path = addon / "maps/Crownstone_Pass.map"
            text = re.sub(r"(sw|ne)_(north|south)_gate ", "", path.read_text(encoding="utf-8"))
            assert "_gate" not in text
            path.write_text(text, encoding="utf-8")
        (addon / "tests").symlink_to(ROOT / "tests")
        for scenario in ("Crownstone_Pass", "Crownstone_Pass_Lake"):
            path = Path("scenarios") / (scenario + ".cfg")
            text = (public_addon / path).read_text(encoding="utf-8").replace("    theme=CP_Equipment\n", "")
            if scenario == "Crownstone_Pass":
                assert text.count("[/multiplayer]") == 1
                text = text.replace("[/multiplayer]", events + "[/multiplayer]")
            (addon / path).write_text(text, encoding="utf-8")
        command = ["wesnoth", "--nogui", "--userdata-dir", str(profile / "userdata"),
                   "--userconfig-dir", str(profile / "config"), "--usercache-dir", str(profile / "cache"),
                   "--multiplayer", "--scenario", "Crownstone_Pass", "--era", "Crownstone_Pass_Era",
                   "--turns", "4" if lane == "legacy" else "16"]
        for i in range(1, 7):
            command.extend(("--controller", f"{i}:{'ai' if i <= 2 else 'null'}"))
        result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=300)
    expected = "Crownstone Pass legacy checks passed" if lane == "legacy" else "Crownstone Pass siege checks passed"
    if " error " in result.stdout or expected not in result.stdout:
        raise SystemExit(f"{lane}:\n{result.stdout[-6000:]}")
    lines = [line.split("warning wml: ")[-1] for line in result.stdout.splitlines() if "Pass siege " in line]
    return "\n".join(lines + [f"Crownstone Pass {lane}: passed."])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--public-addon", type=Path, default=ROOT,
                        help="test an unpacked public release instead of the source tree")
    parser.add_argument("--geometry-only", action="store_true", help="skip the engine runs")
    args = parser.parse_args()
    check_geometry()
    if not args.geometry_only:
        lanes = ("north", "south", "legacy")
        with ThreadPoolExecutor(max_workers=3) as pool:
            for evidence in pool.map(run, lanes, (args.public_addon.resolve(),) * len(lanes)):
                print(evidence)
