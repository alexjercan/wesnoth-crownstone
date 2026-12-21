# Frostcaller native proofs (#327)

These captures use stock Wesnoth 1.18.8. The Frozen Crossing and Cold Snap rank-4 takes use the gameplay from `8cb291f`; the other takes use `cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e`. Each row is a separate take with its own MP4, WebM, and WebP under [`../media/`](../media/). The rank-0 and lower-rank rows are controls, not proofs of the higher rank. Compare the rows in the order shown.

| Media stem | Rank | Caption |
| --- | ---: | --- |
| `frostcaller-frozen-crossing-rank-0` | 0 | Without Frozen Crossing, the Rider has 8 moves on both turns after the frost hit. |
| `frostcaller-frozen-crossing-rank-4` | 4 | The frost icon's tooltip shows 4 movement points lost for this turn. On the next turn the icon is gone and the Rider moves six hexes with 2 of 8 moves left. |
| `frostcaller-cold-snap-rank-0` | 0 | Without Cold Snap, the Rider has 28 HP after the frost hit and 18 HP after the Archer's hit. |
| `frostcaller-cold-snap-rank-4` | 4 | After the Archer's native 10 rises, Cold Snap shows a separate red `-4` above the Rider. The Rider ends at 14 HP instead of 18. |
| `frostcaller-winter-dread-rank-4` | 4 | The forecast shows 10 damage per Shieldbearer strike at both three and four hexes from the Frostcaller, outside the rank-4 ring. |
| `frostcaller-winter-dread-rank-5` | 5 | Whiteout cuts the Shieldbearer's forecast from 10 to 7 damage per strike at three hexes. At four hexes, it returns to 10. |
| `frostcaller-frost-mend-rank-3` | 3 | The adjacent Vanguard gains 6 HP. The full-health Shieldbearer stays petrified, and the distant Vanguard gains nothing. |
| `frostcaller-frost-mend-rank-4` | 4 | The adjacent Vanguard shows a green `+8` with one stock heal sound. The full-health Shieldbearer loses petrification without a heal number or sound. The distant Vanguard gains nothing. |
| `frostcaller-rime-armor-rank-4` | 4 | When the Frostcaller moves adjacent to the Duelist, the forecast drops from 10 to 8 incoming impact damage per strike. |

## Reproduce

Run in Fish from the repository root. Set `ff` to an FFmpeg build with `x11grab`, `libx264`, `libvpx-vp9`, and `libwebp`. Do not use the default FFmpeg if it lacks `x11grab`. The driver also needs Git, tar, Xvfb, and xdotool.

```fish
set ff /nix/store/dk9609vd2g1nxq1sbyyc85723zvgbslk-ffmpeg-full-9.0.2-bin/bin/ffmpeg
set root (mktemp -d /tmp/crownstone-frostcaller-327.XXXXXX)
set pairs frozen-crossing:0 frozen-crossing:4 cold-snap:0 cold-snap:4 \
    winter-dread:4 winter-dread:5 frost-mend:3 frost-mend:4 rime-armor:4
for take in 1 2
    for pair in $pairs
        set spec (string split : $pair)
        python3 -B clanker/capture/frostcaller.py --ffmpeg $ff \
            --case $spec[1] --rank $spec[2] $root/take-$take/$spec[1]-$spec[2]; or break
    end
end
```

For the two updated rank-4 takes, pass `--revision 8cb291f`. Use `--save` to retain a replayable save and `--lethal` with Cold Snap R4 to check overkill. The accepted refreshes and replay logs are under `/tmp/frost-proof-362/take4/`.

Each take archives only committed add-on files. It adds `frostcaller.lua` and the capture events to the staged 1v1 scenario. The events set up the board, observe refreshes, combat, and moves, and suppress the Rider's passive recovery. It does not import working-tree gameplay. Its private directory contains `capture-inputs.txt`, `wesnoth.log`, `xvfb.log`, the profile, and `capture.mp4`. The driver uses the native hex grid, stock theme, two local human sides, fixed dawn, and no creep armies, structures, shops, or AI. It suppresses scenario objective popups and turn confirmation only in the stage. It grants the XP cost and calls normal progression purchase for each rank. All forecast and move inputs go through the GUI. The driver opens combat with the native attack dialog, uses the native End Turn button, and does not call a refresh helper directly.

