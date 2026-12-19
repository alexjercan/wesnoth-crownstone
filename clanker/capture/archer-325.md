# Archer capture proofs (#325)

These clips cover the four Archer R4 rows in the [proof plan](proof-plan-324.md), in the listed order. Chain Arrow is not part of this batch.

| Media stem in `clanker/media/` | Caption | Engine evidence |
| --- | --- | --- |
| `archer-steady-aim-rank-4` | The first bow hit deals 8 damage. The next deals 9. A miss resets the next hit to 8. | At 60% native hit chance, the bow hits, hits, misses, then hits. The Orcish Warrior has no ranged reply. Its HP reads 58, 50, 41, 41, then 33. The first strike is the baseline. Chain Arrow is R0. |
| `archer-woodcraft-rank-4` | The Archer is visible in forest at R3. At R4, Ambush hides it until the enemy scout moves adjacent. | On active local side 2, the forest at (16,24) is in vision. At distance two, the R3 Archer is visible and the R4 Archer is hidden. In the R4 take the Vanguard moves from (16,22) to (16,23). The Archer becomes visible at distance one and the scout has 0 moves and 1 attack left. |
| `archer-aimed-shot-rank-4` | The opening bow chance rises from 50% to 90%. The ranged reply stays at 50%. | The Archer stands on grass at (16,24). The Pyromancer stands on hills at (16,23). R0 and R4 each show both roles in the stock attack dialog. The bow stays at 8 damage and 3 strikes in both roles. |
| `archer-quiet-draw-rank-4` | The Archer's forest reply rises from 8 to 12 damage per strike. The opening bow stays at 8. | The Pyromancer attacks from grass at (16,23) into the forest at (16,24). The R0 and R4 dialogs show 8x3 and 12x3 for the bow reply at 60%. After End Turn, the Archer opens from the same forest at 8x3 and 60% in both takes. |

## Reproduction

Run from the repository root in Fish. Use Wesnoth 1.18.8, Xvfb, xdotool and FFmpeg with `x11grab`, H.264, VP9 and WebP support.

```fish
set ff /nix/store/dk9609vd2g1nxq1sbyyc85723zvgbslk-ffmpeg-full-9.0.2-bin/bin/ffmpeg
set run (mktemp -d /tmp/cp325-archer.XXXXXX)
python3 -B clanker/capture/archer-325.py --ffmpeg $ff $run
set repeat (mktemp -d /tmp/cp325-archer-repeat.XXXXXX)
python3 -B clanker/capture/archer-325.py --no-encode --ffmpeg $ff $repeat
```

Each take stages gameplay from `cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e` in a fresh private profile and Xvfb display. The stages use the native grid, local human sides 1 and 2, fixed dusk, and no match units, drafts or waves. The match combat, movement and refresh events remain in place. The fixture buys ranks through progression. Controls match the attack hexes, weapons and HP, with no healing between compared states. Actual GUI inputs open the forecasts, switch active sides, move the scout and fire the bow.

Steady Aim uses a stock deterministic start save with seed 1. The fixture adds one bow strike so the whole sequence fits in one combat, but changes neither weapon damage nor hit chance. Brief pauses refresh the native HP readout between strikes. No forecast forces a hit chance. The Woodcraft test recalculates native vision and never lifts fog for the scout. Aimed Shot and Quiet Draw compare forecasts; they do not resolve those attacks.

Two complete runs on fresh boards produced the same engine evidence and one `ARCHER PASS` per take (seven takes per run). FFmpeg decoded all 12 output files in full with `-xerror`. Frame review confirmed the Steady Aim strikes and damage numbers, the opposing sight and adjacency reveal for Woodcraft, and all eight native forecast dialogs. The WebP posters show native R4 frames. The MP4 and WebM files encode the same silent footage.
