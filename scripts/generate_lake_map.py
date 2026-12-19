"""Generate the public 40 x 16 Crownstone Lake arena."""

import argparse
from pathlib import Path

from generate_compact_map import center, route_distance

WIDTH, HEIGHT = 40, 16


def mirror(point):
    x, y = point
    # With even width the rotation swaps odd and even columns.
    return WIDTH + 1 - x, HEIGHT + 1 - y


OUTPUT = Path(__file__).resolve().parents[1] / "maps" / "Crownstone_Pass_Lake.map"
CROWN = (8, 8)
FOUNTAIN = (2, 8)
NORTH = {"base_tower": (6, 7), "barracks": (9, 4), "wave": (10, 3), "inner_tower": (12, 3)}
SOUTH = {"base_tower": (6, 9), "barracks": (9, 13), "wave": (10, 14), "inner_tower": (12, 14)}
NORTH_BEND = (20, 3)
NORTH_ROAD = [NORTH["wave"], NORTH["inner_tower"], NORTH_BEND,
              mirror(SOUTH["inner_tower"]), mirror(SOUTH["wave"])]
BASE_ROAD = [NORTH["wave"], (7, 3), (5, 4), (3, 5), (3, 11), (5, 13), (7, 14), SOUTH["wave"]]
PLAZA = [(3, 5), (3, 11)]
CONNECTOR = [(12, 3), (12, 6), (11, 8), (12, 11), (12, 14)]
# The cliff wraps around the Crownstone and opens toward its own fountain.
WALL = {
    (7, 5), (7, 6), (8, 5), (8, 6), (9, 7),
    (10, 7), (10, 8), (10, 9),
    (9, 10), (8, 10), (8, 11), (7, 10), (7, 11),
}
GUARD_PATH = {(5, y) for y in range(5, 12)} | {(6, y) for y in range(4, 14)} | {
    (7, 4), (8, 4), (7, 7), (7, 8), (7, 9), (8, 7), (8, 9), (9, 8), (9, 9),
    (7, 12), (8, 12), (7, 13),
}
BRIDGE = (12, 7)
# A short lake inlet crosses the bank path. It stops before the base cliffs.
INLET = {(x, 7): "Ww" for x in range(11, 15)} | {
    BRIDGE: "Ww^Bw|", (12, 8): "Re", (11, 8): "Ss", (13, 8): "Ss",
}
ASHEN = {"Gg": "Gll", "Gs": "Gd", "Rrc": "Urb", "Rr": "Rb", "Re": "Rd",
         "Gg^Fds": "Gll^Fdw", "Gs^Fds": "Gll^Fdw", "Hh": "Hd", "Mm": "Md", "Mm^Xm": "Md^Xm",
         "Ww": "Wwg", "Ww^Bw|": "Wwg^Bw|", "Wo": "Wog"}


def themed(point, tile):
    return ASHEN.get(tile, tile) if point[0] > WIDTH // 2 else tile


def markers():
    pairs = [
        (CROWN, "sw_crownstone", "ne_crownstone", "Rrc"),
        (FOUNTAIN, "sw_fountain", "ne_fountain", "Rrc"),
        ((2, 6), "sw_fountain_spire_a", "ne_fountain_spire_a", "Rrc"),
        ((2, 9), "sw_fountain_spire_b", "ne_fountain_spire_b", "Rrc"),
        ((3, 8), "1", "2", "Rrc"), ((3, 7), "3", "4", "Rrc"), ((3, 9), "5", "6", "Rrc"),
        (NORTH_BEND, "north_bend", "south_bend", "Rr"),
    ]
    for lane, opposite, sites in (("north", "south", NORTH), ("south", "north", SOUTH)):
        for site, point in sites.items():
            tile = "Rrc" if site in ("base_tower", "barracks") else "Rr"
            pairs.append((point, f"sw_{lane}_{site}", f"ne_{opposite}_{site}", tile))
    return pairs


