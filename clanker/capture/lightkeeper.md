# Lightkeeper native captures (#327)

For the Rescue Beacon and Radiant Mend captures with native audio, see the [#369 refresh](recovery-369.md). The instructions below document the original silent captures.

These five clips cover the Lightkeeper cases in the [proof plan](proof-plan-324.md). The R4 and R5 Blinding Light clips form a matched pair. The Rescue Beacon clip starts with Radiant Mend alone, then repeats the same setup with Rescue Beacon R4. Do not count the first half as a separate published clip.

## Media and captions

Each stem in [`clanker/media/`](../media/) has a silent H.264 MP4, a silent VP9 WebM and a WebP poster.

| Stem | Rank | Caption |
| --- | ---: | --- |
| `blinding-light-rank-4` | 4 | Blinding Light leaves the Archer at 60% hit chance at both three and four hexes. Compare this with Daybreak. |
| `blinding-light-rank-5` | 5 | Daybreak lowers the Archer's hit chance from 60% to 30% at three hexes. At four hexes it returns to 60%. The warm halo does not change the time of day. |
| `guiding-light-rank-4` | 4 | A Lightkeeper hit raises the allied Archer's hit chance from 60% to 80%. The Archer misses. The mark is spent and the forecast returns to 60%. |
| `rescue-beacon-rank-4` | 4 | At the start of the Vanguard's turn, Radiant Mend restores 8 HP in both runs. First the Vanguard has five moves. With Rescue Beacon it has nine moves on that same turn and still gets one attack. |
| `beacon-rank-4` | 4 | The forecast shows 12 cold damage per strike against the Pyromancer with the Lightkeeper adjacent, compared with 14 after the Lightkeeper moves one hex farther away. |

## Record

Run from the repository root in Fish. Use stock Wesnoth 1.18.8, Xvfb, xdotool, Python 3, Git, tar and FFmpeg with `x11grab`, `libx264`, `libvpx-vp9` and `libwebp`. The default FFmpeg on the capture host did not have `x11grab`.

```fish
set ff /nix/store/dk9609vd2g1nxq1sbyyc85723zvgbslk-ffmpeg-full-9.0.2-bin/bin/ffmpeg
set run (mktemp -d /tmp/claude-1000/lightkeeper.XXXXXX)
set cases blind4 blind5 guiding rescue0 rescue4 beacon
for take in first repeat
    for case in $cases
        python3 -B clanker/capture/lightkeeper.py --case $case --ffmpeg $ff $run/$take/$case; or exit 1
    end
end
for case in $cases
    diff -u (rg '^LIGHTKEEPER ' $run/first/$case/wesnoth.log | psub) \
        (rg '^LIGHTKEEPER ' $run/repeat/$case/wesnoth.log | psub); or exit 1
end
```

The driver stages `git archive cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e`. It installs [`lightkeeper.lua`](lightkeeper.lua) only in that copy, uses the stock Default theme at 1024 x 768 with the grid on, and keeps each run's display, profile, cache, capture inputs and log private. The staged scenario keeps Crownstone's combat and refresh wiring. It starts at turn 2 after the draft threshold, holds dusk, and removes unrelated units. No AI or lane wave acts. The active sides are local human. The fixture buys ranks with progression XP, not direct writes to upgrade variables.

- **Blinding Light:** Both runs buy Radiant Mend R4 and Guiding Light R2 before buying the measured branch. Neither prerequisite applies to this test. The Lightkeeper moves `(14,24) -> (15,24) -> (14,24)` through native movement on its own turns. The Archer attacks from `(18,24)` against the same Vanguard at `(18,25)` in both forecasts. Base weapon damage, defender terrain, HP and combatant facing stay the same. All three units' hexes remain dusk with 0% lawful bonus. R4 shows `8 x 3` at `60%` at both distances. R5 shows the same damage and strikes at `30%` from distance 3 and `60%` from distance 4.
- **Guiding Light:** Allied Archer `(16,25)` opens the stock attack dialog against Vanguard `(16,24)` at 60%. Lightkeeper `(15,24)` attacks, marks on the first hit and leaves the Vanguard at 35/42 HP. The same Archer from the same hex gets 80%, misses its single shot, then has 60% again. The fixture reduces only the Archer's number of strikes to one and restores only its attack action for the last dialog. No chance-to-hit special is added. The native start-of-scenario save selects stock `random_mode=deterministic`, not biased RNG. Its seed is `000000bf` (191); the host's default hotseat combat seed is not controlled by `--rng-seed`. Both takes logged RNG calls 41-44 as `3983432338`, `1340844599`, `1899553892`, `2194546190`, for rolls `38,99,92` against 60% and `90` against 80%. The strike event asserts that all three mark variables clear on the miss. The last dialog still reads 35/42 HP.
- **Rescue Beacon:** Side 1 Lightkeeper `(12,21)` heals side 3 Vanguard `(12,22)` from 12 to 20 of 42 HP at the start of side 3 turn 2. Both values are below half. Both runs buy Radiant Mend R4. The only other purchase is Rescue Beacon R4 in `rescue4`. Safe recovery is suppressed for this witness. The same refresh adds the bonus and leaves `5/5` versus `9/5` moves, one attack in both. The native flat path reaches `(17,24)` versus `(21,26)`. Both endpoints have zero moves and one attack. The exact attack count is in the log; the clip shows HP, movement, path and destination.
- **Beacon:** Frostcaller `(16,23)` targets Pyromancer `(16,24)` from the same attack-from hex. The Lightkeeper alone moves `(15,24) -> (14,24)`, changing defender distance from 1 to 2. At 60% hit chance, the native forecast shows `12 x 2` inside Beacon and `14 x 2` outside. The Pyromancer's `10 x 3` fire reply does not change.

## Encode

Use the repeat take. Use a straight cut between the two Rescue Beacon runs, control first. The crop and trim do not add effects, text or UI. Poster times refer to the finished MP4. If timing differs on another host, check the equivalent proof frames before selecting the posters.

```fish
set take $run/repeat
mkdir $run/media
for row in blind4:blinding-light-rank-4:668:174:4.7 blind5:blinding-light-rank-5:668:174:4.7 \
        guiding:guiding-light-rank-4:668:174:11.2 beacon:beacon-rank-4:696:164:3.3
    set fields (string split : $row)
    set stem $run/media/$fields[2]
    set common -v error -nostdin -ss 0.4 -i $take/$fields[1]/capture.mp4 \
        -vf crop=$fields[3]:520:$fields[4]:124 -an
    $ff $common -c:v libx264 -threads 3 -crf 21 -pix_fmt yuv420p -movflags +faststart $stem.mp4; or exit 1
    $ff $common -c:v libvpx-vp9 -threads 3 -b:v 0 -crf 25 -row-mt 1 $stem.webm; or exit 1
    $ff -v error -ss $fields[5] -i $stem.mp4 -frames:v 1 -c:v libwebp -quality 83 $stem.webp; or exit 1
end
set stem $run/media/rescue-beacon-rank-4
set common -v error -nostdin -ss 0.85 -i $take/rescue0/capture.mp4 -ss 0.85 -i $take/rescue4/capture.mp4 \
    -filter_complex '[0:v]crop=884:652:140:116,setpts=PTS-STARTPTS[a];[1:v]crop=884:652:140:116,setpts=PTS-STARTPTS[b];[a][b]concat=n=2:v=1:a=0' -an
$ff $common -c:v libx264 -threads 3 -crf 21 -pix_fmt yuv420p -movflags +faststart $stem.mp4; or exit 1
$ff $common -c:v libvpx-vp9 -threads 3 -b:v 0 -crf 25 -row-mt 1 $stem.webm; or exit 1
$ff -v error -ss 15.8 -i $stem.mp4 -frames:v 1 -c:v libwebp -quality 83 $stem.webp; or exit 1
for file in $run/media/*.mp4 $run/media/*.webm $run/media/*.webp
    $ff -v error -xerror -i $file -f null -; or exit 1
end
```

## Acceptance evidence

- Capture host: `/tmp/claude-1000/lightkeeper-final.2KHICy/`, with `first/` and `repeat/`. The accepted Guiding Light run is `guiding-bf/` in each, not the earlier `guiding/` or `guiding-native/` seed probes. The other accepted directories are named by case. Every accepted `wesnoth.log` has one `LIGHTKEEPER <case> PASS`, no engine error, and identical `LIGHTKEEPER` lines between takes. All 12 staged `lua/gameplay.lua` copies matched the pinned archive (SHA-256 `2f6074f350c54e699aec6f3eb05f1fd3df568a5007f4b72acbb7fce2c3858dfc`).
- Sample times in both final formats: Blinding Light halo and board at 2.4 s and 8.5 s, the two forecasts at 4.7 s and 11.6 s. Guiding Light baseline at 2.2 s, native beam and 7 HP hit at 6.65 s, marked dialog at 11.2 s, visible bow release and arrow flight around 12.5 s, and post-miss dialog at 15.4 s. Beacon native movement between the 12 x 2 forecast at 3.3 s and the 14 x 2 forecast at 9.3 s. Rescue Beacon shows both native `+8` labels (2.6 s and 13.4 s), the `5/5` and `9/5` movement readouts (5.6 s and 15.8 s), the two path previews (7.0 s and 17.2 s) and the two destinations (9.5 s and 21.3 s).
- Both video formats decoded end to end and visually matched the proof frames above. All five posters decoded and were visually checked. The posters show the first forecast in each Blinding Light clip, the 80% marked forecast, the Rescue Beacon `9/5` move readout and the Beacon `12 x 2` forecast. All 15 file hashes are distinct. At 30 fps the MP4 and WebM frame counts match: 379 for Blinding Light R4, 378 for R5, 506 for Guiding Light, 667 for Rescue Beacon and 323 for Beacon. No audio streams.

## Recipient-turn healing (to-do #17)

Allied healing now happens at the start of the recipient's turn. These clips were recorded again with that gameplay and native audio: `rescue-beacon-rank-4`, `radiant-mend`, `frostcaller-frost-mend-rank-4`, and the silent `frostcaller-frost-mend-rank-3`. The Rescue Beacon sample times above belong to the older take.

- The gameplay was not committed at capture time. The source was a local snapshot commit, `c35612c`, which no branch contains. To repeat the takes, pass the commit that contains to-do #17 as `--rev`, or as `--revision` for the Frostcaller.
- The fixtures raise the healer to the level that each skill rank needs. They do not buy other branches for it.
- Use the commands and crops in [the recovery proof](recovery-369.md) and [the Frostcaller guide](frostcaller.md).
- Poster times: Rescue Beacon 12.0 s, Radiant Mend 1.90 s, Frost Mend rank 3 at 3.6 s, Frost Mend rank 4 at 4.25 s.
- In the Rescue Beacon clip, `+8` and `Rescue Beacon: +4 MP` show together at 12.0 s, with `20/42 HP` and `9/5 MP`. The control shows `5/5 MP`.
- The waveform check finds one heal cue in Radiant Mend and Frost Mend rank 4, and two in Rescue Beacon, in both formats.

## Recipient-turn healing refresh (to-do #17)

Allied healing now happens at the start of the recipient's turn. `radiant-mend`, `frostcaller-frost-mend-rank-3`, `frostcaller-frost-mend-rank-4` and `rescue-beacon-rank-4` were recorded again with native audio from a snapshot of the uncommitted work tree. The fixture now wounds the side 3 Vanguard to 12 HP on side 1 turn 2. Its own turn-2 refresh heals it to 20 HP and gives `5/5` or `9/5` moves at the same time. The encoding matches [#369](recovery-369.md), with the Rescue Beacon poster at 12.2 s. The heal sounds are at 2.02 s and 11.58 s. This replaces the turn-3 sequence and sample times above. The fixture raises the hero level before each purchase, because later ranks need a minimum level.
