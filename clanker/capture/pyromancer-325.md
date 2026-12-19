# Pyromancer capture proofs (#325)

These four clips fill four branch/rank pairs from the [proof plan](proof-plan-324.md). Fireburst already has R1-R5 footage. These clips cover R4 only; the R0 takes are controls, not additional purchasable ranks.

| Media stem in `clanker/media/` | Caption | Engine evidence |
| --- | --- | --- |
| `cinderfield-rank-4` | The first enemy to enter the struck hex takes 8 fire damage. The next enemy enters unharmed. | The fireball leaves the target at 28/36 HP and arms a field at (16,23) with 8 base damage. After the opposing refresh and the target's exit, the first entrant goes from 36 to 28 HP and consumes the field. The second stays at 36 HP. |
| `ember-brand-rank-4` | The branded Archer takes 5 damage on each of its next two turns. The unhit Archer takes none. | After the 8 HP opening hit, the target goes from 28 to 23 to 18 HP. The identical witness stays at 36 HP. The burn counter clears on the second tick. |
| `backdraft-rank-4` | The first ranged reply that hits adds an 8-damage burst. The second reply gets no bonus, and the nearby Archer takes no damage. | R0 attacker HP: 36 to 28 to 20. R4 attacker HP: 36 to 20 to 12. Both takes land two 8-damage fireball replies; the adjacent witness stays at 36 HP. The clip shows R0 first, then R4. |
| `spellshield-rank-4` | Spellshield reduces the incoming fireball from 6 to 4 damage per strike. The bow still deals 8. | The native attack dialog shows fire and pierce at R0, then fire and pierce at R4. The fire resistance changes from 25% to 45%. The same attacker and defender hexes are used for each pair. |

## Reproduction

Run from the repository root in Fish. Use an FFmpeg build with `x11grab`, H.264, VP9, and WebP support.

```fish
set ff ffmpeg
set run (mktemp -d /tmp/cp325-pyromancer.XXXXXX)
python3 -B clanker/capture/pyromancer-325.py --ffmpeg $ff $run
```

The driver stages the committed `cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e` inputs for each take. The Lua fixture buys ranks with progression XP. It removes the original units and uses local human sides 1 and 2, the stock theme and grid, a flat grass stage, and fixed afternoon. It preserves match combat, movement, and refresh events. The GUI receives real clicks for attacks, movement, forecast dialogs, and End Turn. The damage cases use only strike count and chance controls; Spellshield uses neither. Cinderfield entrants have stock Skirmisher to keep the route open past the caster's zone of control. Cinderfield has no native pre-entry marker at this revision. The empty hex and native damage are visible; the log proves when the field is armed and consumed.

Each take has a private profile, Xvfb display, `capture-inputs.txt`, raw capture, and `wesnoth.log`. Look for one `PYRO PASS` per take and no engine errors. The published MP4 and WebM are silent encodes of the same native footage. The WebP is the first frame. All 12 files decoded without errors. No synthetic labels or effects are added. Two fresh runs per take produced identical `PYRO` evidence, with one `PASS` per take. Frame checks showed the native grid, both burn ticks, both Cinderfield entries, the matched Backdraft replies, and all four Spellshield forecasts.
