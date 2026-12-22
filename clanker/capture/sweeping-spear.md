# Sweeping Spear rank captures (#306)

Each clip shows the same Vanguard and the same seven enemy creeps in Wesnoth 1.18.8. The Vanguard stands in the red ring. The spear hits the archer to the north. The two front flanks show the increasing cleave. All three creeps behind the Vanguard show the extra rank-5 hits. The offset creep two hexes away stays in view as a range control.

## Offline assets and captions

Use `media/sweeping-spear-rank-N.mp4` (H.264), `media/sweeping-spear-rank-N.webm` (VP9), and `media/sweeping-spear-rank-N.webp` (poster) in `clanker/media/`, and list them in `web/src/site/content/skills.ts`. The files are 448 x 624. The clips are silent and last about seven seconds. Title each clip `Sweeping Spear rank N`; rank 5 is Whirlwind.

| Rank | Visible caption |
| --- | --- |
| 1 | The spear hits the primary target for 8 HP. The 25% cleave hits each front flank for 2 HP. |
| 2 | The spear hits the primary target for 8 HP. The 40% cleave hits each front flank for 3 HP. |
| 3 | The spear hits the primary target for 8 HP. The 60% cleave hits each front flank for 5 HP. |
| 4 | The spear hits the primary target for 8 HP. The 80% cleave hits each front flank for 6 HP. |
| 5 | Whirlwind keeps the 8 HP primary hit and the 6 HP hit on each front flank. It also hits each of the other three adjacent creeps for 4 HP (50%). |

## Record and check

Run from the repository root in Fish. Use Git, tar, Python 3, Wesnoth 1.18.8, Xvfb, and an FFmpeg build with `x11grab`, `libx264`, `libvpx-vp9`, and `libwebp`:

```fish
set run (mktemp -d /tmp/crownstone-sweep.XXXXXX)
set ff ffmpeg # Use the full binary path if the default lacks x11grab.
python3 clanker/capture/sweeping-spear.py --ffmpeg $ff $run
```

Use `--rank N` to record just one case. The runner archives the add-on from fixed-art commit `6e2599e5e33c34eb782b2342726da71e361a2a19`. It stages the event and enables the native grid only in disposable capture profiles. Each capture has its own Xvfb display, user data, configuration, and cache. Check `$run/rank-N/capture-inputs.txt`, `$run/rank-N/wesnoth.log`, and `$run/rank-N/capture.mp4`. The finished clips and posters are in `$run/media/`.

The fixture buys the real ability ranks with XP and checks the Pikeman sprite. It buys four Iron Constitution and two Anchor Stance ranks to unlock rank 5 without adding an offensive bonus. It forces one spear hit and uses a ranged-only primary target so there is no retaliation. The fixture does not change weapon damage, target HP, resistance, sprites, or animation. The native combat command runs the original attack, cleave, effects, and floating damage labels. The encoder crops the recording and presents 30 captured frames per second at 20 fps for readability. It does not add visual effects.

| Rank | Primary HP | Each front flank HP | Each other adjacent creep HP | Two-hex creep HP |
| --- | ---: | ---: | ---: | ---: |
| 1 | 23 to 15 | 28 to 26 | 28 to 28 | 28 to 28 |
| 2 | 23 to 15 | 28 to 25 | 28 to 28 | 28 to 28 |
| 3 | 23 to 15 | 28 to 23 | 28 to 28 | 28 to 28 |
| 4 | 23 to 15 | 28 to 22 | 28 to 28 | 28 to 28 |
| 5 | 23 to 15 | 28 to 22 | 28 to 24 | 28 to 28 |

All five logged `ABILITY DEMO sweeping-spear PASS` after exact HP checks on all seven creeps and an unchanged Vanguard HP check. Both video formats decoded end to end and all five posters decoded. Frame review showed the grid, matching Pikeman ready pose, thrust and recovery, the direct `8`, and separate cleave labels at each rank. Only rank 5 showed the three rear `-4` labels. The offset two-hex creep never flashed or lost HP.
