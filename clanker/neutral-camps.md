# Neutral camps

Crownstone Pass has 8 neutral forest camps, 4 for each side. The Northeast camps mirror the Southwest camps at (41 - x, 41 - y). Crownstone Lake has no camps. See [the map guide](map.md#neutral-camps) for the hexes and the ground.

## Files

- `units/camps.cfg`: the four camp creep types.
- `lua/camps.lua`: camp layout, first spawn, reset, respawn, and gold.
- `lua/camp_ai.lua`: the side 9 candidate action. Each camp creep attacks an enemy next to it, a hero first, then the lowest HP.
- `scenarios/Crownstone_Pass.cfg`: side 9 (`CP_NEUTRAL_CAMPS`) and the camp props.
- `scripts/generate_map.py`: camp ground and the camp markers.

## Side 9

Side 9 owns the camps. It has `team_name=neutral`, so it is an enemy of both teams. It is hidden, has no gold, fog, or recruits, and its turn comes after both armies.

## Camp creeps

All camp creeps are level 0, have 0 movement and no ZOC, and deal full damage to heroes. Each has the same chance to be hit on every terrain. Resistances are 0.

| Type | Camp | HP | Weapons | Defense | Gold | XP |
|---|---|---|---|---|---|---|
| `CP_Camp_Goblin` | 3 Goblins | 10 | 4-2 pierce, ranged | 40% | 2 | 4 |
| `CP_Camp_Bat` | 3 Bats | 10 | 4-2 blade, melee | 40% | 2 | 4 |
| `CP_Camp_Wolf` | 3 Wolves | 20 | 6-2 blade, melee | 50% | 3 | 4 |
| `CP_Camp_Gryphon` | 2 Gryphons | 30 | 6-3 blade, melee; 6-3 impact, ranged | 60% | 8 | 8 |

A full easy camp pays 6 or 9 gold and 12 XP. A full Gryphon camp pays 16 gold and 16 XP. `progression.xp_level` counts the Gryphon as level 1 for XP.

## Rules

- Camp creeps carry `cp_lane = "camp"`, so all creep rules apply: Creep hunter bow damage, critical hits, item creep gold, and creep last hits on the Team Scoreboard. `cp_camp` holds the camp ID.
- Only the killing hero gets gold and XP. There is no assist pool and no team reward. Kills by lane creeps, towers, or effects without a hero pay nothing.
- Camp kills add no chat line and no Match Log entry. A hero that dies to a camp creep gets a `Denied` line: `$victim died to a neutral`.
- Damage from a camp creep stops hero recovery, like hero and tower damage. Lane creep damage still does not.
- Lane creeps do not attack or chase camp creeps. The hero AI ignores them.
- **Reset:** at the start of side 9's turn, if no enemy unit is within 2 hexes of any camp hex, the camp's creeps recover to full HP.
- **Respawn:** all camps spawn at match start, so they are on the map from turn 1. Empty camps refill on a fixed clock: at the start of side 9's turns 10, 20, 30, and so on, each camp with no living creeps spawns in full on its fixed hexes. If a unit stands on any of its hexes, the camp waits for the next refill turn. A camp with living creeps never respawns, so creeps do not stack. A loaded save keeps its camps.

## Tests

- `tests/scenario_smoke.lua`:
  - 8 camps with 22 mirrored hexes, and no tower aura reaches a camp.
  - The camps are on the map from turn 1 with the correct types.
  - Reset with no enemy near, and no reset with an enemy 2 hexes away.
  - A camp creep attacks an adjacent enemy.
  - No respawn before turn 10, respawn on turns 10 and 20, and a blocked camp waits for the next refill turn.
  - The neutral `Denied` line.
- `tests/scoreboard.lua`:
  - Gold, XP, and last hit for a Wolf kill and a Gryphon kill.
  - No log line for a camp kill.
  - Camp retaliation stops hero recovery.
