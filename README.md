# Crownstone Pass

A 40 x 40 Wesnoth map for a two-lane MOBA prototype. It uses only core Wesnoth terrain.

```fish
nix develop --command wesnoth --editor maps/Crownstone_Pass.map
```

The southwest base uses starts 1, 3, and 5. The northeast base uses starts 2, 4, and 6. These are map positions only; a future scenario will handle which slots are occupied.

A mostly shallow diagonal river divides the map. The two paved side lanes cross at fords near the northwest and southeast bends. A third ford links footpaths in the two central forests. It is a shortcut for heroes, not a paved lane or a creep route. Deep pools break up the channel, but open banks still give units access to the shallows away from the fords.

Each side lane has an outer tower near the ford and an inner tower set back toward its team's base. The roads keep a consistent cobbled surface, with scattered loose stones and worn patches. Near each side ford, mountain runoff pools into a small marsh and washes out one road edge. Smaller washouts dot the eastern and western approaches. Intact cobbles skirt each washout.

Mountain ridges frame the map. Raised terraces break up the forests and meadows, and wooded bluffs overlook stretches of the river without sealing off the banks. Fields, windmills, braziers, campsites, and flowering water lilies mark points along the trails and banks. There are no capturable villages.

## Regenerate the map

Edit `scripts/generate_map.py`, then run this from the repository root:

```fish
nix develop --command python3 scripts/generate_map.py
```

This overwrites `maps/Crownstone_Pass.map`. The generator uses only the Python standard library and fixed seeds. Keep both the generator and the resulting map when you change the layout.

## Scenario hooks

The map editor's Starting Positions tool shows the named locations. The scenario can use these IDs without hard-coding coordinates:

| Site | Location IDs |
| --- | --- |
| Team strongholds (Crownstones) | `sw_crownstone`, `ne_crownstone` |
| Shops (brazier markers) | `sw_shop`, `ne_shop` |
| Barracks and wave starts | `<base>_<lane>_barracks`, `<base>_<lane>_wave` |
| Tower sites | `<base>_<lane>_inner_tower`, `<base>_<lane>_outer_tower` |
| Lane waypoints | `north_bend`, `south_bend` |

`<base>` is `sw` or `ne`. `<lane>` is `north` or `south`. A future wave can start at its team's wave marker, head for its lane's bend, then continue toward the opposing barracks on that lane.

This is the map only. Structures and shops are markers, not units or menus. The multiplayer scenario, hero era, creep behavior, and win conditions are not implemented yet.
