# #278: Hero rework loopback verification

> Historical record from the opt-in hero rework trials.

**Result:** Pass for the tested opt-in path on Wesnoth 1.18.8, before and after the fixed-art integration. Both human peers and playback of the host save matched in each run, with 25 baseline checkpoints and 32 post-art checkpoints. No gameplay or synchronization defect was reproduced. This does not approve enabling the rework in standard matches.

## Ghost Step delta (#313)

**Pass for the tested rank 2 to 3 transition and movement under visible enemy control.** Tested `868395bf902ac455483cee799b3bd00e78064080` from a fresh read-only Git export (archive SHA-256 `473359291412f5ff89ac6534a5a18f530e3b678505ab9f2a60a84819e6810a40`). Two stock Wesnoth 1.18.8 GUI clients, `CP278GhostA` and `CP278GhostB`, played human sides on Wesnothd at `127.0.0.1:15280` in a private loopback-only namespace. Only the private fixture opted in.

1. Drafted Duelist against Vanguard. The fixture placed them in a flat corridor on turn 2, exposed the level-1 Vanguard at `(14,9)`, and used the normal progression API to buy Ghost Step 1 and 2 with seeded XP. Both peers recorded 8/8 movement, vision 8, and no Skirmisher. The stock preview showed turn stops on the route to `(13,11)`; engine reach excluded that goal this turn. A native click from `(13,8)` to the first controlled hex `(13,9)` left 0/8 movement on both peers.
2. A synced fixture menu reset Duelist to the same start with 8/8 movement and supplied 14 XP. The human owner selected Ghost Step 3 in the normal rank-up dialog. Both peers recorded 6/6 movement, vision 6, and native Skirmisher. The fixture did not set those stats or the ability.
3. The stock preview now showed the goal reachable in the same turn with 3 movement left. A native click moved Duelist through both controlled hexes to `(13,11)` with 3/6 movement. Both peers agreed at move completion and turn end. Host-save replay (`CP278-ghost-T2.gz`, `--with-replay`) reproduced all six synced checkpoints without another choice. No runtime error or out-of-sync report occurred.

Evidence: `/tmp/claude-1000/cp278-ghost.Civo6d/`. See `fixture/Crownstone_278.cfg`, `evidence/{A,B,replay}.checkpoints`, `evidence/rank3-selected.png`, and `evidence/rank{2,3}-goal-hover.png`. All three checkpoint files have SHA-256 `0af8780c2d25de9384fd2977ffe4798cf1a7a66e4006d56cae854ccb190a786a`.

