# Duelist capture proofs (#326)

These five clips cover the missing Duelist rows in [proof plan #324](proof-plan-324.md). For the new Critical Strike R4 proof and recaptured Riposte R4 proof, see [#368](martial-feedback-368.md). Each clip shows the control first, then the result on a fresh board. Use the same stem for the silent H.264 MP4, silent VP9 WebM and WebP poster in [`clanker/media/`](../media/). No page, network connection or script is needed to play the video files.

| Media stem | Ranks and order | Suggested caption |
| --- | --- | --- |
| [`duelist-ghost-step-rank-3-zoc`](../media/duelist-ghost-step-rank-3-zoc.mp4) | Ghost Step 2, then 3 | Rank 2 stops beside the Vanguard. Rank 3 ignores enemy zones of control and reaches the far hex with 5 of 8 moves left. |
| [`duelist-ghost-step-rank-4-concealment`](../media/duelist-ghost-step-rank-4-concealment.mp4) | Ghost Step 3, then 4 | From the blue side, the Duelist is visible in the forest at rank 3 but hidden at rank 4. The blue scout reveals the Duelist when it moves adjacent. |
| [`duelist-riposte-rank-4`](../media/duelist-riposte-rank-4.mp4) | Riposte 4 in both takes: reply hits, then reply misses | The first saber hit deals 6 damage in both takes. After a missed reply, the second hit deals 10 instead of 6. |
| [`duelist-flurry-rank-4`](../media/duelist-flurry-rank-4.mp4) | Flurry 0, then 4 | The saber forecast rises from 6 damage with 4 strikes to 8 damage with 6 strikes. |
| [`duelist-evasion-rank-4`](../media/duelist-evasion-rank-4.mp4) | Evasion 0, then 4 | On flat ground, the Duelist's defense rises from 40% to 80%. The incoming hit chance drops from 60% to 20%. |

## Reproduce

Run from the repository root in Fish. Use Wesnoth 1.18.8, Python 3, Git, tar, Xvfb, xdotool and FFmpeg with `x11grab`, `libx264`, `libvpx-vp9` and `libwebp`.

```fish
set ff ffmpeg # Use the full binary path if the default lacks x11grab.
set run (mktemp -d /tmp/duelist-record.XXXXXX)
set repeat (mktemp -d /tmp/duelist-repeat.XXXXXX)
python3 -B clanker/capture/duelist-proof.py --ffmpeg $ff $run
python3 -B clanker/capture/duelist-proof.py --capture-only --ffmpeg $ff $repeat
```

Use `--case STEM_WITHOUT_DUELIST_PREFIX` to record one pair. `--capture-only` keeps raw recordings and skips the final encodes. The [driver](duelist-proof.py) uses `git archive`. Ghost Step uses the private compact scenario from `HEAD` by default; pass `--ghost-step-ref` to select another revision or tree with the #332 rules. Critical Strike R4 uses `HEAD` by default. Flurry, Evasion and the original Riposte capture use `cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e` by default. Pass `--ref` to select the non-Ghost Step gameplay revision. Each take gets its own profile, cache, Xvfb display, `capture-inputs.txt`, raw video, GUI stills and `wesnoth.log`. It saves none of these to the working tree. Only files in `$run/media/` are candidates for `clanker/media/`.

The [fixture](duelist-proof.lua) adds capture events only to the staged 1v1 scenario. It removes the initial units, starts at turn 2 (morning) and uses the normal scenario refresh and combat events with two local human sides. There are no waves, AI turns, towers or other units on the board. The Duelist starts at `(14,7)` and buys the specified rank with the normal progression cost and purchase function. Other branches stay at rank 0. The video keeps the 1280x800 GUI, native hex grid and sidebar. The only edits are a short trim at the start of each take, the cut from control to result and 80% playback speed for Riposte.

## Exact checks

- **Ghost Step 2/3:** Grass corridor `(14,7)` through `(14,10)` with chasms on the sides. The visible enemy Vanguard at `(15,9)` controls `(14,8)` and `(14,9)`. Each entered corridor hex costs 1. Native reach at rank 2 is 0 moves at `(14,8)` and does not include `(14,10)` this turn. At rank 3, native reach has 7 moves at `(14,8)` and 5 at `(14,10)`. Hover and click `(14,10)` in both takes. Rank 2 finishes at `(14,8)` with 0/8 moves; rank 3 finishes at `(14,10)` with 5/8. Both keep one attack.
- **Ghost Step 3/4:** Red Duelist on the same `Gg^Fds` forest at `(14,7)`. After the GUI End Turn button, blue Vanguard at `(14,9)` is the only blue scout. At distance 2, the forest hex is not fogged for blue in either take. The Duelist passes the blue visibility filter at rank 3 and fails it at rank 4. The blue player clicks `(14,8)`; the Duelist is then visible at both ranks. Blue reach previews 0 moves left on that hex against visible rank 3 and 4 moves against hidden rank 4. The actual scout ends with 0/5 moves and one attack at both ranks. Rank 4 displays the native `Ambushed!` label. HP stays 34 and 42.
- **Riposte 4:** The Duelist attacks an Orcish Warrior at `(14,8)` in melee from `(14,7)`. Limit both weapons to two strikes in both takes. Set the saber hit chance to 100%. Change only the Warrior's chance (100% or 0%); do not change damage, resistances or Riposte. Native events in attacker/defender order report `6,6,6,6` HP in the hit take and `6,0,10,0` HP in the miss take. Final Duelist/Warrior HP is `22/46` and `34/42`, respectively, from `34/58`. The Duelist has 0 moves and 0 attacks left. Both Riposte state variables are clear at attack end.
- **Flurry 0/4:** Native Attack Enemy dialog, Duelist at `(14,7)` against the same flat-ground Javelineer at `(14,8)`. The engine forecast is `6 x 4 at 60%` and `8 x 6 at 60%`. There is no melee reply. No hit chance or weapon override. Cancel each dialog; both combatants still have full HP and one attack.
- **Evasion 0/4:** Native Attack Enemy dialog, Javelineer at `(14,8)` against the same flat-ground Duelist at `(14,7)`. Native defense is `40%` and `80%`. The javelin forecast stays `12 x 2` and its hit chance falls from `60%` to `20%`. There is no ranged reply. No hit chance or weapon override. Cancel each dialog; both combatants still have full HP and one attack.

## Acceptance

In the original #326 capture, all ten takes passed once for the published media and once on new boards. Each `wesnoth.log` had exactly one `DUELIST PASS`, with matching `DUELIST` lines on repeat. Both video formats decoded end to end with FFmpeg `-xerror`. All five WebP posters decoded. Inspected frames from both video formats for the path and counters, the blue-side forest and native reveal, the saber's second `6` and `10` damage labels, and the four native attack dialogs. The WebP posters use the result takes.

For #332, all four Ghost Step takes passed on Wesnoth 1.18.8 with no Lua errors. The clips show the rank-2 stop at 0/8, the rank-3 arrival at 5/8, and the rank-4 reveal with 8/8 in the sidebar. Both formats decoded end to end and both posters decoded. Chromium played both formats from the [Duelist skill cards](../game-design.html#duelist-ghost-step) offline at 320 px.
