# #278: Hero rework loopback verification

**Result:** Pass for the tested opt-in path on Wesnoth 1.18.8. Both human peers and playback of the host save produced the same 25 synced checkpoints. No reproducible gameplay or synchronization defect was observed in this run. This does not approve enabling the rework in standard matches.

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
- **Repeat on the integrated revision before release.** Art integration `6e2599e` landed after the export and changed hero selection, progression's variation handling, and animations. Repeat the two-peer draft, offensive and defensive rank-up, shop, combat, and replay checks on a fresh export. Check the fixed art in draft, on the map, and during combat on both peers. Add a rank 10 or 20 checkpoint to check that progression does not change the sprite or break its animations.
