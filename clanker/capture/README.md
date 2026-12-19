# In-engine ability captures

Use Wesnoth 1.18.8, Python 3, Xvfb, Git, tar, and an FFmpeg build with `x11grab`, `libx264`, `libvpx-vp9`, and `libwebp`. Run from the repository root in Fish:

```fish
set rank 1 # 1, 4, or 5
set run (mktemp -d /tmp/crownstone-fan.XXXXXX)
set ff ffmpeg # Set this to the full binary path if the default lacks x11grab.
python3 clanker/capture/javelin-fan.py --rank $rank --ffmpeg $ff $run
```

The driver archives the committed add-on inputs at `686426205ae3e072ca5620748ef1642b3ecac02b`. It does not read gameplay from the working tree. It copies the capture Lua into a separate profile on a private display and inserts events only in the staged scenario. `capture-inputs.txt` records the revision and case. The Wesnoth log must reach `JAVELIN FAN PASS` after the HP assertions.

## Javelin Fan

All ranks use the same grass stage, facing, and five Northeast Skeleton lane creeps from the rank-4 reference (`8ebc85d`). The fixture buys the Fan ranks through progression. For rank 5, four Kite and two Set Javelin purchases unlock the capstone without changing initiated damage or hit chance. The fixture isolates one guaranteed strike. Weapon damage, target HP and resistance, and the animations are not modified. The creeps have no ranged retaliation.

| Fan rank | Primary | Each front flank | Rear | Forward-right, two hexes away |
| --- | ---: | ---: | ---: | ---: |
| 1 | 28 to 18 | 28 to 25 | 28 to 28 | 28 to 28 |
| 4 | 28 to 18 | 28 to 18 | 28 to 28 | 28 to 28 |
| 5 | 28 to 18 | 28 to 18 | 28 to 28 | 28 to 23 |

Only one of the five forward ring-two hexes is occupied in this comparison. The full arc and all facings are covered by the native combat regressions in `tests/combat_forecast.lua`.

Review `$run/capture.mp4`. Crop to the same board area for each rank. Make the poster from the first frame and provide silent H.264 and VP9 sources:

```fish
set clip $run/javelin-fan-rank-$rank
$ff -ss 0.6 -i $run/capture.mp4 -vf crop=488:646:360:30 \
    -an -c:v libvpx-vp9 -b:v 0 -crf 27 -row-mt 1 $clip.webm
$ff -i $clip.webm -frames:v 1 -c:v libwebp -quality 76 $clip.webp
$ff -i $clip.webm -an -c:v libx264 -crf 24 -pix_fmt yuv420p -movflags +faststart $clip.mp4
```

Check the crop for all five health bars and each damage label. The published rank-4 WebM and poster are the original reference; its MP4 is a transcode. Keep `game-design.html` and `media/` together for offline use. The visible captions describe each clip without playback.
