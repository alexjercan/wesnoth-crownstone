"""Generate the public 25 x 15 Crownstone Lake arena."""

import argparse
from pathlib import Path

from generate_compact_map import HEIGHT, WIDTH, center, mirror, route_distance

OUTPUT = Path(__file__).resolve().parents[1] / "maps" / "Crownstone_Pass_Lake.map"
CROWN = (4, 7)
FOUNTAIN = (2, 8)
NORTH = {"base_tower": (4, 6), "barracks": (4, 4), "wave": (5, 3), "inner_tower": (7, 3)}
SOUTH = {"base_tower": (4, 9), "barracks": (4, 11), "wave": (5, 12), "inner_tower": (7, 12)}
NORTH_BEND = (13, 3)
NORTH_ROAD = [NORTH["wave"], NORTH["inner_tower"], NORTH_BEND,
              mirror(SOUTH["inner_tower"]), mirror(SOUTH["wave"])]
BASE_ROAD = [NORTH["wave"], NORTH["barracks"], CROWN, SOUTH["barracks"], SOUTH["wave"]]
PLAZA = [FOUNTAIN, CROWN]
CONNECTOR = [(7, 3), (8, 6), (8, 9), (7, 12)]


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
        (5, 5): "Gg^Fds", (6, 5): "Gg^Fds", (6, 6): "Gs^Fds", (6, 7): "Hh",
        (5, 10): "Hh", (6, 10): "Hh", (9, 4): "Gg^Fds", (10, 4): "Gs^Fds",
        (8, 11): "Gg^Fds", (9, 11): "Gs^Fds", (12, 11): "Hh", (13, 11): "Hh",
        (9, 6): "Gs^Fds", (9, 7): "Gs^Fds", (10, 10): "Ss", (11, 10): "Ss",
        (7, 2): "Hh", (12, 2): "Hh", (13, 2): "Hh", (14, 2): "Hh",
        (3, 5): "Gg^Fds", (3, 10): "Gg^Fds", (4, 12): "Ds",
    }
    mx, my = center((13, 8))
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
            lake = ((px - mx) / 4.1) ** 2 + ((py - my) / 2.8) ** 2
            if min(x, y, *q) <= 1:
                tile = "Mm^Xm"
            elif near(PLAZA, 1.15):
                tile = "Rrc"
            elif near(NORTH_ROAD, 0.85) or near(BASE_ROAD, 1.2):
                tile = "Rr"
            elif near(CONNECTOR, 0.65):
                tile = "Re"
            elif lake <= 0.65:
                tile = "Wo"
            elif lake <= 1.0:
                tile = "Ww"
            elif lake <= 1.35:
                tile = "Ds"
            else:
                tile = cover.get(p) or cover.get(q) or ("Gs" if (x + 2 * y) % 7 == 0 else "Gg")
            terrain[p] = terrain[q] = tile

    for point, west, east, tile in markers():
        terrain[point] = f"{west} {tile}"
        terrain[mirror(point)] = f"{east} {tile}"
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