def generate():
    cover = {
        # Rock spurs at the foot of the walls, with woods on the lower slopes.
        (9, 5): "Hh", (10, 6): "Gs^Fds",
        (9, 6): "Hh", (10, 10): "Hh",
        (9, 11): "Gs^Fds", (10, 11): "Mm", (9, 12): "Hh", (10, 12): "Gg^Fds",
        # Lake-edge woods and rocky headlands.
        (13, 5): "Gs^Fds", (14, 5): "Gg^Fds", (15, 5): "Gg^Fds", (13, 6): "Hh",
        (13, 10): "Gs^Fds", (13, 11): "Gs^Fds", (14, 11): "Gg^Fds", (13, 12): "Gg^Fds",
        (14, 12): "Hh", (15, 12): "Mm", (16, 12): "Hh", (14, 13): "Gg^Fds",
        # Wider reed beds replace part of the beach, not the shore road.
        (16, 5): "Ss", (17, 5): "Ss", (17, 6): "Ss", (18, 5): "Ss",
        (14, 9): "Ss", (14, 10): "Ss", (15, 10): "Ss", (15, 11): "Ss", (16, 11): "Ss",
        (18, 12): "Ss", (19, 12): "Ss",
        # Treelines and outcrops on the outside shoulders of both lanes.
        (3, 2): "Gg^Fds", (4, 2): "Gg^Fds", (5, 2): "Gs^Fds",
        (9, 2): "Mm", (11, 2): "Gs^Fds", (12, 2): "Gg^Fds", (13, 2): "Gg^Fds",
        (15, 2): "Hh", (16, 2): "Mm", (17, 2): "Hh", (18, 2): "Gg^Fds", (19, 2): "Gs^Fds",
        (3, 15): "Gs^Fds", (4, 15): "Gg^Fds", (5, 15): "Gg^Fds", (7, 15): "Hh", (8, 15): "Mm",
        (14, 15): "Hh", (15, 15): "Mm", (17, 15): "Gs^Fds", (18, 15): "Gg^Fds", (20, 15): "Gs^Fds",
    }
    mx, my = center((20, 8))
    mx += (center((21, 9))[0] - mx) / 2
    my += (center((21, 9))[1] - my) / 2
    terrain = {}
    for y in range(HEIGHT + 2):
        for x in range(WIDTH + 2):
            p = (x, y)
            if p in terrain:
                continue
            q = mirror(p)

            def near(route, distance):
                return min(route_distance(p, route), route_distance(q, route)) <= distance

            px, py = center(p)
            lake = ((px - mx) / 6.1) ** 2 + ((py - my) / 3.45) ** 2
            if min(x, y, *q) <= 1 or p in WALL or q in WALL:
                tile = "Mm^Xm"
            elif near(PLAZA, 1.35):
                tile = "Rrc"
            elif near(NORTH_ROAD, 0.85) or near(BASE_ROAD, 1.2):
                tile = "Rr"
            elif p in GUARD_PATH or q in GUARD_PATH:
                tile = "Re"
            elif p in INLET or q in INLET:
                tile = INLET.get(p) or INLET[q]
            elif near(CONNECTOR, 0.65):
                tile = "Re"
            elif p in cover or q in cover:
                tile = cover.get(p) or cover[q]
            elif lake <= 0.65:
                tile = "Wo"
            elif lake <= 1.0:
                tile = "Ww"
            elif lake <= 1.35:
                tile = "Ds"
            else:
                tile = "Gs" if (x + 2 * y) % 7 == 0 else "Gg"
            terrain[p] = terrain[q] = tile

    for point, tile in terrain.items():
        terrain[point] = themed(point, tile)
    for point, west, east, tile in markers():
        terrain[point] = f"{west} {themed(point, tile)}"
        terrain[mirror(point)] = f"{east} {themed(mirror(point), tile)}"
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
