"""Regenerate the Crownstone Pass map from its terrain and marker layout."""

from math import hypot, sqrt
from pathlib import Path
from random import Random

SIZE = 40

def mirror(p):
    return (SIZE + 1 - p[0], SIZE + 1 - p[1])

def xy(p):
    x, y = p
    return (x * sqrt(3) / 2, y + (x % 2 == 0) * 0.5)

def distance(p, q):
    x, y = xy(p)
    u, v = xy(q)
    return hypot(x - u, y - v)

def route_dist(p, route):
    x, y = xy(p)
    ds = []
    for a, b in zip(route, route[1:]):
        u, v = xy(a)
        X, Y = xy(b)
        dx, dy = X - u, Y - v
        t = max(0, min(1, ((x - u) * dx + (y - v) * dy) / (dx * dx + dy * dy)))
        ds.append(hypot(x - u - t * dx, y - v - t * dy))
    return min(ds)

base = (6, 35)
fountain = (4, 37)
ford_center = (7, 8)
forest_ford = (20, 20)
north = [base, (6, 30), (6, 24), (5, 18), (5, 13), ford_center, (10, 6), (15, 5), (21, 6), (27, 6), mirror(base)]
south = [mirror(p) for p in north]
river_half = [(-1, 0), (3, 4), ford_center, (10, 11), (12, 12), (14, 16), (18, 18), (20, 20)]
river = river_half + [mirror(p) for p in reversed(river_half)]
trails = [
    [(6, 24), (10, 22), (12, 23), (14, 25), (15, 29), (20, 31), (23, 33), (26, 35)],
    [(5, 18), (9, 18), (10, 15), (9, 13), (6, 11)],
    [(9, 18), (10, 20), (10, 22)],
    [(12, 23), (14, 22), (16, 23), (18, 22), forest_ford],
    [(6, 30), (10, 31), (13, 30), (15, 29)],
    [(15, 29), (17, 34), (19, 35)],
    [(6, 24), (3, 23), (2, 20), (3, 17), (5, 16)],
]
trails += [[mirror(p) for p in route] for route in trails]
woods = [
    ((3, 19), 2.5), ((9, 15), 2.4), ((8, 21), 2.5), ((12, 26), 3.0),
    ((16, 23), 3.4), ((18, 28), 3.0), ((24, 33), 2.3), ((16, 8), 3.0),
    ((24, 3), 3.0), ((31, 4), 2.5),
]
woods += [(mirror(p), radius) for p, radius in woods]

# Mountain spurs follow the rim, with smaller ridges between the trails.
ridges = [
    [(1, 15), (3, 15), (2, 18)],
    [(1, 27), (3, 28), (2, 32)],
    [(18, 1), (20, 3), (24, 2), (28, 1)],
    [(13, 17), (14, 18), (15, 19)],
    [(20, 27), (22, 28), (23, 30)],
]
ridges += [[mirror(p) for p in route] for route in ridges]

# Keep the deeper pools in the channel and leave clear shallows at each ford.
pools = [(4, 5), (12, 13), (16, 17)]
pools += [mirror(p) for p in pools]
river_bluffs = [(8, 11), (11, 12), (13, 16), (16, 20), (24, 24)]
river_bluffs += [mirror(p) for p in river_bluffs]

# Low terraces in the woods and upland meadows, clear of the main trails.
terraces = [
    [(13, 24), (15, 24), (17, 24), (18, 25)],
    [(8, 19), (9, 20), (9, 21)],
    [(17, 32), (19, 33), (20, 33)],
    [(27, 8), (29, 9), (31, 8)],
]
terraces += [[mirror(p) for p in route] for route in terraces]

