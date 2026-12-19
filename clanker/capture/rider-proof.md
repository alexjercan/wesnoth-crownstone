# Rider native proofs (#326)

For the Second Wind R4 capture with sound and the full Momentum label, see the [#369 refresh](recovery-369.md). The instructions below document the original silent captures.

All four [Rider rows](proof-plan-324.md#rider---kill-chain-night-view-terrain) use Wesnoth 1.18.8. The add-on pin is `cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e` except for Second Wind rank 4, which uses `6eaca012cf55eab03e381f511b59af729f01964c` for native healing feedback (#359-360). There are eight clips: five skill ranks and three rank-0 controls. Each clip has a silent H.264 MP4, a VP9 WebM and a WebP poster in [`../media/`](../media/). The two encodes are the same take, not separate proofs.

## Assertions and suggested captions

| Media stem | Suggested caption | Exact result |
| --- | --- | --- |
| `rider-momentum-rank-4` | Momentum 4: Four follow-ups. The fifth kill spends the last attack; one creep remains. | Start with `9/9 MP`, 1 attack and `39/39 HP`. After kills 1-5, the `(MP, attacks)` pairs are `(4,1), (2,1), (1,1), (1,1), (0,0)`. Creep 6 is alive at `1/16 HP`. |
| `rider-momentum-rank-5` | Unbroken Charge: Five follow-ups with full movement refunds. The sixth kill ends the chain. | Same baseline. After kills 1-5, every pair is `(9,1)`. Kill 6 leaves `(0,0)`, with no creeps left. |
| `rider-recon-rank-0` | No Recon: The creep at the edge of daylight vision disappears at first watch. | Side 1 is the viewer. The Rider stays on `(3,5)`. The creep on `(12,4)`, at distance 9, is visible in afternoon and dusk with 8 vision. At first watch, vision drops to 6 and the hex is fogged; no creep is visible. |
| `rider-recon-rank-1` | Recon 1: The same creep stays visible at first watch without moving the Rider. | Same board and viewer. The Rider has 8 vision in all three phases. The creep's hex is not fogged and the creep is visible at first watch. |
| `rider-trailblazer-rank-0` | No Trailblazer: Crossing forest, swamp and grass costs all 8 moves. | Native path from `(4,5)` to `(7,5)`: forest `(5,5)` costs 3, swamp `(6,5)` costs 4, grass `(7,5)` costs 1. Arrival: `0/8 MP`, 1 attack. |
| `rider-trailblazer-rank-4` | Trailblazer 4: The same forest, swamp and grass path costs 1 move per hex. | Same path and impassable walls. Costs are `1, 1, 1`. Arrival: `5/8 MP`, 1 attack. |
| `rider-second-wind-rank-0` | No Second Wind: Both kills leave the wounded Rider at 20 HP. | Start at `20/39 HP`. Both kills leave `20/39 HP`; the first gives `(4 MP, 1 attack)` from Momentum 1 and the second leaves `(0 MP, 0 attacks)`. |
| `rider-second-wind-rank-4` | Second Wind 4: The first kill restores 8 HP. The second kill in that turn restores none. | HP is `20 -> 28 -> 28` out of 39. The native green `+8` appears only on the first kill. The same Momentum 1 counters apply. Neither take crosses a turn boundary or takes retaliation. |

Momentum uses six level-0 Northeast Zombie Archers staged with 1 HP each. The native attacks start at `(3,5)` and step east through the attack-from row one hex per follow-up. Targets are one hex north of the attack-from hex. Both boards buy Trailblazer 4 and Recon 2 in addition to Momentum; this meets the rank-10 prerequisite and gives both boards the same 9 max moves. Recon's movement bonus is matched, and Trailblazer does not change the grass cost. Neither board buys Lance Charge or Second Wind. The stock attack dialog shows the ordinary 11-damage lance and no same-range reply. Only the lance hit chance is forced for the lethal combat cases. No fixture action restores combat counters between kills. Read MP in the stock sidebar after each kill; the actual next attack and the logged `attacks_left` establish the refund. The R4 clip pauses on the surviving sixth creep and then on the exhausted Rider.

Recon starts on side 1's afternoon turn. The board advances through dusk to first watch by clicking stock End Turn for both local human sides. Side 2's view appears briefly between side 1 turns; it is not the measured view. The fog checks use both native hex fog and unit visibility from side 1. No allied scout other than the Rider is present. Trailblazer shows the same destination preview before clicking and the movement counter on arrival. The engine checks each entered hex separately. Second Wind uses the first two attack-from hexes of the same grass layout. There is no healing terrain, recovery turn, or melee reply.

## Reproduce

Run from the repository root in Fish. Use Python 3, Git, tar, Wesnoth 1.18.8, Xvfb, xdotool and FFmpeg with x11grab, libx264, libvpx-vp9 and libwebp. Set `ff` to the full FFmpeg path if the default lacks x11grab.

```fish
set ff ffmpeg
set batch (mktemp -d /tmp/crownstone-rider.XXXXXX)
for case in momentum recon trailblazer second_wind
    python3 -B clanker/capture/rider-proof.py $case $batch/$case --ffmpeg $ff; or break
end
```

Each rank runs twice on fresh boards with separate configuration, cache and user data. The driver archives the pinned add-on inputs and uses a private display allocated by Xvfb. It keeps the committed combat and turn handlers in the capture copy. Only initial full-match deployment is omitted; the stage uses local human sides and no lane armies. The Rider is a leader. Ranks are bought with XP through progression. The `RIDER` lines in each `wesnoth.log` must agree between takes of the same rank, with one `PASS` per take. `capture-inputs.txt` identifies the engine, commit, case and rank. Raw recordings are at `$batch/$case/r$rank-take1/capture.mp4` and `r$rank-take2/capture.mp4`.

Use take 1 for both video encodes and trim the first 0.4 seconds. The crop does not composite, annotate or rescale the game UI.

| Case | Crop `w:h:x:y` | Poster time in MP4 |
| --- | --- | ---: |
| `momentum` | `920:500:104:130` | 0.5 s |
| `recon` | `914:768:110:0` | 9.4 s |
| `trailblazer` | `864:280:160:248` | 2.8 s |
| `second_wind` R0 | `920:500:104:130` | 4.3 s |
| `second_wind` R4 | `920:500:104:130` | 4.7 s |

Example for Momentum 5:

```fish
set raw $batch/momentum/r5-take1/capture.mp4
set clip clanker/media/rider-momentum-rank-5
set crop crop=920:500:104:130
$ff -ss 0.4 -i $raw -vf $crop -an -c:v libx264 -crf 24 \
    -pix_fmt yuv420p -movflags +faststart $clip.mp4
$ff -ss 0.4 -i $raw -vf $crop -an -c:v libvpx-vp9 -b:v 0 -crf 30 \
    -row-mt 1 -deadline good -cpu-used 5 $clip.webm
$ff -ss 0.5 -i $clip.mp4 -frames:v 1 -c:v libwebp -quality 85 $clip.webp
for ext in mp4 webm webp
    $ff -v error -xerror -i $clip.$ext -f null -; or break
end
```

To recapture only the updated clip, run `python3 -B clanker/capture/rider-proof.py second_wind $batch/second_wind --rank 4 --ffmpeg $ff`. Use `r4-take1/capture.mp4` and the `rider-second-wind-rank-4` media stem with the same encoding commands. Adjust the poster seek if capture timing differs. Pick a stable side-1 first-watch frame for Recon. For Second Wind rank 4, pick a frame with both the green `+8` and the updated `28/39` sidebar; rank 0 uses the held HP result.

To check replay, open the rank-4 board with `--manual --rank 4` in a fresh output directory. With the pointer over the Rider, attack the creep to its north. Move one hex east and attack the second creep to the north. Enter `:save SecondWindR4` after the second kill. Load `SecondWindR4.gz` with `--with-replay --load` using the same staged add-on and select Play. Compare the `RIDER` checkpoints with the live run.

## Verification

- All 16 fresh boards reached one `RIDER PASS` each, with matching logs for both takes of every rank. The source runs are under `/tmp/rider-momentum.KM0OLs`, `/tmp/rider-recon.y20O3w`, `/tmp/rider-trailblazer.WdMBtd` and `/tmp/rider-second_wind.mEAj7J` for local review. These are temporary paths, not publication inputs.
- Frame checks show the Knight art in the combat, the native grid, the post-kill MP values, and the final difference between the two Momentum boards. The night comparison keeps the Rider in place; only Recon 1 shows the creep at the highlighted edge hex. The route and same destination are visible in both movement clips. The Second Wind frame after the first kill reads 20 HP in the control and 28 HP at rank 4.
- FFmpeg decoded all 16 video files end to end and all eight posters. A temporary Chromium page loaded all 24 assets via `file://`; each video loaded and sought to its last 0.1 seconds. No shared HTML changed.
- Rank-4 refresh (#360): Both new takes logged `20/39 -> 28/39 -> 28/39`, with `(MP, attacks)` changing from `(8,1)` to `(4,1)` to `(0,0)`. In the published 10.17 s take, the green `+8` and `28/39` are both visible at 4.7 s in the MP4, WebM and poster. The second kill around 8.3 s shows damage and XP but no green heal tick; the final sidebar still reads `28/39` at 9.6 s. The videos use native frames only, with the original crop and no overlay.
- FFmpeg decoded both new encodes and the new poster without errors. Offline Chromium decoded the poster and played each video through the end after seeking to the last 0.25 s. A separate local save replay matched all six live `RIDER` lines, including `PASS`. The engine smoke and combat forecast tests passed. This was a staged local replay, not a network match or an opposing-client fog test.
