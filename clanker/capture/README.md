# Javelin Fan rank 4 capture

Use Wesnoth 1.18.8, Python 3, Xvfb, and an FFmpeg build with `x11grab`, `libx264`, `libvpx-vp9`, and `libwebp`. Run from the repository root in Fish:

```fish
set run (mktemp -d /tmp/crownstone-fan.XXXXXX)
python3 clanker/capture/javelin-fan.py $run
```

If the default FFmpeg lacks `x11grab`, pass `--ffmpeg /path/to/ffmpeg` to the driver. Use the same build for export.

The driver makes a separate game profile and display. It copies `Crownstone_Pass.cfg` into that profile and adds two events to the copy only. The first sets `cp_hero_rework=yes` at prestart. The second runs the capture on side 1, turn 2. The public scenario does not load the fixture.

The fixture clears a grass stage, initializes the rework Javelineer, and buys Javelin Fan four times with 52 XP. It sets one guaranteed javelin strike to show one fan clearly. It does not change weapon damage, target HP or resistances, or the live animations. It runs one native synced attack north. The five enemies are Northeast Skeleton lane creeps with no pierce resistance and no ranged retaliation. The primary target and both front flanks go from 28 to 18 HP. The rear target and the target two hexes forward-right stay at 28 HP. The driver requires `JAVELIN FAN PASS` in `$run/wesnoth.log` after these HP checks.

Review `$run/capture.mp4`. Export only the board area and make the poster from the first frame:

```fish
ffmpeg -ss 0.6 -i $run/capture.mp4 -vf crop=488:646:360:30 \
    -an -c:v libvpx-vp9 -b:v 0 -crf 27 -row-mt 1 $run/javelin-fan-rank-4.webm
ffmpeg -i $run/javelin-fan-rank-4.webm -frames:v 1 \
    -c:v libwebp -quality 76 $run/javelin-fan-rank-4.webp
```

Check the crop for all five health bars and the three hit labels. After review, replace the matching files under `clanker/media/`. The HTML links to these files by relative path. Keep `game-design.html` and `media/` together for offline use. The video is silent; the card caption describes the result without playback.

Run `python3 scripts/smoke_test.py` to check the native combat regressions. They cover all ranks and facings, and the order of Javelin Fan and lethal Cold Snap. Run `python3 scripts/smoke_test.py --hero-rework` to check the opt-in match path.