terrain = {}
for y in range(SIZE + 2):
    for x in range(SIZE + 2):
        p = x, y
        if p in terrain:
            continue
        q = mirror(p)
        # Give each mirrored pair a stable terrain seed.
        rng = Random(x + 97 * y)
        noise = rng.random()
        d = min(route_dist(p, north), route_dist(p, south))
        r = route_dist(p, river)
        t = min(route_dist(p, route) for route in trails)
        b = min(distance(p, base), distance(p, mirror(base)))
        f = min(distance(p, fountain), distance(p, mirror(fountain)))
        ford = min(distance(p, ford_center), distance(q, ford_center))
        center = min(distance(p, forest_ford), distance(q, forest_ford))
        bluff = min(distance(p, anchor) for anchor in river_bluffs)
        ridge = min(route_dist(p, route) for route in ridges)
        terrace = min(route_dist(p, route) for route in terraces)
        wooded = any(distance(p, anchor) <= radius + noise - .5 for anchor, radius in woods)
        edge = min(x, y, SIZE + 1 - x, SIZE + 1 - y)
        if r <= 1.23:
            if ford <= 1.8 or center <= 1.65:
                tile = 'Wwf'
            elif r <= .85 and min(distance(p, pool) for pool in pools) <= 1.25:
                tile = 'Wo'
            elif r >= .82 and noise < .24:
                tile = 'Ww^Ewf' if (x + y) % 3 == 0 else 'Ww^Ewl'
            else:
                tile = 'Ww'
        elif f <= 2 or b <= 2.65:
            tile = 'Rrc'
        elif d <= 1.15:
            tile = 'Rr'
        elif t <= .54:
            tile = 'Ds' if r < 1.85 else 'Re'
        elif r < 1.85 and bluff < 1.35 and center > 3.1:
            tile = 'Gd^Qhux'
        elif r < 2.9 and bluff < 2.25 and center > 3.1:
            tile = 'Gg^Qhhf' if wooded or noise < .30 else 'Gg^Qhh'
        elif r < 1.85:
            tile = 'Ds' if noise < .72 else 'Gg'
        elif edge <= 1:
            tile = 'Mm^Xm' if noise < .83 or ridge < 1.3 else 'Mm'
        elif ridge < .8:
            tile = 'Mm^Xm' if edge < 3 else 'Mm'
        elif ridge < 1.7 or (edge == 2 and noise < .68):
            tile = 'Mm' if noise < .7 else 'Hh'
        elif ridge < 2.55 and noise < .58:
            tile = 'Hh'
        elif terrace < 1.0 + .5 * noise:
            tile = 'Gg^Qhhf' if wooded else 'Gs^Qhh'
        elif wooded:
            tile = 'Gg^Fds' if noise < .76 else 'Gs^Fms'
        else:
            tile = rng.choices(['Gg', 'Gs', 'Hh', 'Gg^Efm'], [19, 7, 4, 2])[0]
        terrain[p] = terrain[q] = tile

# Built features are placed in pairs so both teams have equivalent terrain.
features = {
    (2, 11): 'Xue', (2, 12): 'Xue', (1, 12): 'Xue', (2, 13): 'Hh',
    (13, 3): 'Qxe', (14, 2): 'Qxe', (13, 2): 'Qxe',
    (8, 31): 'Re', (12, 32): 'Gg^Efm',
    (10, 22): 'Re', (11, 22): 'Gs', (11, 23): 'Gs^Es',
    # The northeast field fence runs diagonally beside the trail.
    (31, 11): 'Gg^Eff', (32, 11): 'Gg^Eff', (33, 12): 'Gg^Eff',
    (11, 16): 'Gg^Fet', (10, 17): 'Gs^Ebn',
    (20, 30): 'Gs', (21, 31): 'Gs^Es', (22, 31): 'Gg^Fet',
    # The long lane passes a roadside camp, then a wooded rock spur.
    (13, 36): 'Rrc', (14, 36): 'Rrc', (15, 36): 'Rrc', (16, 36): 'Rrc',
    (14, 37): 'Gg^Ecf', (15, 37): 'Gs^Fet', (16, 38): 'Gg^Fds',
    (21, 37): 'Hh', (22, 38): 'Mm',
    (24, 36): 'Rrc', (25, 36): 'Rrc', (26, 36): 'Rrc',
    (23, 37): 'Gg^Qhhf', (24, 37): 'Gg^Qhhf', (25, 37): 'Gs^Qhh',
    (26, 37): 'Re', (27, 38): 'Gs^Ebn', (25, 38): 'Gg^Fds',
    (22, 34): 'Gg^Fet', (23, 34): 'Gg^Efm',
    # Loose stones and broken patches sit on top of the original cobbles.
    (6, 25): 'Rr^Es', (6, 19): 'Rr^Esd',
    (4, 16): 'Rr^Es', (12, 5): 'Rr^Es',
    (18, 36): 'Rr^Es', (22, 35): 'Rr^Esd',
    (26, 35): 'Rr^Es', (32, 34): 'Rr^Es',
    # Runoff pools at the mountain foot and washes out only the road's outer edge.
    (3, 9): 'Ww^Ewl', (3, 10): 'Ww', (4, 10): 'Ww',
    (3, 11): 'Ss', (4, 11): 'Ss', (5, 10): 'Ss',
    (5, 9): 'Ds', (5, 11): 'Rr^Dr',
    # Smaller washouts along the vertical road, mirrored northeast.
    (4, 27): 'Ww^Ewl', (4, 28): 'Ww', (4, 29): 'Ss',
    (5, 27): 'Ds', (5, 28): 'Rr^Dr',
    # A trail cuts through the central ridge, with stones and pines beside it.
    (19, 27): 'Re', (20, 27): 'Re', (21, 27): 'Re', (22, 27): 'Re',
    (23, 27): 'Re', (24, 27): 'Re', (25, 27): 'Re',
    (21, 26): 'Hh^Es', (22, 26): 'Gs^Efm', (23, 28): 'Hh^Fp', (20, 28): 'Hh', (24, 26): 'Gg^Es',
    (3, 18): 'Ww^Ewl', (3, 19): 'Ww', (4, 18): 'Ss', (4, 19): 'Rr^Dr',
}
for p, tile in features.items():
    terrain[p] = terrain[mirror(p)] = tile

