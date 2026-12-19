"""Check the generated compact map against the main map and lane rules."""

from collections import deque
from pathlib import Path
from generate_compact_map import ARENA, HEIGHT, OUTPUT, WIDTH, generate, mirror, route_distance


def load(path):
    rows = path.read_text(encoding="utf-8").splitlines()
    width, height = len(rows[0].split(", ")) - 2, len(rows) - 2
    terrain, markers = {}, {}
    for y, row in enumerate(rows):
        cells = row.split(", ")
        assert len(cells) == width + 2, (path, y)
        for x, cell in enumerate(cells):
            marker, _, tile = cell.rpartition(" ")
            terrain[x, y] = tile
            if marker:
                assert marker not in markers and 1 <= x <= width and 1 <= y <= height, marker
                markers[marker] = x, y
    return terrain, markers, (width, height)


def adjacent(p):
    x, y = p
    dy = 1 if x % 2 == 0 else -1
    return ((x, y - 1), (x, y + 1), (x - 1, y), (x + 1, y), (x - 1, y + dy), (x + 1, y + dy))


def distance(p, q):
    x, y = p
    u, v = q
    dx, dz = x - u, (y - (x + 1) // 2) - (v - (u + 1) // 2)
    return max(abs(dx), abs(dz), abs(dx + dz))


def connected(start, allowed):
    assert start in allowed, start
    seen = {start}
    pending = deque([start])
    while pending:
        for p in adjacent(pending.popleft()):
            if p in allowed and p not in seen:
                seen.add(p)
                pending.append(p)
    return seen


def check():
    assert OUTPUT.read_bytes() == generate().encode("utf-8"), "Regenerate the compact map"
    terrain, markers, dimensions = load(OUTPUT)
    assert dimensions == (WIDTH, HEIGHT) == (25, 15)
    for p, tile in terrain.items():
        assert tile == terrain.get(mirror(p), "Mm^Xm"), (p, tile)
    _, main_markers, (main_width, main_height) = load(Path(__file__).resolve().parents[1] / "maps/Crownstone_Pass.map")
    assert markers.keys() == main_markers.keys(), "Marker schema differs from the main map"
    main_names = {p: name for name, p in main_markers.items()}
    for name, (x, y) in main_markers.items():
        other = main_names[main_width + 1 - x, main_height + 1 - y]
        assert markers[other] == mirror(markers[name]), (name, other)

    road = {p for p, tile in terrain.items() if tile in {"Rr", "Rrc"}}
    structures = {p for name, p in markers.items() if name.endswith(("tower", "crownstone", "barracks", "fountain"))}
    towers = {p for name, p in markers.items() if name.endswith("tower")}
    corridors = set()
    for team, foe, starts in (("sw", "ne", "135"), ("ne", "sw", "246")):
        fountain = markers[f"{team}_fountain"]
        for slot in starts:
            assert distance(markers[slot], fountain) <= 2 and markers[slot] in road, slot
        for lane, other in (("north", "south"), ("south", "north")):
            own, enemy = f"{team}_{lane}", f"{foe}_{lane}"
            crown = markers[f"{foe}_crownstone"]
            # Match the waypoint order and lane width in lua/lane_ai.lua.
            route = [markers[name] for name in (
                f"{own}_wave", f"{own}_inner_tower", f"{own}_outer_tower", f"{lane}_bend",
                f"{enemy}_outer_tower", f"{enemy}_inner_tower", f"{enemy}_wave", f"{enemy}_barracks",
                f"{foe}_crownstone",
            )]
            corridor = {p for p in terrain if distance(p, crown) <= 3 or route_distance(p, route) <= 3}
            corridors.update(corridor)
            spawn = route[0]
            clear = (road & corridor) - structures
            assert sum(distance(spawn, p) <= 2 for p in connected(spawn, clear)) >= 6, own
            for goal in (
                f"{enemy}_outer_tower", f"{enemy}_inner_tower", f"{enemy}_base_tower",
                f"{foe}_{other}_base_tower", f"{foe}_crownstone",
            ):
                target = markers[goal]
                assert target in road & corridor and target in connected(spawn, clear | {target}), (own, goal)
                clear.add(target)

    meadow = {p for p, tile in terrain.items() if tile in {"Gg", "Gs", "Re"}
              and distance(p, ARENA) <= 3
              and all(distance(p, t) > 3 for t in towers)} - corridors
    room = connected(ARENA, meadow)
    assert len(room) >= 15, len(room)
    flat = {p for p, tile in terrain.items() if tile in {"Gg", "Gs", "Rr", "Rrc", "Re"}} - structures
    for slot in "12":
        assert ARENA in connected(markers[slot], flat), slot
    print(f"Compact map geometry passed: {len(markers)} markers, four clear wave routes, {len(room)} neutral arena hexes.")


if __name__ == "__main__":
    check()