Use the repeat take as the encoding source after checking both logs and recordings. Crop only; do not composite the UI or add labels. At this resolution the sidebar shows the live native values. The Whiteout crop keeps the full blue ring when the attack dialog is closed and the visible outer edge when it is open.

| Branch | Crop `w:h:x:y` |
| --- | --- |
| Frozen Crossing | `1000:660:280:140` |
| Cold Snap | `980:520:300:146` |
| Winter Dread | `1280:800:0:0` |
| Frost Mend | `960:440:320:220` |
| Rime Armor | `980:520:300:146` |

Example for Whiteout (set the matching crop and rank for other rows):

```fish
set branch winter-dread
set rank 5
set crop 1280:800:0:0
set raw $root/take-2/$branch-$rank/capture.mp4
set clip clanker/media/frostcaller-$branch-rank-$rank
$ff -v error -ss 0.30 -i $raw -vf crop=$crop -an -c:v libx264 -threads 2 \
    -crf 22 -pix_fmt yuv420p -movflags +faststart $clip.mp4
$ff -v error -ss 0.30 -i $raw -vf crop=$crop -an -c:v libvpx-vp9 -threads 2 \
    -b:v 0 -crf 27 -row-mt 1 -pix_fmt yuv420p $clip.webm
$ff -v error -ss 0.65 -i $clip.webm -frames:v 1 -c:v libwebp -quality 82 $clip.webp
for ext in mp4 webm webp
    $ff -v error -xerror -i $clip.$ext -f null -; or break
end
```

## Fixture evidence

- **Frozen Crossing:** Frostcaller at `(12,8)` hits a Rider at `(13,8)` for 11, from 39 to 28 HP. A turn-1 refresh grants `8/8` moves at R0 and `4/8` at R4, with one attack in both. At R4 the native six-hex preview marks the destination as turn `2`. On turn 2 both ranks grant `8/8` again; a native click moves the Rider to `(19,8)`, leaving `2/8` and one attack. Both refreshes leave the Rider at 28 HP. The R4 assertion checks the pending flag and the exact cap; this setup does not exercise the one-move minimum.
- **Cold Snap:** Frostcaller `(13,8)` and Archer `(15,8)` hit the Rider at `(14,8)` in sequence. Both openers leave 28 HP. Both bows deal 10 direct damage. The marked take adds a separate 4 cold damage against 0% cold resistance and ends at 14 HP; the control ends at 18 HP. Both combat proofs isolate one guaranteed native hit per attacker and no retaliation. No damage or resistance values are modified.
- **Winter Dread:** Buy Frost Mend R4 and Cold Snap R2 before buying either Winter Dread rank. The rank-4 control ends at hero rank 10, and Whiteout at hero rank 11. Shieldbearer attacks from `(15,7)` against the Duelist at `(15,8)`. At distance 3 the forecast is `10 x 2` at R4 and `7 x 2` at R5. The Frostcaller walks from `(12,8)` to `(11,8)` to test distance 4: both ranks forecast `10 x 2`. The chance stays at 60%; the Duelist's reply stays `5 x 4` at 60%.
- **Frost Mend:** Adjacent wounded Vanguard `(13,8)` goes from 24 to 30 HP at R3 or 32 HP at R4. Adjacent Shieldbearer `(15,8)` stays at `46/46` HP and remains petrified at R3 but not R4. The distant Vanguard `(16,8)` stays at `24/42` HP in both. The caster is at `(14,8)` and the comparison uses the side-1 turn-2 refresh. Rest and passive recovery do not contribute.
- **Rime Armor:** Same fixed Shieldbearer and Duelist as the Whiteout case. The caster walks from `(13,8)` to `(14,8)`, which adds 20 percentage points of impact resistance at distance 1. The native forecast changes from `10 x 2` to `8 x 2`; the 60% chance and `5 x 4` reply do not change. Both forecast cases use actual stock attack dialogs and neutral dawn on flat ground. They do not force a hit chance or execute either forecasted attack.

## Acceptance checks

