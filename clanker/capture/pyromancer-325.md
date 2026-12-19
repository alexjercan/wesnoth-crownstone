# Pyromancer capture proofs (#325)

These four clips fill four branch/rank pairs from the [proof plan](proof-plan-324.md). Fireburst already has R1-R5 footage. These clips cover R4 only; the R0 takes are controls, not additional purchasable ranks.

| Media stem in `clanker/media/` | Caption | Engine evidence |
| --- | --- | --- |
| `cinderfield-rank-4` | A fire marks the armed hex. The first enemy to enter takes a red `-8` and the marker disappears. The next enemy enters unharmed. | The fireball leaves the target at 28/36 HP and arms a field at (16,23) with 8 base damage. After the opposing refresh and the target's exit, the first entrant goes from 36 to 28 HP and consumes the field. The second stays at 36 HP. |
| `ember-brand-rank-4` | The branded Archer has flames at its feet and a status with the tick count. Each of its next two turns starts with a red `-5`. The unhit Archer takes none. | After the 8 HP opening hit, the target goes from 28 to 23 to 18 HP. The identical witness stays at 36 HP. The burn counter clears on the second tick. |
| `backdraft-rank-4` | The first ranged reply shows the native `8`, then a fire flash and a separate red `-8`. The second reply gets no bonus, and the nearby Archer takes no damage. | R0 attacker HP: 36 to 28 to 20. R4 attacker HP: 36 to 20 to 12. Both takes land two 8-damage fireball replies; the adjacent witness stays at 36 HP. The clip shows R0 first, then R4. |
| `spellshield-rank-4` | Spellshield reduces the incoming fireball from 6 to 4 damage per strike. The bow still deals 8. | The native attack dialog shows fire and pierce at R0, then fire and pierce at R4. The fire resistance changes from 25% to 45%. The same attacker and defender hexes are used for each pair. |

## Reproduction

Run from the repository root in Fish. Use an FFmpeg build with `x11grab`, H.264, VP9, and WebP support.

```fish
set ff ffmpeg
set run (mktemp -d /tmp/cp325-pyromancer.XXXXXX)
python3 -B clanker/capture/pyromancer-325.py --ffmpeg $ff $run
```

The driver uses the committed `cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e` inputs by default. For the refreshed Cinderfield take, add `--case cinderfield --revision 77811d5 --poster-at 12 --save`. The Lua fixture buys ranks with progression XP. It removes the original units and uses local human sides 1 and 2, the stock theme and grid, a flat grass stage, and fixed afternoon. It preserves match combat, movement, and refresh events. The GUI receives real clicks for attacks, movement, forecast dialogs, and End Turn. The damage cases use only strike count and chance controls; Spellshield uses neither. Cinderfield entrants have stock Skirmisher to keep the route open past the caster's zone of control. The Cinderfield poster shows the armed fire after the original target moves away, before the first entrant consumes it.

Each take has a private profile, Xvfb display, `capture-inputs.txt`, raw capture, and `wesnoth.log`. Look for one `PYRO PASS` per take and no engine errors. The published MP4 and WebM are silent encodes of the same native footage. The WebP is the first frame except for the refreshed Cinderfield poster at 12 s. All 12 original files and all three replacement Cinderfield files decoded without errors. No synthetic labels or effects are added. Two original runs per take produced identical `PYRO` evidence, with one `PASS` per take. Frame checks showed the native grid, both burn ticks, both Cinderfield entries, the matched Backdraft replies, and all four Spellshield forecasts.

For #363, both encodes show the visible field before entry, then the red `-8` and disappearing marker. Native replay matched the refreshed take's `PYRO` lines. A separate local fog take kept the field armed, hid the fire during real side-2 fog, and showed it again on reveal. Smoke covered a miss, caster death, ally entry, overlap, consumption, and expiry. Raw evidence is under `/tmp/cinder-proof-363/`. No network match was run.

For #367, run the same driver in two fresh directories with `--revision a202476 --save --case ember_brand --poster-at 8` and `--revision a202476 --save --case backdraft --poster-at 16.33`. Poster timestamps are take-specific. The accepted Ember Brand poster shows the two-tick tooltip and the Backdraft poster shows the separate bonus flash and number. Both encoded formats show the native timing. The live and replay logs match for Ember Brand and both Backdraft ranks. Smoke also checks Brand refresh, pre-tick cleanse, lethal `-3`, and damage without a queued label under fog; Backdraft checks fire resistance, melee exclusion, and lethal `-1` with kill credit. Refresh, cleanse, fog and lethal edge cases are smoke evidence, not separate published takes. Raw evidence: `/tmp/elemental-proof-367/`.