# Neutral camp ground. Wolves den in leaf litter, goblins camp on trampled
# dirt with the only forest fire, and bats roost in a cave nook at the
# mountain foot. The gryphons nest on the ridge peaks.
camp_ground = {
    (11, 20): 'Gll^Fp', (12, 20): 'Gll', (13, 20): 'Gll', (14, 20): 'Gll',
    (11, 21): 'Gd', (12, 21): 'Gll', (13, 21): 'Gll', (14, 21): 'Gll^Fp',
    (13, 30): 'Re', (14, 30): 'Rd^Ecf', (15, 30): 'Rd', (13, 31): 'Rd', (14, 31): 'Rd',
    (15, 31): 'Rd', (16, 31): 'Re', (14, 32): 'Gd', (15, 32): 'Rd',
    (24, 30): 'Uh', (24, 31): 'Uu', (25, 31): 'Tb^Tf', (24, 32): 'Uh', (25, 32): 'Uu',
}
for p, tile in camp_ground.items():
    terrain[p] = terrain[mirror(p)] = tile
# lua/camps.lua reads these markers. The kind sets the creep type.
CAMPS = {
    'wolves': [(12, 20), (13, 20), (13, 21)],
    'goblins': [(14, 31), (15, 31), (15, 32)],
    'bats': [(24, 31), (25, 31), (25, 32)],
    'gryphons': [(22, 28), (24, 28)],
}

# Each base has a raised rear court. Bluff paving draws its raised edge. It is
# still flat road for movement. A cliff rim frames it. Each lane enters
# through a gate on the court edge, with its barracks just behind it. The lane
# road climbs a 3-hex ramp just outside the gate. A dirt track at the court
# corner leads to the jungle. The fountain sits in the corner. No cliff stands
# within its 2-hex radius.
CROWN, FOUNTAIN = (4, 37), (2, 39)

def in_map(p):
    return 1 <= p[0] <= SIZE and 1 <= p[1] <= SIZE

def hex_distance(a, b):
    def cube(p):
        q = p[0] - 1
        r = p[1] - 1 - (q - (q & 1)) // 2
        return q, r, -q - r
    return max(abs(i - j) for i, j in zip(cube(a), cube(b)))

FOUNTAIN_AREA = {(x, y) for x in range(1, 6) for y in range(36, SIZE + 1)
                 if hex_distance((x, y), FOUNTAIN) <= 2}
REAR_COURT = ({(x, y) for x in range(3, 10) for y in range(32, 39)} | {(10, y) for y in range(33, 38)}
              | {(x, 39) for x in range(5, 10)} | FOUNTAIN_AREA)
RAMPS = {(5, 31), (6, 31), (7, 31), (11, 34), (11, 35), (11, 36)}
JUNGLE_GATE = {(8, 31), (9, 31), (10, 31), (10, 32), (11, 33)}

def place(p, tile):
    terrain[p] = terrain[mirror(p)] = tile

def neighbors(p):
    x, y = p
    if x % 2 == 0:
        steps = [(0, -1), (0, 1), (-1, 0), (-1, 1), (1, 0), (1, 1)]
    else:
        steps = [(0, -1), (0, 1), (-1, -1), (-1, 0), (1, -1), (1, 0)]
    return [(x + dx, y + dy) for dx, dy in steps]

# The rim is every hex next to the court that is not an entrance.
RIM = {n for p in REAR_COURT for n in neighbors(p) if 1 <= n[0] <= SIZE and 1 <= n[1] <= SIZE} \
    - REAR_COURT - RAMPS - JUNGLE_GATE
for p in REAR_COURT:
    place(p, 'Rrc^Qhh')
for p in RAMPS:
    place(p, 'Rr')
for p in JUNGLE_GATE:
    place(p, 'Re')
for p in RIM:
    place(p, 'Mm^Xm')
# Dark flagstone walkways lead from each barracks to the Crownstone, pave the
# hexes around it and ring the fountain.
WALKWAYS = {(6, 34), (5, 35), (5, 36), (8, 36), (7, 37), (6, 36), (5, 37), (3, 37), (3, 38), (4, 38),
            (1, 38), (2, 37), (4, 39), (4, 40)}