**Coverage limits:** The [engine and GUI acceptance](hero-rework-verification.md#duelist) already covers the full rank range, previews and movement, terrain detours and blockage, fog, dawn, and concealment. This loopback adds synchronized rank 2 to 3 purchase and native movement against one visible enemy, plus replay. It does not repeat rank 0, 1, or 4 movement, cliff detours, fog clearing during movement, the dawn transition, or rank-4 forest and village concealment and reveal in multiplayer. It does not repeat the comprehensive shop and combat run below or approve standard-match enablement.

## Post-art repeat

Tested `f7ab6f48e6a998010f57e1643ab8a0282de69cdb`, which contains fixed-art integration `6e2599e` and the scoreboard update `ccf4e2f`. The fresh read-only Git export had archive SHA-256 `bd151671a0d8bd22db89a101ee0597a9eaf9b69f8c1604ad85c1cd2c52dbedb5`. Two separate human GUI profiles, `CP278ArtA` and `CP278ArtB`, used Wesnothd on `127.0.0.1:15279` in a private loopback-only namespace. Only the private fixture opted in.

- **Draft and shop:** Javelineer and Pyromancer picks matched on both clients. Draft previews showed the stock Javelineer and Red Mage sprites. Both peers recorded those same standing images on the map. Blade cost 24 gold and raised raw damage from 10x2 to 12x2. Wooden Shield cost 20 gold and raised maximum HP from 33 to 36.
- **Rank 1 and native combat:** The first exchange gave both heroes enough XP. Side 1 picked Javelin Quiver 1, then side 2 picked Ember Brand 1 while defending on side 1's turn. Escape did not dismiss either prompt. In the return exchange, native javelin retaliation dealt 12 per hit. Two landed fireballs dealt 8 each and applied one Ember Brand tick, not two. The next refresh took Javelineer from 23/39 to 20/39 HP and cleared the burn. Both displays showed the Red Mage casting and the javelin retaliation in the fight.
- **Rank 10 and native combat:** After the turn-4 burn checkpoint, a synced fixture menu bought Kite 1-4 and Set Javelin 1-4 through normal progression purchases. It then supplied the XP for the mandatory rank-10 dialog without setting art or variation. Side 1 chose Javelin Quiver 2. Both peers went from rank 9, level 1, 28/28 XP, `cp_rework_0` to rank 10, level 2, 0/30 XP, `cp_rework_10`. Both recorded `units/human-loyalists/javelineer.png` before and after the transition. A third native exchange showed the same Javelineer art in combat; the forecast was 12x3 after shield resistance and the first landed strike dealt the remaining 12 HP.
- **Replay:** Loaded `CP278-art-T4.gz` with `--with-replay` after the third exchange. All 32 normalized checkpoints matched both live clients without repeating choices. Each checkpoint file has SHA-256 `19abd30df977796fb4af2425f8caf354162d7d7c3579e70c1cec2316cc4cfc8c`. No client runtime error or out-of-sync report occurred.

Local evidence: `/tmp/claude-1000/cp278-art.yp7F6N/`. See `evidence/{A,B,replay}.checkpoints`, `evidence/draft-{jav,pyro}.png`, `evidence/mandatory-defender-B.png`, `evidence/mandatory-rank10-A.png`, and `evidence/turn{3,4}-sheet-{A,B}.jpg`. The server log records both human assignments. The repeat covers the requested art checkpoint on Javelineer only; it does not cover rank 20, other heroes' rank transitions, respawn, reconnect, or a full match. No further repeat is needed for the tested revision and scope.

## Baseline run

## Revision and setup

- Tested `ae5ab320262888acafce9cf4705e672e8b6a3fa1`, exported with `git archive` and made read-only before starting the game. Neither client loaded the working tree. The archive SHA-256 was `f5d9c982167f852be82565ff3c3e41cbed13500d59a38cdc23e689dc075610de`.
- Two independent GUI profiles, `CP278A` and `CP278B`, connected to Wesnothd on `127.0.0.1:15278` in a private loopback-only network namespace. The server recorded the 1.18.8 handshake, both human side assignments, and the start of `Crownstone_278` with `Crownstone_Pass_Era`, fog on, and shuffling off.
- A separate 1v1 fixture used the committed map, match macros, and Lua. It set `cp_hero_rework=yes` in prestart. On turn 3 it placed both heroes on adjacent hexes `(13,9)` and `(14,9)`, exposed the arena, and set both to 9/10 XP. It restored their HP once before the second exchange. It did not supply draft or upgrade choices, buy items, set hit rolls, grant combat XP, or apply combat damage. The public scenarios and shared code were not changed.

## Live protocol and evidence

| Step | Result on both peers |
| --- | --- |
| Turn 1: draft Javelineer on side 1, then Pyromancer on side 2. | Both clients recorded the same hero type and position for each choice, `rework=true`, rank 0, and 0/10 XP. |
| Turn 2: open Fountain Shop from each hero's starting hex and buy into slot 1. | Javelineer's Blade cost 24 gold (30 to 6) and raised raw javelin damage from 10x2 to 12x2. Pyromancer's Wooden Shield cost 20 gold (30 to 10) and raised maximum HP from 33 to 36. Current HP stayed at 33 on purchase. |
| Turn 3, side 1: initiate native javelin combat against Pyromancer. | A javelin hit dealt the forecast 11 damage with the shield. Surviving combat awarded the last XP to both heroes. The attacker owner chose Javelin Quiver 1. The defender owner then chose Ember Brand 1 **during side 1's turn**, not at the defender's refresh. The other peer waited while each owner chose. Escape left the mandatory dialog open on both owners. Both choices matched on both peers: rank 1, 0/12 XP. |
| Turn 3, side 2: initiate native fireball combat against Javelineer. | Javelin Quiver plus Blade gave 13x2 raw damage. Both landed retaliations dealt the forecast 12 damage each through Wooden Shield. One fireball landed for 8 damage and applied Ember Brand for one tick of 3 damage, with the side-2 hero as source. |
| Turn 4, side 1: let the native turn refresh run. | Javelineer went from 31/39 to 28/39 HP and the burn cleared. |
| Replay: load `CP278-live-T4.gz` with `--with-replay` and play through turn 4. | All 25 normalized `CP278` checkpoints matched both live clients without repeating any choices. No client runtime error or out-of-sync report occurred. |

Raw logs, screenshots, fixture source, the host save, and the server replay are local to `/tmp/claude-1000/cp278.OE2x0H/`. See `evidence/A.checkpoints`, `evidence/B.checkpoints`, and `evidence/replay.checkpoints`. Each has SHA-256 `e02bb52e4c6e6abe442615698116c7b137d35111b84931a1756c4c900409e2d7`. The defender prompt is `evidence/mandatory-defender-B.png`; the follow-up forecast is `evidence/second-forecast.png`. Playback used the host save, not the server replay.

## Limits and repeat

- This was one staged 1v1, two heroes, two rank-1 branches, two purchases, and two nonlethal attacks. It did not cover later ranks, the other heroes or branches, multi-hit Ember Brand behavior, kills and respawns, other shop transactions, network reconnect, a resumed multiplayer save, or a full match. Standard matches were not played as a live control and remain opt-out by their existing configuration.
- Art integration `6e2599e` landed after the baseline export. The post-art repeat above covers the requested fixed-art and rank-10 checks.
