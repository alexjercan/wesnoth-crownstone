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
    (10, 22): 'Re', (11, 22): 'Gs^Ecf', (11, 23): 'Gs^Es',
    # Keep the short trail-camp fence and its mirror.
    (12, 21): 'Gg^Eff', (13, 21): 'Gg^Eff',
    # The northeast field fence runs diagonally beside the trail.
    (31, 11): 'Gg^Eff', (32, 11): 'Gg^Eff', (33, 12): 'Gg^Eff',
    (11, 16): 'Gg^Fet', (10, 17): 'Gs^Ebn',
    (20, 30): 'Gs^Ecf', (21, 31): 'Gs^Es', (22, 31): 'Gg^Fet',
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
    (3, 18): 'Ww^Ewl', (3, 19): 'Ww', (4, 18): 'Ss', (4, 19): 'Rr^Dr',
}
for p, tile in features.items():
    terrain[p] = terrain[mirror(p)] = tile

# Each base has a raised rear court. Bluff paving draws its raised edge. It is
# still flat road for movement. A cliff rim frames it. Each lane road climbs a
# 3-hex ramp into it, and a dirt track at the corner leads to the jungle.
REAR_COURT = {(x, y) for x in range(3, 10) for y in range(33, 39)} | {(2, 37), (3, 39), (4, 39), (5, 39)}
RAMPS = {(5, 32), (6, 32), (7, 32), (10, 34), (10, 35), (10, 36)}
JUNGLE_GATE = {(9, 32), (10, 32), (10, 33)}
RIM = {(2, 32), (3, 32), (4, 32), (8, 32), (10, 37), (10, 38), (10, 39), (10, 40)}

def place(p, tile):
    terrain[p] = terrain[mirror(p)] = tile

for p in REAR_COURT:
    place(p, 'Rrc^Qhh')
for p in RAMPS:
    place(p, 'Rr')
for p in JUNGLE_GATE:
    place(p, 'Re')
for p in RIM:
    place(p, 'Mm^Xm')

markers = [
    (base, 'sw_crownstone', 'ne_crownstone', 'Rrc'),
    (fountain, 'sw_fountain', 'ne_fountain', 'Rrc'),
    ((3, 36), 'sw_fountain_spire_a', 'ne_fountain_spire_a', 'Rrc'),
    ((5, 37), 'sw_fountain_spire_b', 'ne_fountain_spire_b', 'Rrc'),
    ((3, 38), '1', '2', 'Rrc'),
    ((4, 38), '3', '4', 'Rrc'),
    ((5, 38), '5', '6', 'Rrc'),
    # The south guard stands deep in the court. No guard aura reaches the hexes
    # around a barracks.
    ((5, 34), 'sw_north_base_tower', 'ne_south_base_tower', 'Rrc'),
    ((7, 37), 'sw_south_base_tower', 'ne_north_base_tower', 'Rrc'),
    ((7, 30), 'sw_north_barracks', 'ne_south_barracks', 'Rrc'),
    ((12, 35), 'sw_south_barracks', 'ne_north_barracks', 'Rrc'),
    ((7, 28), 'sw_north_gate', 'ne_south_gate', 'Rrc'),
    ((14, 35), 'sw_south_gate', 'ne_north_gate', 'Rrc'),
    ((6, 26), 'sw_north_wave', 'ne_south_wave', 'Rr'),
    ((16, 35), 'sw_south_wave', 'ne_north_wave', 'Rr'),
    ((7, 20), 'sw_north_inner_tower', 'ne_south_inner_tower', 'Gg'),
    ((6, 13), 'sw_north_outer_tower', 'ne_south_outer_tower', 'Rr'),
    ((22, 36), 'sw_south_inner_tower', 'ne_north_inner_tower', 'Rr'),
    ((28, 36), 'sw_south_outer_tower', 'ne_north_outer_tower', 'Gg'),
    (ford_center, 'north_bend', 'south_bend', 'Wwf'),
]
for p, name, opposite, tile in markers:
    if p in REAR_COURT:
        tile += '^Qhh'
    terrain[p] = f'{name} {tile}'
    terrain[mirror(p)] = f'{opposite} {tile}'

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
