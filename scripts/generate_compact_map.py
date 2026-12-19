"""Generate the 26 x 26 Crownstone Pass test map."""

import argparse
from math import hypot, sqrt
from pathlib import Path

SIZE = 26
OUTPUT = Path(__file__).resolve().parents[1] / "maps" / "Crownstone_Pass_1v1.map"

# Entries are ordered from the southwest base toward each lane's midpoint.
NORTH = {
    "base_tower": (5, 20), "barracks": (6, 18), "wave": (6, 17),
    "inner_tower": (7, 14), "outer_tower": (6, 9),
}
SOUTH = {
    "base_tower": (8, 22), "barracks": (9, 21), "wave": (10, 21),
    "inner_tower": (13, 23), "outer_tower": (17, 22),
}
CROWN = (6, 21)
FOUNTAIN = (4, 23)
NORTH_BEND = (7, 5)


def mirror(point):
    x, y = point
    return SIZE + 1 - x, SIZE + 1 - y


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
        ((3, 22), "sw_fountain_spire_a", "ne_fountain_spire_a", "Rrc"),
        ((5, 23), "sw_fountain_spire_b", "ne_fountain_spire_b", "Rrc"),
        ((3, 24), "1", "2", "Rrc"),
        ((4, 24), "3", "4", "Rrc"),
        ((5, 24), "5", "6", "Rrc"),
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
    footpath = [CROWN, (9, 18), (11, 16), (13, 13)]
    # Sparse cover flanks the approaches. Leave the central meadow open and
    # keep the lane shoulders clear for full waves and occupied waypoints.
    cover = {
        (9, 8): "Gg^Fds", (10, 8): "Gg^Fds", (10, 9): "Gg^Fds",
        (3, 12): "Hh", (3, 13): "Hh", (8, 11): "Hh", (9, 11): "Hh",
        (11, 18): "Gg^Fds", (12, 18): "Gg^Fds", (12, 19): "Gg^Fds",
        (14, 19): "Hh", (15, 19): "Hh", (16, 20): "Hh",
    }
    terrain = {}
    for y in range(SIZE + 2):
        for x in range(SIZE + 2):
            p = x, y
            if p in terrain:
                continue
            q = mirror(p)
            if min(x, y, SIZE + 1 - x, SIZE + 1 - y) <= 1:
                tile = "Mm^Xm"
            elif min(route_distance(p, base_road), route_distance(q, base_road)) <= 2.15:
                tile = "Rrc"
            elif min(route_distance(p, north_road), route_distance(q, north_road)) <= 1.65:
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
        ", ".join(terrain[x, y] for x in range(SIZE + 2)) for y in range(SIZE + 2)
    ) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=OUTPUT)
    args = parser.parse_args()
    args.output.write_text(generate(), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
