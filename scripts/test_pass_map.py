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
from engine_log import has_engine_error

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
        assert len(track) == 5, (team, sorted(track))
        entrances = ramps | track
        # Without the ramps and the track, nothing outside reaches the rear court.
        enclosure = connected(crown, open_hexes - entrances)
        assert enclosure <= court, (team, sorted(enclosure - court))
        # No cliff stands within the 2-hex fountain radius. The spires and the
        # player starts stand next to the fountain.
        area = [p for p in court | {n for q in court for n in adjacent(q)} if distance(p, fountain) <= 2]
        assert all(p in court for p in area if 1 <= p[0] <= 40 and 1 <= p[1] <= 40), (team, sorted(area))
        starts = [locations[str(n)] for n in ((1, 3, 5) if team == "sw" else (2, 4, 6))]
        spires = [locations[f"{team}_fountain_spire_{s}"] for s in "ab"]
        assert all(distance(p, fountain) == 1 for p in starts + spires), team
        # The starts face the base: none is farther from the Crownstone than the fountain is.
        assert all(distance(p, crown) <= distance(fountain, crown) for p in starts), team
        for lane in LANES:
            prefix = f"{team}_{lane}"
            gate, barracks, wave = (locations[f"{prefix}_{site}"] for site in ("gate", "barracks", "wave"))
            # The open hexes around the barracks are its attack hexes.
            ring = [n for n in adjacent(barracks) if n in open_hexes and n not in structures]
            assert len(ring) >= 3, (prefix, ring)
            assert all(distance(n, gate) <= 3 for n in ring), prefix
            # The gate stands on the court edge with its ramp just outside, and
            # the barracks stands just behind it.
            gate_ramps = [r for r in ramps if distance(gate, r) == 1]
            assert gate_ramps and distance(gate, barracks) == 1, prefix
            assert min(distance(barracks, r) for r in gate_ramps) == 2, prefix
            # No guard aura reaches the gate or its ramp. Some hexes behind the
            # barracks are in guard range, but at least two are not.
            assert all(distance(n, g) >= 4 for n in gate_ramps + [gate] for g in guards), prefix
            assert sum(all(distance(n, g) >= 4 for g in guards) for n in ring) >= 2, prefix
            # A wave spawns in the court next to its barracks, with room to
            # spread, and reaches its barracks and both guards.
            assert wave in court and distance(wave, barracks) == 1, prefix
            assert wave not in structures, prefix
            free = open_hexes - structures
            spawn = connected(wave, free)
            assert sum(distance(wave, p) <= 2 for p in spawn) >= 12, prefix
            assert all(n in spawn for n in ring), prefix
            for g in guards:
                assert any(n in spawn for n in adjacent(g)), (prefix, g)
            # The wave walks down its own gate ramp to the lane road.
            assert any(r in spawn for r in gate_ramps), prefix
            assert all(distance(wave, r) <= 2 for r in gate_ramps), prefix
        # The track joins the jungle without a lane road.
        jungle = connected(next(iter(track)), {p for p in open_hexes - court if terrain[p] not in ("Rr", "Rrc")})
        assert track <= jungle and len(jungle) >= 20, team
    print(f"Crownstone Pass geometry passed: {len(locations)} markers, four tower lines per base, raised rear courts, open fountains, jungle entrances.")


def run(lane, public_addon):
    """Play the scenario with scripted checks. LANE is north, south or no_gates."""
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
        if lane == "no_gates":
            # The siege path of a map without barracks gates, as on Crownstone Lake.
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
                   "--turns", "4" if lane == "no_gates" else "16"]
        for i in range(1, 7):
            command.extend(("--controller", f"{i}:{'ai' if i <= 2 else 'null'}"))
        result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=300)
    expected = "Crownstone Pass no-gate checks passed" if lane == "no_gates" else "Crownstone Pass siege checks passed"
    if has_engine_error(result.stdout) or expected not in result.stdout:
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
        lanes = ("north", "south", "no_gates")
        with ThreadPoolExecutor(max_workers=3) as pool:
            for evidence in pool.map(run, lanes, (args.public_addon.resolve(),) * len(lanes)):
                print(evidence)
