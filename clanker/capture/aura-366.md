# General, Shieldbearer, and aura feedback (#366)

> Historical record. The coverage matrix describes the catalogs at the time of this capture.

## Why the clips had no coverage

The handbook clips predated the aura UI in `4d5d677`. The General and Guard Aura drivers archived `cbe274a` and forced the Default theme. Leadership used the older `6e2599e` demo and a tight combat crop. A live Crownstone match uses `CP_Equipment`. Its reports drive the range overlay only while the player selects a visible allied source. Hovering over a source, selecting a recipient, and opening an attack forecast are not equivalent to selecting the source.

The equipment row now has a hex icon for selected-source coverage and a separate laurel for the displayed unit's actual modifiers from visible sources. The hex tooltip explains the colors and the difference between range and eligibility. Select the recipient and hover over the laurel to hold its details in the sidebar. Inspect Unit also shows these details. There is no permanent map badge on each recipient. The coverage does not follow a move cursor or a whiteboard destination.

## Coverage and recipient matrix

These are sustained combat auras. Gold is allied range, purple hostile range, and blue shared range. The center is never marked. A ring shows geometry, not recipient eligibility, the strongest source, a forecast, or a turn-start target.

| Source | Selected-source coverage | Laurel / Inspect Unit on an eligible recipient |
| --- | --- | --- |
| General | Gold, revised radius 1 to 5 with a purchased combat passive; 36 hexes for legacy Grand Rally, 18 at revised R2, 60 at R4, and 90 at R5 on a clear board | Leadership, Formation, and Good Fortune on allied heroes and creeps. No self benefit. Rally alone does not give a revised combat ring. |
| Shieldbearer | Six gold hexes with Guard Aura; four in the clipped test | Revised Guard Aura adds physical resistance in both combat roles. Legacy Guard shares the all-type resistance field with legacy Formation. Applies to adjacent allied heroes and creeps, not the source. |
| Vanguard | Six gold hexes with revised Intercept; no legacy Intercept | Allied hero and creep: Intercept. Enemy creep: no badge. |
| Frostcaller | Revised R5 Winter Dread with Rime Armor: six blue plus 30 purple. Revised R4: six blue. Legacy R4 with Sanctuary: six blue plus 12 purple. | Revised allied hero and creep: Rime Armor. Legacy: Frost Ward. Enemy creep: Winter Dread. |
| Lightkeeper | Revised R5 Blinding Light with Beacon: six blue plus 30 purple. Legacy R4 with Sanctuary: six blue plus 12 purple. | Revised allied hero: Beacon. Revised allied creep: no badge from Beacon. Legacy allied hero and creep: Sanctuary. Enemy creep: Blinding Light. |

Grand Rally temporary HP and Reserve Orders are turn-start effects. Reserve Orders has no combat ring, so its original clip stays. Healing, marks, structure previews, and other heroes' effect art did not change.

## Handbook takes

The replacement videos use the match theme and retain the full 1280 x 800 frame. They show native selection, movement, sidebar, and forecasts; they do not execute the forecasted attacks. The fixture buys ranks through progression. Each proof changes one source position or tests the same witnesses at a different rank.

| Clip stem | Evidence |
| --- | --- |
| `leadership` | The Shieldbearer stays put. The General takes one step to bring it into range. `10 x 2` becomes `12 x 2`, both at 60%. |
| `formation-rank-4` | The General moves adjacent. On the next opposing turn, the cold forecast drops from `11 x 2` to `9 x 2`. |
| `good-fortune-rank-4` | The General moves adjacent. The forecast remains `8 x 3`; hit chance rises from 60% to 80%. |
| `grand-rally-rank-4` and `grand-rally-rank-5` | Selection shows the two ranges. The distance-five witness gets `12 x 2` and 2 temporary HP only at R5. The distance-six witness remains at `10 x 2` and gains no temporary HP. |
| `shieldbearer-guard-aura-rank-4` | The Shieldbearer moves from two hexes away to adjacent. An allied Vanguard's laurel shows +20 pp physical resistance. The enemy spear forecast drops from `8 x 3` to `6 x 3`, both at 60%. The reply stays `8 x 3`. |

Check `02-aura-recipient.jpg` for selected coverage with the recipient's sidebar, `02-aura-tooltip.jpg` for the pinned recipient's laurel, and `03-inside.jpg` for the stock forecast. For Grand Rally, compare `01-five-before.jpg` with `01-six-before.jpg`, the forecast screenshots, and the final HP screenshots. Every take writes `wesnoth.log` and `capture-inputs.txt`.

## Reproduce

Run in the worktree root on Wesnoth 1.18.8 with Xvfb, xdotool, ImageMagick, and FFmpeg with x11grab, H.264, VP9, and WebP support. Use a new output directory.

```fish
set run (mktemp -d)
set ff (command -s ffmpeg) # Set this to the x11grab-enabled build if needed.
nix develop --command python3 scripts/smoke_test.py
python3 -B clanker/capture/aura-340.py $run/gui
for stem in leadership formation-rank-4 good-fortune-rank-4 grand-rally-rank-4 grand-rally-rank-5 shieldbearer-guard-aura-rank-4
    python3 -B clanker/capture/general-327.py $run/$stem --case $stem --revision bdcc728 --ffmpeg $ff; or exit 1
end
```

The fixture checks the actual view before Wesnoth lays out reports over planned moves. Fog and shroud clip the overlay per hex. A hidden, fogged, shrouded, or removed source has no range. Enemy selection and hotseat handoff leave no stale range. The pixel comparison changes 21,437 map pixels for clear Shieldbearer coverage and 14,456 with two clipped hexes; the two clipped centers and the source center stay unchanged. The native combat forecast can still reflect hidden modifiers. The legend, recipient badge, and Inspect Unit do not show hidden sources.

Wesnoth 1.18.8 passed 71 GUI report checks and 19 map-pixel comparisons, with no Lua errors. The match smoke test passed, including combat forecast and aura rule checks. FFmpeg decoded all 18 published files. Chromium opened the handbook offline at 320 and 1440 pixels with handbook scripts disabled at load. All six cards fit, and both video formats and each poster loaded at 1280 x 800. The code commit changes only viewer-local reports. The clips and proof fixtures do not change match rules.
