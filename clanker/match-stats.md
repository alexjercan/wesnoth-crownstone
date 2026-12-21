# Match statistics

The scoreboard tracks one enrolled hero per player slot. Totals start at zero and persist through death and respawn. Empty slots have no row.

| Field | What counts |
| --- | --- |
| `rank` | Current hero level, from 0 to 20. The internal field name is `rank`. While the hero is dead, use the level in the respawn record. |
| `gold_earned` | Hero, creep, and structure bounties that actually pay out, plus positive turn-start gold income after upkeep. Starting gold, item sales and other refunds, ingredient credit, and test grants do not count. Spending and negative net income do not subtract from the total. |
| `hero_damage_dealt` | Effective HP removed from enrolled enemy heroes by this hero. Includes attacks, retaliation, critical bonus damage, area and chain hits, and scripted status or terrain abilities. Does not count damage to allies, self, creeps, or structures. |
| `damage_taken` | Effective HP removed from this hero by native strikes, scripted hits, tower pulses, or native poison. Includes enemy, allied, self, and source-less damage where those effects apply. Does not count non-damage HP changes such as expiring buffers, changing equipment, arbitrary HP edits, or scripted removal without a damaging hit. |
| `healing_done` | Effective HP restored by this hero's Restoration or Mend and item healing on allied heroes or creeps, and by explicit self-heals such as Vampirism and Second Wind. Fountain, terrain, resting, passive self-recovery (including recovery items), respawn, and buffer grants do not count. Cleansing alone does not count. |

Damage stops at the HP the target had before the hit. Damage absorbed by temporary HP counts, but granting or expiring that HP does not. Damage that is prevented or misses does not count. Burn and Cinderfield retain their caster for damage totals even if the caster is off the map. Cold Snap damage belongs to the triggering striker, as it does for the encounter's existing kill credit. Native poison does not retain a source. The counters do not change existing kill, assist, or bounty rules.

Healing cannot exceed the HP restored. When heals share a refresh, credit Restoration or Mend first, then adjacent item healing in map adjacency order, then uncredited passive recovery. This only splits credit; it does not change the heal or the existing choice of Restoration or Mend source.

## Data and verification

- `scoreboard.player_row(side)` returns a detached row for one enrolled slot, or `nil`. Use it for match results. `scoreboard.team_rows(viewing_side)` continues to return only the viewing player's team.
- Totals live in synchronized `cp_scoreboard.slot_*` WML variables. Missing counters in older saves read as zero; the game does not reconstruct past events. Rank comes from the live unit or saved respawn configuration. A pending native-drain sample exists only within an engine attack command; the measured total is stored before that command ends.
- Run `python3 scripts/test_scoreboard.py` to check the totals in Wesnoth and compare them against the engine's replay of the same match.
