# In-engine ability captures

## Published clip frame

Every clip on the website and in the handbook uses one frame: a 1024 x 640 crop of the capture window at 1:1 scale, at 30 fps. [`clipframe.py`](clipframe.py) holds the frame size, the crop that centers the frame on each driver's action area, and a shared encoder for drivers without their own encode step. It also stages older revisions from before the `wesnoth_moba` folder rename.

Re-record all published clips in one run. Use an FFmpeg build with `x11grab`:

```fish
set ff /nix/store/dk9609vd2g1nxq1sbyyc85723zvgbslk-ffmpeg-full-9.0.2-bin/bin/ffmpeg
set run (mktemp -d /tmp/crownstone-clips.XXXXXX)
nix develop --command python3 -B clanker/capture/rerecord_published.py --ffmpeg $ff $run
```

All drivers record the committed `HEAD` by default, so the clips show the current rules. Commit gameplay changes before you record. Each fixture raises the hero level that a skill rank needs, without buying other skills, so the sidebar can show a higher hero level than the number of skills. [`rerecord_published.py`](rerecord_published.py) runs each driver and writes the finished MP4, WebM and WebP files to `$run/media`. Use `--only` with clip stems to repeat single clips. Review each clip before you copy it to `clanker/media/`. The crops and trims in the older sections below describe how the earlier clips were cut.


Use Wesnoth 1.18.8, Python 3, Xvfb, Git, tar, and an FFmpeg build with `x11grab`, `libx264`, `libvpx-vp9`, and `libwebp`. Run from the repository root in Fish:

```fish
set rank 1 # 1, 4, or 5
set run (mktemp -d /tmp/crownstone-fan.XXXXXX)
set ff ffmpeg # Set this to the full binary path if the default lacks x11grab.
python3 clanker/capture/javelin-fan.py --rank $rank --ffmpeg $ff $run
```

All 12 published clips use `6e2599e5e33c34eb782b2342726da71e361a2a19`, the fixed level-2 hero art revision. This includes all three Javelin Fan ranks. The driver archives the committed add-on inputs and does not read gameplay from the working tree. It copies the capture Lua into a separate profile on a private display, enables the native Wesnoth hex grid, and inserts events only in the staged scenario. `capture-inputs.txt` records the revision and case. The Wesnoth log must reach `JAVELIN FAN PASS` or `ABILITY DEMO <hero> PASS` after the assertions.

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
    -an -c:v libvpx-vp9 -b:v 0 -crf 28 -row-mt 1 $clip.webm
$ff -i $clip.webm -frames:v 1 -c:v libwebp -quality 76 $clip.webp
$ff -ss 0.6 -i $run/capture.mp4 -vf crop=488:646:360:30 \
    -an -c:v libx264 -crf 24 -pix_fmt yuv420p -movflags +faststart $clip.mp4
