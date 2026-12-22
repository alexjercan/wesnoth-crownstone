# Crownstone Pass map

The map is 40 x 40 playable hexes and uses stock Wesnoth terrain. The bases sit in opposite corners. The paved side lanes cross a diagonal river at the northwest and southeast fords. A separate forest footpath crosses a third ford near the center. Creeps do not use that shortcut.

Each corner holds an enchanted fountain flanked by two decorative spires. The mint outline marks the healing and shop area, which contains all three player starts.

## Base layout

Each base has four tower lines per lane: the outer tower, the inner tower, the barracks gate, and the two Crownstone guards. The guards are shared by both lanes.

- Each lane keeps its narrow road, with the roadside washouts, camp and stones, up to the base.
- The raised rear court holds the gates, both barracks, the two guards, the Crownstone and the fountain. Bluff paving draws its raised edge, but for movement and defense it is normal flat road. An impassable cliff rim frames it.
- Each lane enters through a gate on the court edge. A 3-hex paved ramp climbs from the lane road to the gate, and the barracks stands just behind the gate. Each wave spawns in the court next to its barracks, on the gate side, and walks down the ramp. The gate radius covers the barracks and the open hexes around it.
- Dark flagstone walkways lead from each barracks to the Crownstone, pave the hexes around it and ring the fountain.
- Animated braziers stand by the gates and the Crownstone, and animated team flags stand on the court corners. A market stall with crates, a chest, a barrel and a signpost stands by the west wall. Each barracks has supplies: an anvil and a crate, or straw bales, grain and a barrel. A well stands in the middle. These are map items and do not block movement.
- The two guards stand one hex apart, both next to the Crownstone, deep in the corner. Their aura reaches no gate and no ramp.
- The fountain stands in the corner, with no cliff in its 2-hex radius. The spires stand behind it, and the three player starts stand next to it on the side that faces the base.
- A 5-hex dirt track at the north corner of the court leads from the jungle clearing into the court.
- A dirt trail crosses the central ridge at (19-25, 27), mirrored at (16-22, 14).

| Southwest site | North lane | South lane |
| --- | --- | --- |
| Outer tower | (6, 13) | (28, 36) |
| Inner tower | (4, 23) | (19, 37) |
| Barracks gate | (6, 32) | (10, 35) |
| Barracks | (6, 33) | (9, 36) |
| Wave start | (7, 33) | (10, 36) |
| Guard | (4, 36) | (5, 38) |
| Ramp | (5-7, 31) | (11, 34-36) |

The jungle track is at (8-10, 31), (10, 32) and (11, 33). The Crownstone is at (4, 37), between the guards. The fountain is at (2, 39), the spires at (1, 39) and (2, 40), and the player starts at (2, 38), (3, 39) and (3, 40). The guard aura reaches some hexes behind each barracks, but not the gates or the ramps. The northeast base mirrors each site at (41 - x, 41 - y) and swaps the lane names.

Southwest has green fields and leafy woods. Northeast has dark dirt, bare trees, cooler light, violet fountain stone, and dark lighthouses with green lanterns. The two sides keep mirrored terrain costs, defense, and vision. Northeast mountain ridges have a darker slate tint. This keeps both regular and impassable mountain terrain intact. The lighting does not change the combat modifier.

The river is mostly shallow, with deep pools and open banks. Mountain ridges frame the map. Wooded bluffs, terraced meadows, and camps break up the trails. Runoff pools and marshes wash out parts of the road edges, but each lane has a continuous strip of intact cobbles. There are no capturable villages.

## Neutral camps

`scripts/generate_map.py` marks each camp hex with a `camp_<team>_<kind>_<n>` special location. `lua/camps.lua` reads these markers, so a map without them has no camps.

| Camp | Southwest hexes | Northeast hexes | Ground |
|---|---|---|---|
| Wolves | (12,20), (13,20), (13,21) | (29,21), (28,21), (28,20) | Leaf litter with pines, bones, and a rock |
| Goblins | (14,31), (15,31), (15,32) | (27,10), (26,10), (26,9) | Dry dirt, a campfire at (14,30), a ruined tent, and trash |
| Bats | (24,31), (25,31), (25,32) | (17,10), (16,10), (16,9) | Cave floor and cave hills at the mountain foot |
| Gryphons | (22,28), (24,28) | (19,13), (17,13) | Ridge peaks with two nests. The row 27 trail stays open |

The goblin fire is the only campfire in the forest. The lane-side fires at (14,37) and (27,4) stay. No tower aura reaches a camp.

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

After a terrain change, render the website map views again. The script needs Xvfb and ImageMagick on PATH. It draws the map with Wesnoth in a private Xvfb display and writes WebP views and `views.json` to `web/src/site/content/pass-map/`. The five views (battlefield, each forest bank, each base) have the aspect ratio of the full map, so they show at the same size on the page. The crops frame the camp and base markers. The website build fails while the images do not match the map terrain. The site places the markers from the map file, so a small marker move does not need a new render. Render again when a camp or base marker moves near the edge of its view:

```fish
nix develop --command python3 scripts/render_pass_map.py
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
| Hero ford between the lanes, for the website map | `forest_ford` |

`<base>` is `sw` or `ne`. `<lane>` is `north` or `south`.