Reviewed native frames from both fresh takes, then checked WebM sequences, MP4 samples, and all nine posters. Each take reached exactly one `FROSTCALLER PASS`; all `FROSTCALLER` log lines matched between the two accepted takes of each rank. Local raw recordings and logs are under `/tmp/crownstone-frostcaller-327.3iu1X7/` (`take-1/` and `take-2/`, with the accepted Frost Mend pair under `mend-retakes/`). The initial Mend captures were not used because a second click advanced the empty opponent and reached turn 3. The accepted clips stop on the turn-2 result.

| Clip pair | Sample times in the published clips |
| --- | --- |
| Frozen Crossing | R4 at 8.2 s (poster): icon, 4/8 MP and the tooltip. The first path preview marks the six-hex endpoint as turn 2; the second refresh restores 8/8 and clears the icon. The Rider reaches the endpoint with 2/8 left. |
| Cold Snap | R4 at 7.6 s (poster): the native `10` is already high above the Rider when the red `-4` appears below it. The sidebar settles at 14/39 HP (R0: 18/39). |
| Winter Dread | At 0.65 s the blue ring covers one hex at R4 and three at R5. At 4.8 s the dialogs show 10 and 7 damage per strike, respectively. At 12.5 s both show 10. |
| Frost Mend | At about 3.5 s the native heal shows `+6` or `+8`. At 4.9 s the Shieldbearer remains grey with the petrification icon at R3, but shows team color with no such icon at R4. Both sidebars read 46/46 HP. |
| Rime Armor | At 4.8 s the forecast shows `10 x 2`; at 12.5 s it shows `8 x 2`. Between the panels only the Frostcaller moves. |

The original 18 silent video files and nine WebP posters decoded with FFmpeg `-xerror`. For #362, both refreshed MP4/WebM pairs and both new WebP posters decoded with the same check. Wesnoth 1.18.8 replay reproduced all fixture checkpoints for both R4 clips and the lethal test. The lethal test starts the follow-up at 12 HP: the bow deals 10 and Cold Snap shows `-2` before the Rider is removed. Smoke checks cover the one-move floor, cleanse, expiry, lethal kill credit and unchanged damage under fog. The fog test uses real side fog and observes whether the cue is queued; this was not a network match.

## Frost Mend R4 with native audio (#367)

Reuse `native_audio.py` and `count-heal-cues.py` from #369 (`f5ee824` or later). Keep `pulseaudio` and `pactl` on `PATH`. If #369 is in a separate worktree, add that worktree's `clanker/capture` to `PYTHONPATH`. The Frostcaller driver only uses the shared recorder when given `--audio`.

```fish
set -lx PYTHONPATH /tmp/wesnoth-rider-lightkeeper-369/clanker/capture
set ff ffmpeg
set run (mktemp -d /tmp/cp367-mend.XXXXXX)
python3 -B clanker/capture/frostcaller.py --case frost-mend --rank 4 --revision a202476 \
    --audio --save --ffmpeg $ff $run
```

Encode the raw `capture.mp4` with `crop=964:698:205:70`, without trimming. Use H.264/AAC for MP4 and VP9/Opus for WebM, as in #369. Take the WebP at 4.25 s. Both formats show the green `+8` and match the stock `heal.wav` exactly once at 3.764 s in the #369 waveform check. The replay matches the live HP and cleanse checkpoints: 24 to 32 HP for the adjacent Vanguard, the Shieldbearer stays at 46 HP and loses petrification, and the distant Vanguard stays at 24 HP. No sound was added in post. The R3 control is unchanged and silent. Raw evidence: `/tmp/elemental-proof-367/mend/`.

## Recipient-turn healing refresh (to-do #17)

Allied healing now happens at the start of the recipient's turn. `radiant-mend`, `frostcaller-frost-mend-rank-3`, `frostcaller-frost-mend-rank-4` and `rescue-beacon-rank-4` were recorded again with native audio from a snapshot of the uncommitted work tree. Both Frost Mend clips use the crop `960:440:320:220`, no trim, and a poster at 4.10 s. Each has one stock heal sound. These settings replace the ones in the sections above. The fixture raises the hero level before each purchase, because later ranks need a minimum level.
