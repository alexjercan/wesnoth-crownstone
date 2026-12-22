# Crownstone Pass map

The map is 40 x 40 playable hexes and uses stock Wesnoth terrain. The bases sit in opposite corners. The paved side lanes cross a diagonal river at the northwest and southeast fords. A separate forest footpath crosses a third ford near the center. Creeps do not use that shortcut.

Each corner holds an enchanted fountain flanked by two decorative spires. The mint outline marks the healing and shop area, which contains all three player starts.

## Base layout

Each base has four tower lines per lane: the outer tower, the inner tower, the barracks gate, and the two Crownstone guards. The guards are shared by both lanes.

- Each lane keeps its narrow road, with the roadside washouts, camp and stones, up to the base. The wave spawns on the road.
- The raised rear court holds the gates, both barracks, the two guards, the Crownstone and the fountain. Bluff paving draws its raised edge, but for movement and defense it is normal flat road. An impassable cliff rim frames it.
- East of the fountain pocket, the court reaches down to row 39 at (6-9, 39), so each guard has at least 3 open hexes around it.
- Each barracks stands on the court edge, with its gate beside it. A 3-hex paved ramp climbs from the lane road to the gate. The gate radius covers the barracks and the open hexes around it.
- The two guards stand one hex apart, both next to the Crownstone, deep in the corner. Their aura reaches no gate, no barracks and no hex around a barracks.
- The fountain, the spires and the three player starts sit in a pocket in the corner. Cliffs close the pocket. It opens onto one exit hex, next to the Crownstone.
- A 3-hex dirt track at the northeast corner of the court leads from the jungle clearing into the court.
- A dirt trail crosses the central ridge at (19-25, 27), mirrored at (16-22, 14).

| Southwest site | North lane | South lane |
| --- | --- | --- |
| Outer tower | (6, 13) | (28, 36) |
| Inner tower | (7, 20) | (22, 36) |
| Barracks gate | (6, 32) | (10, 35) |
| Barracks | (7, 32) | (10, 34) |
| Wave start | (6, 26) | (16, 35) |
| Guard | (5, 37) | (6, 38) |
| Ramp | (5-7, 31) | (11, 34-36) |

The jungle track is at (10, 31), (10, 32) and (11, 33). The Crownstone is at (5, 38), the fountain at (2, 39) and the pocket exit at (4, 37). The northeast base mirrors each site at (41 - x, 41 - y) and swaps the lane names.

Southwest has green fields and leafy woods. Northeast has dark dirt, bare trees, cooler light, violet fountain stone, and dark lighthouses with green lanterns. The two sides keep mirrored terrain costs, defense, and vision. Northeast mountain ridges have a darker slate tint. This keeps both regular and impassable mountain terrain intact. The lighting does not change the combat modifier.

The river is mostly shallow, with deep pools and open banks. Mountain ridges frame the map. Wooded bluffs, terraced meadows, and camps break up the trails. Runoff pools and marshes wash out parts of the road edges, but each lane has a continuous strip of intact cobbles. There are no capturable villages.

## Edit or regenerate

Open the map in the Wesnoth editor:

```fish
nix develop --command wesnoth --editor maps/Crownstone_Pass.map
```

Edit [`scripts/generate_map.py`](../scripts/generate_map.py) to make lasting terrain or placement changes. Regenerate from the repository root:

```fish
nix develop --command python3 scripts/generate_map.py
```

The script overwrites [`maps/Crownstone_Pass.map`](../maps/Crownstone_Pass.map). It uses the Python standard library and fixed seeds. Keep the script and the generated map in sync.

Check the base geometry after a change. The check also fails if the map is not in sync with the script. Then it plays short engine matches through both lanes, see [Verification](conventions.md#verification). Add `--geometry-only` to skip the matches:

```fish
nix develop --command python3 scripts/test_pass_map.py
```

## Placement markers

The editor's Starting Positions tool shows the map's named locations. These are scenario hooks, not visible labels in a match. Keep the IDs stable when moving a marker.

| Site | Location IDs |
| --- | --- |
| Southwest and northeast starts | `1`, `3`, `5` and `2`, `4`, `6` |
| Crownstones | `sw_crownstone`, `ne_crownstone` |
| Fountains | `sw_fountain`, `ne_fountain` |
| Fountain spires | `<base>_fountain_spire_a`, `<base>_fountain_spire_b` |
| Barracks, barracks gates and wave starts | `<base>_<lane>_barracks`, `<base>_<lane>_gate`, `<base>_<lane>_wave` |
| Towers and guards | `<base>_<lane>_outer_tower`, `<base>_<lane>_inner_tower`, `<base>_<lane>_base_tower` |
| Lane bends | `north_bend`, `south_bend` |

`<base>` is `sw` or `ne`. `<lane>` is `north` or `south`.
