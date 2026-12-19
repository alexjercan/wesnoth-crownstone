# Aftershock ranks 1-5 (#303)

Use Wesnoth 1.18.8, Xvfb, Git, tar, Python 3, and an FFmpeg build with `x11grab`, `libx264`, `libvpx-vp9`, and `libwebp`. From the repository root in Fish:

```fish
set ff ffmpeg # Use the full path if the default lacks x11grab.
set run (mktemp -d /tmp/crownstone-aftershock.XXXXXX)
for rank in 1 2 3 4 5
    python3 -B clanker/capture/aftershock.py --rank $rank --ffmpeg $ff $run/$rank; or break
end
```

The recorder stages fixed-art revision `6e2599e5e33c34eb782b2342726da71e361a2a19` from Git, enables the native grid, and loads `aftershock.lua` only in its private Wesnoth profile. Each log must reach `ABILITY DEMO shieldbearer PASS`. The runner encodes and decodes each `aftershock-rank-N.mp4`, `aftershock-rank-N.webm`, and `aftershock-rank-N.webp` in the output directory. Review the crop and copy only these files into `clanker/media/`. The published `aftershock.*` files remain unchanged.

## Board and verification

All ranks use the same positions and one guaranteed mace strike. The fixture buys the ranks with real XP. For Earthshatter, four Guard Aura and two Heavy Footing purchases unlock rank 5 without adding offensive damage. No Shock ranks are bought. The direct target's HP drops from 23 to 13 every time. Each wave witness starts at 28 HP. A creep adjacent to both sources, one adjacent only to the target, and one adjacent only to the Shieldbearer all take the same single wave hit. The two distant creeps on the right test rings 2 and 3 measured from the closer source.

| Rank | HP lost by each ring 1 creep | HP lost in ring 2 | HP lost in ring 3 |
| --- | ---: | ---: | ---: |
| 1 | 3 | 0 | 0 |
| 2 | 5 | 0 | 0 |
| 3 | 5 | 3 | 0 |
| 4 | 5 | 3 | 1 |
| 5 (Earthshatter) | 10 | 5 | 3 |

Both video formats use the same 598 x 606 crop and play at 80% speed. The posters show the first frame. Review the grid and all six health bars before and after the strike, and the native damage labels as they rise.

## Captions for integration

- Rank 1: Each ring 1 creep takes 3 damage. Rings 2 and 3 are unchanged.
- Rank 2: Each ring 1 creep takes 5 damage. Rings 2 and 3 are unchanged.
- Rank 3: Ring 1 takes 5 damage per creep. Ring 2 takes 3 damage. Ring 3 is unchanged.
- Rank 4: Rings 1, 2, and 3 take 5, 3, and 1 damage per creep.
- Rank 5 (Earthshatter): Rings 1, 2, and 3 take 10, 5, and 3 damage per creep.