```

Check the crop for visible hex edges, all five health bars, and each damage label. All three ranks were recaptured with the grid on; the original rank-4 reference remains in `8ebc85d`. Keep `game-design.html` and `media/` together for offline use. The visible captions describe each clip without playback.

## Representative hero abilities

Use the same pinned revision and capture tools. Each case buys the listed branch with real XP. The splash and critical-hit cases use one guaranteed strike against a creep with no weapon in retaliation range. Lance Charge allows one guaranteed retaliation to show both damage changes. The fixture never draws the displayed combat effects itself.

```fish
set hero vanguard # See the hero keys below.
set run (mktemp -d /tmp/crownstone-$hero.XXXXXX)
set ff ffmpeg
python3 clanker/capture/record.py --demo $hero --ffmpeg $ff $run
```

| Hero key | Clip file stem | Rank | Crop `w:h:x:y` | Asserted result |
| --- | --- | ---: | --- | --- |
| `vanguard` | `sweeping-spear` | 4 | `390:510:355:130` | Target loses 8 HP, both flanks lose 6 HP, rear creep unchanged. |
| `archer` | `chain-arrow` | 2 | `488:474:245:50` | Target loses 8 HP and then 4 HP on the return hop. The adjacent creep loses 4 HP; the two-hex decoy is unchanged. |
| `pyromancer` | `fireburst` | 4 | `400:610:355:28` | Target loses 8 HP, both neighbors lose 4 HP, creep adjacent only to caster unchanged. |
| `shieldbearer` | `aftershock` | 3 | `522:480:365:26` | Target loses 10 HP, creep next to both sources loses 5 HP only once, second ring loses 3 HP. |
| `duelist` | `killing-frenzy` | 5 | `380:436:360:30` | 6 base damage becomes a 12 HP hit; a critical stain is left on the target hex. |
| `rider` | `lance-charge` | 4 | `352:440:373:70` | 11 lance damage becomes 22 HP, and 10 retaliation damage becomes 20 HP. |
| `general` | `leadership` | 4 | `424:528:458:112` | Same Shieldbearer deals 10 HP outside the aura and 12 HP once the General moves adjacent. |
| `frostcaller` | `winter-dread` | 4 | `548:538:428:38` | Enemy Javelineer's retaliation drops from 10 HP to 8 HP inside the ring; allied damage remains 7 HP. |
| `lightkeeper` | `radiant-mend` | 4 | `420:474:335:28` | Adjacent hero and creep gain 8 HP each, the hero loses slow, and the distant creep is unchanged. |

Before recording Archer, the same fixture attacks with just the primary target and the two-hex decoy on the board. The primary target loses 8 HP and the decoy loses none. This checks that the chain stops with no eligible adjacent target.

Check that Fireburst uses Red Mage art before, during, and after the cast. For Lance Charge, step through the ready pose, lunge, impact, spear reply, and recovery one frame at a time. Use the Knight sprites as reference and reject any Horseman or Cavalryman frame. Check that the Duelist displays `12` and `Critical x2!`, and that Radiant Mend keeps the White Mage art through both heals.

Leadership and Winter Dread record two native combats. Between attacks, the fixture animates the aura source moving one hex and restores the attacker's action for the matched comparison. Radiant Mend stages wounded allies, then invokes the scenario's own start-of-turn recovery action.

For these clips, start at 0.4 seconds in the raw capture. Use the crop from the table and review the native effect, damage numbers, and health bars. Encode both video formats from the raw capture to avoid transcoding. For example:

```fish
set clip $run/sweeping-spear
set crop 390:510:355:130
$ff -ss 0.4 -i $run/capture.mp4 -vf crop=$crop \
    -an -c:v libx264 -crf 24 -pix_fmt yuv420p -movflags +faststart $clip.mp4
$ff -ss 0.4 -i $run/capture.mp4 -vf crop=$crop \
    -an -c:v libvpx-vp9 -b:v 0 -crf 28 -row-mt 1 $clip.webm
$ff -i $clip.webm -frames:v 1 -c:v libwebp -quality 76 $clip.webp
```

For Archer only, use `-vf "crop=$crop,setpts=1.25*PTS,fps=24"` for both formats. This presents the 30 fps recording at 80% speed, using one captured frame per 24 fps output frame. The two flights are shown in sequence at about 450 ms per flight.

Open `game-design.html` from disk and check the posters and both video formats. At phone width, verify that the cards stack, the built-in controls stay inside the page, and playback still works with JavaScript disabled.

## Fixed-art refresh checks (#312 / #311)

- All 12 fixtures reached `PASS` and matched the HP changes above. Both video formats decoded end to end. All 12 first-frame posters decoded.
- Lance Charge, both formats, zero-based frames 34-73 at 30 fps: Knight ready in 34-35, turns and winds up in 36-43, lunges in 44-46, and lands the 22 HP hit in 47. The Knight resets to its ready pose and takes the 20 HP spear reply in 67. No Horseman or Cavalryman frames appeared. The fixture uses the native combat command without replacing the charge animation.
- Killing Frenzy showed `12` and `Critical x2!`. Radiant Mend showed White Mage art and two `+8` heals. Chain Arrow kept the two slow adjacent flights and did not hit the decoy. All clips kept the native hex grid.
- Chromium loaded the design from `file://` offline. At 320, 375, and 1200 px, all 12 videos started paused with named controls and no page overflow. At 320 px, the Javelin Fan cards stacked, all 24 sources played, and Lance Charge played via the native control with page scripts disabled.