for p in WALKWAYS:
    place(p, 'Urb^Qhh')
# Rock and pine frame the outer corner behind the court.
for p, tile in {(8, 40): 'Mm', (9, 40): 'Hh^Fp', (10, 39): 'Mm', (11, 39): 'Hh^Fp', (11, 38): 'Hh',
                (12, 38): 'Gg^Fp', (12, 37): 'Hh^Es', (2, 33): 'Hh^Fp', (1, 34): 'Mm', (2, 35): 'Hh',
                (1, 36): 'Mm', (6, 40): 'Hh^Fp', (7, 40): 'Mm'}.items():
    if p not in RIM:
        place(p, tile)

markers = [
    (CROWN, 'sw_crownstone', 'ne_crownstone', 'Rrc'),
    (FOUNTAIN, 'sw_fountain', 'ne_fountain', 'Rrc'),
    ((1, 39), 'sw_fountain_spire_a', 'ne_fountain_spire_a', 'Rrc'),
    ((2, 40), 'sw_fountain_spire_b', 'ne_fountain_spire_b', 'Rrc'),
    ((2, 38), '1', '2', 'Rrc'),
    ((3, 39), '3', '4', 'Rrc'),
    ((3, 40), '5', '6', 'Rrc'),
    # The two guards stand one hex apart, both next to the Crownstone and
    # toward the base. Their aura does not reach a gate or its ramp.
    ((4, 36), 'sw_north_base_tower', 'ne_south_base_tower', 'Rrc'),
    ((5, 38), 'sw_south_base_tower', 'ne_north_base_tower', 'Rrc'),
    # Each barracks stands just behind its gate, so the lane must break the gate first.
    ((6, 33), 'sw_north_barracks', 'ne_south_barracks', 'Rrc'),
    ((9, 36), 'sw_south_barracks', 'ne_north_barracks', 'Rrc'),
    ((6, 32), 'sw_north_gate', 'ne_south_gate', 'Rrc'),
    ((10, 35), 'sw_south_gate', 'ne_north_gate', 'Rrc'),
    # Each wave spawns in the court next to its barracks, on the gate side.
    ((7, 33), 'sw_north_wave', 'ne_south_wave', 'Rrc'),
    ((10, 36), 'sw_south_wave', 'ne_north_wave', 'Rrc'),
    ((4, 23), 'sw_north_inner_tower', 'ne_south_inner_tower', 'Rr'),
    ((6, 13), 'sw_north_outer_tower', 'ne_south_outer_tower', 'Rr'),
    ((19, 37), 'sw_south_inner_tower', 'ne_north_inner_tower', 'Rr'),
    ((28, 36), 'sw_south_outer_tower', 'ne_north_outer_tower', 'Gg'),
    (ford_center, 'north_bend', 'south_bend', 'Wwf'),
]
for p, name, opposite, tile in markers:
    if p in REAR_COURT:
        tile += '^Qhh'
    terrain[p] = f'{name} {tile}'
    terrain[mirror(p)] = f'{opposite} {tile}'
# The website marks the hero ford between the lanes.
terrain[forest_ford] = f'forest_ford {terrain[forest_ford]}'
for kind, hexes in CAMPS.items():
    for index, p in enumerate(hexes, 1):
        terrain[p] = f'camp_sw_{kind}_{index} {terrain[p]}'
        terrain[mirror(p)] = f'camp_ne_{kind}_{index} {terrain[mirror(p)]}'

# Northeast uses stock terrain with the same gameplay aliases: flat for
# grass and dirt, forest for bare winter trees. Keep roads and water intact.
# The scenario uses the same bank cutoff for the muted light.
for (x, y), tile in terrain.items():
    if x - y < 2:
        continue
    marker, sep, code = tile.rpartition(' ')
    base_code, overlay_sep, overlay = code.partition('^')
    base_code = {'Gg': 'Rb', 'Gs': 'Gll', 'Gd': 'Rb'}.get(base_code, base_code)
    overlay = {'Fds': 'Fdw', 'Fms': 'Fdw'}.get(overlay, overlay)
    terrain[x, y] = marker + sep + base_code + overlay_sep + overlay

output = Path(__file__).resolve().parents[1] / 'maps' / 'Crownstone_Pass.map'
output.parent.mkdir(exist_ok=True)
# Wesnoth map files include a one-hex border around the playable area.
lines = [', '.join(terrain[x, y] for x in range(SIZE + 2)) for y in range(SIZE + 2)]
output.write_text('\n'.join(lines) + '\n', encoding='utf-8', newline='\n')
