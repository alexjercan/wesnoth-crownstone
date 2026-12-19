# Javelineer native proofs (#326)

The current Pinpoint Throw media were [recaptured for #368](martial-feedback-368.md) with the sidebar tooltip. The original capture record follows.

Wesnoth **1.18.8**, Crownstone Pass revision `cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e`. Four distinct Rank 4 proofs from [the #324 plan](proof-plan-324.md). Fan is off in all eight takes. Each clip starts with its control, then cuts to a fresh result board. The two video formats contain the same comparison. The poster shows the result.

| Proof | Offline files | Suggested caption |
| --- | --- | --- |
| Kite R4 | [MP4](../media/javelineer-kite-rank-4.mp4), [WebM](../media/javelineer-kite-rank-4.webm), [WebP](../media/javelineer-kite-rank-4.webp) | Kite 4 restores four moves after the throw, even when the target survives. It does not restore an attack. |
| Set Javelin R4 | [MP4](../media/javelineer-set-javelin-rank-4.mp4), [WebM](../media/javelineer-set-javelin-rank-4.webm), [WebP](../media/javelineer-set-javelin-rank-4.webp) | When the Archer attacks, Set Javelin 4 lets the Javelineer strike first and reduces each arrow from 7 to 6 damage. |
| Pinpoint Throw R4 | [MP4](../media/javelineer-pinpoint-throw-rank-4.mp4), [WebM](../media/javelineer-pinpoint-throw-rank-4.webm), [WebP](../media/javelineer-pinpoint-throw-rank-4.webp) | With no adjacent enemy at turn start, Pinpoint Throw 4 raises the opening throw from 50% to 70%. The spare enemy blocks the bonus in the first take. |
| Javelin Quiver R4 | [MP4](../media/javelineer-javelin-quiver-rank-4.mp4), [WebM](../media/javelineer-javelin-quiver-rank-4.webm), [WebP](../media/javelineer-javelin-quiver-rank-4.webp) | Javelin Quiver 4 adds two damage per throw and two throws: 10 x 2 becomes 12 x 4. |

## Exact assertions

- **Kite, R0 vs R4.** The Javelineer starts at `(16,19)` and spends all five moves to reach `(16,24)` on grass. It has one attack left. At `(16,25)`, the melee-only Northeast Revenant takes two 10 HP hits (36 to 26 to 16 HP) and cannot reply. The Javelineer stays at 39 HP. The stock sidebar shows 0/5 MP after the attack at R0 and 4/5 MP at R4. The engine reports zero attacks left in both takes. Clicking the four-hex retreat to `(16,20)` leaves the R0 hero at `(16,24)`. The R4 hero follows the native preview and arrives with zero moves and zero attacks left.
- **Set Javelin, R0 vs R4.** The rework Archer attacks from `(16,24)` against the Javelineer at `(16,25)`, both on grass. The unforced forecast changes from bow `7 x 3` to `6 x 3` (both 60%). The javelin reply stays `10 x 2` at 60%. `A` is an Archer hit; `D` is a Javelineer hit. R0: `ADADA`, damage `7,10,7,10,7`; the Javelineer ends at 18/39 HP. R4: `DADAA`, damage `10,6,10,6,6`; the Javelineer ends at 21/39 HP. The Archer ends at 16/36 HP and zero attacks in both. The first native damage number appears on the Javelineer at R0 and on the Archer at R4. No melee combat or out-of-range reply is staged.
- **Pinpoint Throw, R4 vs R4.** Click stock End Turn for both local human sides without moving either combatant. At the Javelineer's turn 2 refresh, it is at `(16,23)` with five moves and one attack. The control has a Revenant at `(15,23)` and `cp_pinpoint_ready` is false. The result has no adjacent enemy and `cp_pinpoint_ready` is true. Move to the same grass hex `(16,24)` in both takes. The spare stays in place. The Archer is on the same forest hex `(16,25)` at the same time of day. The stock forecast is `10 x 2` at 50% vs 70%, with the same `7 x 3` bow reply at 60%. Neither take accepts the attack or forces hit chance.
- **Javelin Quiver, R0 vs R4.** Both sides stay on grass. Javelineer at `(16,24)` against Archer at `(16,25)`: `10 x 2` vs `12 x 4` at the same 60% hit chance. The bow reply is `7 x 3` at 60% in both. Neither take accepts the attack or forces hit chance.

## Reproduce

Run from the repository root in Fish. Use Python 3, Git, tar, Xvfb, xdotool, Wesnoth 1.18.8, and FFmpeg with `x11grab`, `libx264`, `libvpx-vp9` and `libwebp`. Set `ff` to the full FFmpeg path if the default lacks `x11grab`.

```fish
set ff ffmpeg
set run (mktemp -d /tmp/crownstone-jav.XXXXXX)
for case in kite set-javelin pinpoint-throw javelin-quiver
    env PYTHONDONTWRITEBYTECODE=1 python3 clanker/capture/javelineer-proof.py \
        --case $case --ffmpeg $ff $run/$case; or break
end
```

[The driver](javelineer-proof.py) archives the pinned inputs, copies [the fixture](javelineer-proof.lua), and applies only capture setup to the staged scenario. It does not use dirty gameplay inputs. Every take starts a new engine and Xvfb display with its own preferences, cache, profile and logs. The scenario keeps its native combat, movement and refresh events. The fixture removes match units and stages the witnesses on two human sides before waves can appear. It buys ranks through progression. Both combat cases guarantee ranged hits only in `pre attack`, after the stock forecast closes. It does not change damage, strike counts, HP, resistance or animations. Forecast-only takes never add that fixture. There are no overlays or synthetic combat effects in the encodes.

Each `control/` and `result/` directory contains `capture-inputs.txt`, `wesnoth.log`, `raw.mp4` and stock GUI snapshots. The engine logs the board, ranks and exact values, then emits one `JAVELINEER PASS` per take. Each case was repeated with fresh profiles and displays. The native log traces through `PASS` matched between runs. To check a repeat, set `repeat` to the root of a second run:

```fish
for case in kite set-javelin pinpoint-throw javelin-quiver
    for take in control result
        diff -u (awk '/^JAVELINEER /{print} /^JAVELINEER PASS$/{exit}' $run/$case/$take/wesnoth.log | psub) \
            (awk '/^JAVELINEER /{print} /^JAVELINEER PASS$/{exit}' $repeat/$case/$take/wesnoth.log | psub)
    end
end
```

## Review

Both encodes retain the native grid, turn marker, attack dialog and unit sidebar. Frame checks in the supplied media:

| Clip | Seek points (seconds) |
| --- | --- |
| Kite | 17: control 0/5 MP. 40: R4 4/5 MP. 42: native retreat preview. 44: movement. 47: arrival at `(16,20)`. |
| Set Javelin | 9.40: first hit is 7 on the Javelineer. 25.20: first hit is 10 on the Archer. Both takes pause on the Javelineer's final HP. |
| Pinpoint Throw | 17: adjacent-enemy forecast at 50%. 31: safe-start forecast at 70%. Both start boards and the native turn change precede their forecasts. |
| Javelin Quiver | 6: 10 x 2 forecast. 14: 12 x 4 forecast. |

All eight videos decoded end to end and all four posters decoded. No game, page or network connection is required:

```fish
for file in clanker/media/javelineer-*.{mp4,webm,webp}
    $ff -v error -xerror -i $file -f null -; or break
end
```
