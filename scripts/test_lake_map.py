"""Verify Crownstone Lake geometry and play in the public scenario."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

from check_compact_map import connected, distance, load
from generate_lake_map import BRIDGE, CROWN, GUARD_PATH, HEIGHT, OUTPUT, WALL, WIDTH, generate, markers, mirror, route_distance, themed
from engine_log import has_engine_error

ROOT = Path(__file__).resolve().parents[1]
SCENARIO = "Crownstone_Pass_Lake"


def check_geometry():
    assert OUTPUT.read_bytes() == generate().encode(), "Regenerate Crownstone Lake"
    terrain, locations, size = load(OUTPUT)
    assert size == (WIDTH, HEIGHT) == (40, 16)
    assert all(terrain[mirror(p)] == themed(mirror(p), tile) for p, tile in terrain.items() if p[0] <= WIDTH // 2)
    for p, west, east, tile in markers():
        assert locations[west] == p and locations[east] == mirror(p) and terrain[p] == tile
    assert all(terrain[p] == "Mm^Xm" and terrain[mirror(p)] == "Md^Xm" for p in WALL)
    assert locations["sw_crownstone"] == CROWN and locations["ne_crownstone"] == mirror(CROWN)
    assert connected((10, 8), WALL) == WALL
    assert all(p in WALL for p in ((7, 5), (9, 7), (10, 8), (9, 10), (7, 11)))
    assert locations["sw_north_barracks"] == (9, 4) and locations["sw_south_barracks"] == (9, 13)
    guards = {locations[f"sw_{lane}_base_tower"] for lane in ("north", "south")}
    assert guards == {(6, 7), (6, 9)}
    assert (6, 12) in connected((6, 4), GUARD_PATH - guards - {CROWN})
    assert CROWN in connected((6, 4), GUARD_PATH | {CROWN})
    assert {(9, 8), (9, 9)} <= connected(CROWN, GUARD_PATH | {CROWN})
    # No inland route can cross the escarpment without going around an end.
    for orient in (lambda p: p, mirror):
        middle = {p for p, tile in terrain.items() if 5 <= orient(p)[1] <= 11 and not tile.endswith("^Xm")}
        assert orient((11, 8)) not in connected(orient((4, 8)), middle)
    _, standard, _ = load(ROOT / "maps/Crownstone_Pass.map")
    # The lake has no outer towers, no gates, and no neutral camps.
    assert locations.keys() == {name for name in standard
                                if not name.endswith(("_outer_tower", "_gate")) and not name.startswith("camp_") and name != "forest_ford"}
    bridges = {BRIDGE, mirror(BRIDGE)}
    assert terrain[BRIDGE] == "Ww^Bw|" and terrain[mirror(BRIDGE)] == "Wwg^Bw|"
    water = {p for p, tile in terrain.items() if tile in {"Wo", "Ww", "Wog", "Wwg"}} | bridges
    assert len(water) >= 55 and connected((20, 8), water) == water
    assert sum(tile == "Ss" for tile in terrain.values()) >= 20
    assert sum(tile in {"Mm", "Md"} for tile in terrain.values()) >= 10
    assert sum("^Fd" in tile for tile in terrain.values()) >= 36
    road = {p for p, tile in terrain.items() if tile in {"Rrc", "Rr", "Re", "Urb", "Rb", "Rd"}} | bridges
    structures = {p for name, p in locations.items() if name.endswith(("tower", "crownstone", "barracks", "fountain"))}
    west_connector = {p for p in road if 10 <= p[0] <= 13} - structures
    # Both ends contain lane towers. Check the road between them, not through them.
    assert (12, 13) in connected((12, 4), west_connector)
    assert (12, 13) not in connected((12, 4), west_connector - bridges)
    for team, foe, slots in (("sw", "ne", "135"), ("ne", "sw", "246")):
        for slot in slots:
            start = locations[slot]
            assert distance(start, locations[f"{team}_fountain"]) <= 2
            accessible = connected(start, road - structures)
            assert all(locations[f"{team}_{lane}_wave"] in accessible for lane in ("north", "south"))
        for lane, other in (("north", "south"), ("south", "north")):
            own, enemy = f"{team}_{lane}", f"{foe}_{lane}"
            crown = locations[f"{foe}_crownstone"]
            route = [locations[name] for name in (
                f"{own}_wave", f"{own}_inner_tower", f"{lane}_bend", f"{enemy}_inner_tower",
                f"{enemy}_wave", f"{enemy}_barracks", f"{foe}_crownstone",
            )]
            corridor = {p for p in road if distance(p, crown) <= 6 or route_distance(p, route) <= 3}
            clear = corridor - structures
            assert sum(distance(route[0], p) <= 2 for p in connected(route[0], clear)) >= 6
            for name in (f"{enemy}_inner_tower", f"{enemy}_base_tower", f"{foe}_{other}_base_tower", f"{foe}_crownstone"):
                goal = locations[name]
                assert goal in corridor and goal in connected(route[0], clear | {goal}), (own, name)
                clear.add(goal)
    print(f"Crownstone Lake geometry passed: {len(locations)} markers, {len(water)} lake hexes, four lane routes.")


def run(team_size, public_addon):
    events = f"""
    # Keep the stock RCA AI. These checks script the economy themselves.
    [event]
        name=prestart
        [set_variable]
            name=cp_hero_ai_off
            value=yes
        [/set_variable]
    [/event]
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/lake_map.lua")>>
    [/lua]
    [event]
        name=turn refresh
        first_time_only=no
        [cp_lake_verify_refresh]
            team_size={team_size}
        [/cp_lake_verify_refresh]
    [/event]
    [event]
        name=side turn end
        first_time_only=no
        [cp_lake_verify_end]
        [/cp_lake_verify_end]
    [/event]
