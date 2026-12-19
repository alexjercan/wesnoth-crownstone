# Martial skill feedback audit (#368)

## Per-skill matrix

The existing [handbook](../game-design.html) proofs were checked against the engine rules, capture records and native result frames. R means skill rank. The forecast and movement bonuses below are not separate damage events.

| Hero | Skill | Visible evidence and disposition |
| --- | --- | --- |
| Vanguard | Sweeping Spear / Whirlwind | R1-5 show a native 8 on the primary and red 2, 3, 5 or 6 on each flank; R5 also shows 4 on the other adjacent creeps. Reels still match. If an earlier secondary hit kills a resistance source, later targets now show their actual loss once, not a preview followed by a correction. |
| Vanguard | Hold Ground | Recaptured R0/R4. The first R4 spear hit flashes blue and shows `+8 temporary HP`. The second grants nothing. HP and maximum change from 30/42 to 38/50 and return to 30/42 at Vanguard's next refresh. The sidebar can show the remaining buffer without assigning it to the wrong source. |
| Vanguard | Iron Constitution | R4 purchase and native HP panel show max HP rising from 42 to 58 without healing the 30 HP wound. No new effect. |
| Vanguard | Anchor Stance | R4 native forecast shows the defensive reduction, 11 to 10 per strike, and no change when Vanguard initiates. No new effect. |
| Vanguard | Intercept | R4 adjacency proof still shows the ally's incoming forecast change from 10 to 8 per strike. Aura implementation and visuals are outside this work. |
| Archer | Chain Arrow / Tenfold Volley | R1-5 show separate red 4s and sequential flights; R5 shows ten bounces. Native primary 8 remains separate. No change. |
| Archer | Steady Aim | R4 shows native hits of 8, 9, then 8 after a miss. No separate hit to label. |
| Archer | Woodcraft | R3/R4 opposing vision proof shows R4 forest concealment and native adjacency reveal. No new marker. |
| Archer | Aimed Shot | R4 native forecast raises opening bow accuracy from 50% to 90%; reply stays at 50%. No new effect. |
| Archer | Quiet Draw | R4 native forest reply increases from 8 to 12 per strike; initiating bow stays at 8. No separate hit to label. |
| Duelist | Critical Strike / Killing Frenzy | New R4 comparison shows native `5`, then red `-5 extra` only on the proc. A scripted extra hit is capped at remaining HP. R5 initiating damage is native and keeps the existing flash and callout, with no second damage number. R1-3 and R5 retaliation have no separate handbook takes. |
| Duelist | Flurry | R4 stock forecast shows 6 x 4 becoming 8 x 6. No separate hit to label. |
| Duelist | Ghost Step | R3 proof shows movement through zones of control. R4 proof shows the opposing forest view and native reveal. No new marker. |
| Duelist | Evasion | R4 native defense changes from 40% to 80% on flat terrain and the forecast mirrors it. No new effect. |
| Duelist | Riposte | Recaptured R4. A blue flash and `Riposte!` identify the earned bonus. The next native saber number is 10 instead of 6; there is no separate damage hit. |
| Javelineer | Javelin Fan / Javelin Barrage | The existing R1, R4 and R5 projectiles and red flank/barrage numbers still match. R2-3 have no separate takes. Later targets now show their actual loss once if an earlier secondary hit kills a resistance source. |
| Javelineer | Kite | R4 shows the restored movement in the native sidebar and the retreat itself. No marker needed. |
| Javelineer | Set Javelin | R4 native forecast and strike order show the Javelineer striking first and the incoming arrow dropping from 7 to 6. No separate hit to label. |
| Javelineer | Pinpoint Throw | Recaptured R4. The owner sees a sidebar icon with the rule, not a live readiness indicator that could disclose a concealed neighbor. Native opening accuracy is 50% with the adjacent enemy and 70% after the safe start. |
| Javelineer | Javelin Quiver | R4 native forecast shows 10 x 2 becoming 12 x 4. No separate hit to label. |

## New recordings

| Proof | Offline files | Native engine evidence |
| --- | --- | --- |
| Hold Ground R4 | [MP4](../media/vanguard-hold-ground-rank-4.mp4), [WebM](../media/vanguard-hold-ground-rank-4.webm), [poster](../media/vanguard-hold-ground-rank-4.webp) | Two spear hits, one grant, and buffer expiration. |
| Critical Strike R4 | [MP4](../media/duelist-critical-strike-rank-4.mp4), [WebM](../media/duelist-critical-strike-rank-4.webm), [poster](../media/duelist-critical-strike-rank-4.webp) | Control: roll 41, native 5, extra 0, target 37/42 HP. Result: roll 40, native 5, extra 5, target 32/42 HP. The fixture fixes the rolls around the threshold. It does not measure frequency. |
| Riposte R4 | [MP4](../media/duelist-riposte-rank-4.mp4), [WebM](../media/duelist-riposte-rank-4.webm), [poster](../media/duelist-riposte-rank-4.webp) | Native strike losses are `6,6,6,6` and `6,0,10,0`; both state variables clear at combat end. |
| Pinpoint Throw R4 | [MP4](../media/javelineer-pinpoint-throw-rank-4.mp4), [WebM](../media/javelineer-pinpoint-throw-rank-4.webm), [poster](../media/javelineer-pinpoint-throw-rank-4.webp) | Identical javelin 10 x 2 and reply 7 x 3 at 60%; only the first throw's accuracy changes. The owner sidebar tooltip is shown before the result forecast. |

## Reproduce

Run in Fish from the repository root with Wesnoth 1.18.8, Xvfb, xdotool and an FFmpeg build with `x11grab`, H.264, VP9 and WebP support:

```fish
set ref 56bb65cff46872f993d28e8f5180ce87a11d86d6
set run (mktemp -d /tmp/cp368.XXXXXX)
python3 -B clanker/capture/vanguard-325.py --case hold_ground --ref $ref --ffmpeg ffmpeg $run/vanguard
python3 -B clanker/capture/duelist-proof.py --case critical-strike-rank-4 --case riposte-rank-4 --ref $ref --ffmpeg ffmpeg $run/duelist
python3 -B clanker/capture/javelineer-proof.py --case pinpoint-throw --ref $ref --ffmpeg ffmpeg $run/javelineer
nix develop --command python3 -B scripts/smoke_test.py
```

Each take archives the specified gameplay revision, records from its own engine profile, and writes `capture-inputs.txt` and `wesnoth.log`. Frame review checks the separate red critical number, both blue pulses, and the Pinpoint tooltip. The smoke tests check actual HP, XP, capstone behavior, visibility, and the red splash label when a preceding secondary kill removes a resistance bonus. No encoded image or number is added over the footage. FFmpeg decoded all 102 audited media files, and Chromium loaded the 34 posters and played both video formats offline. The handbook opened from `file://` at 390 px with no remote requests and retained the proof with scripts disabled.
