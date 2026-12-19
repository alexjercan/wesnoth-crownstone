"""Generate the 25 x 15 Crownstone Pass test map."""

import argparse
from math import hypot, sqrt
from pathlib import Path

WIDTH, HEIGHT = 25, 15
OUTPUT = Path(__file__).resolve().parents[1] / "dev" / "maps" / "Crownstone_Pass_1v1.map"

# Entries are ordered from the west base toward each lane's midpoint.
NORTH = {
    "base_tower": (5, 6), "barracks": (5, 5), "wave": (6, 4),
    "inner_tower": (8, 3), "outer_tower": (10, 3),
}
SOUTH = {
    "base_tower": (5, 10), "barracks": (5, 11), "wave": (6, 11),
    "inner_tower": (8, 12), "outer_tower": (10, 12),
}
CROWN = (5, 8)
FOUNTAIN = (3, 8)
NORTH_BEND = (13, 3)
ARENA = (13, 8)


def mirror(point):
    x, y = point
    # Odd width preserves column parity, so rotation offsets even columns.
    return WIDTH + 1 - x, HEIGHT + 1 - y - (x % 2 == 0)


def center(point):
    x, y = point
    return x * sqrt(3) / 2, y + (x % 2 == 0) * 0.5


def route_distance(point, route):
    x, y = center(point)
    distances = []
    for start, end in zip(route, route[1:]):
        u, v = center(start)
        a, b = center(end)
        dx, dy = a - u, b - v
        t = max(0, min(1, ((x - u) * dx + (y - v) * dy) / (dx * dx + dy * dy)))
        distances.append(hypot(x - u - t * dx, y - v - t * dy))
    return min(distances)


def markers():
    pairs = [
        (CROWN, "sw_crownstone", "ne_crownstone", "Rrc"),
        (FOUNTAIN, "sw_fountain", "ne_fountain", "Rrc"),
        ((2, 6), "sw_fountain_spire_a", "ne_fountain_spire_a", "Rrc"),
        ((2, 9), "sw_fountain_spire_b", "ne_fountain_spire_b", "Rrc"),
        ((3, 9), "1", "2", "Rrc"),
        ((3, 7), "3", "4", "Rrc"),
        ((2, 8), "5", "6", "Rrc"),
        (NORTH_BEND, "north_bend", "south_bend", "Rr"),
    ]
    for lane, opposite, sites in (("north", "south", NORTH), ("south", "north", SOUTH)):
        for site, point in sites.items():
            tile = "Rrc" if site in ("base_tower", "barracks") else "Rr"
            pairs.append((point, f"sw_{lane}_{site}", f"ne_{opposite}_{site}", tile))
    return pairs


def generate():
    north_road = [CROWN, *NORTH.values(), NORTH_BEND]
    north_road += [mirror(p) for p in [*reversed(SOUTH.values()), CROWN]]
    base_road = [FOUNTAIN, CROWN]
    footpath = [CROWN, ARENA]
    # Sparse cover flanks the approaches. Leave the central meadow open and
    # keep the lane shoulders clear for full waves and occupied waypoints.
    cover = {
        (7, 6): "Gg^Fds", (8, 5): "Gg^Fds", (9, 5): "Gg^Fds",
        (7, 9): "Hh", (8, 9): "Hh", (8, 10): "Hh",
    }
    terrain = {}
    for y in range(HEIGHT + 2):
        for x in range(WIDTH + 2):
            p = x, y
            if p in terrain:
                continue
            q = mirror(p)
            if min(x, y, q[0], q[1]) <= 1:
                tile = "Mm^Xm"
            elif min(route_distance(p, base_road), route_distance(q, base_road)) <= 1.6:
                tile = "Rrc"
            elif min(route_distance(p, north_road), route_distance(q, north_road)) <= 1.4:
                tile = "Rr"
            elif min(route_distance(p, footpath), route_distance(q, footpath)) <= 0.7:
                tile = "Re"
            else:
                tile = cover.get(p) or cover.get(q) or ("Gs" if (x + 2 * y) % 7 == 0 else "Gg")
            terrain[p] = terrain[q] = tile

    for p, name, opposite, tile in markers():
        terrain[p] = f"{name} {tile}"
        terrain[mirror(p)] = f"{opposite} {tile}"
    return "\n".join(
        ", ".join(terrain[x, y] for x in range(WIDTH + 2)) for y in range(HEIGHT + 2)
    ) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=OUTPUT)
    args = parser.parse_args()
    args.output.write_text(generate(), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