"""
    with TemporaryDirectory(prefix="crownstone-lake-") as temp_dir:
        profile = Path(temp_dir)
        addon = profile / "userdata/data/add-ons/wesnoth-crownstone"
        (addon / "scenarios").mkdir(parents=True)
        for name in ("_main.cfg", "eras", "gui", "images", "lua", "maps", "units"):
            (addon / name).symlink_to(public_addon / name)
        (addon / "tests").symlink_to(ROOT / "tests")
        for scenario in ("Crownstone_Pass", SCENARIO):
            path = Path("scenarios") / (scenario + ".cfg")
            text = (public_addon / path).read_text(encoding="utf-8").replace("    theme=CP_Equipment\n", "")
            if scenario == SCENARIO:
                text = text.replace("[/multiplayer]", events + "[/multiplayer]")
            (addon / path).write_text(text, encoding="utf-8")
        command = ["wesnoth", "--nogui", "--userdata-dir", str(profile / "userdata"),
                   "--userconfig-dir", str(profile / "config"), "--usercache-dir", str(profile / "cache"),
                   "--multiplayer", "--scenario", SCENARIO, "--era", "Crownstone_Pass_Era", "--turns", "14"]
        for i in range(1, 7):
            command.extend(("--controller", f"{i}:{'ai' if i <= 2 * team_size else 'null'}"))
        result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=60)
    if result.returncode or has_engine_error(result.stdout) or "Crownstone Lake checks passed" not in result.stdout:
        raise SystemExit(f"{team_size}v{team_size}:\n{result.stdout}")
    return f"Crownstone Lake {team_size}v{team_size}: draft, spawns, waves, structure progression and base routing passed."


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--public-addon", type=Path, default=ROOT,
                        help="test an unpacked public release instead of the source tree")
    public_addon = parser.parse_args().public_addon.resolve()
    check_geometry()
    with ThreadPoolExecutor(max_workers=3) as pool:
        for evidence in pool.map(run, (1, 2, 3), (public_addon,) * 3):
            print(evidence)
