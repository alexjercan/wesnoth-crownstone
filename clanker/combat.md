# Combat forecast and auras

The native attack forecast, the sidebar resistances, and the real strikes use the same values. Wesnoth 1.18 calculates all three from weapon specials and abilities. Crownstone Pass puts hero auras and item damage in those specials. Lua does not change unit stats during combat. It only stores aura values and the Shock streak in unit variables.

## Auras

`lua/combat_auras.lua` adds the hidden object `cp_combat_auras` to each hero and creep. The object holds four unnamed WFL effects:

| Effect | Type | Applies |
| --- | --- | --- |
| `cp_aura_damage` | `[damage] multiply` | On offense: Leadership, Winter Dread, and the defender's Frost Ward |
| `cp_aura_accuracy_offense` | `[chance_to_hit] add` | On offense: Steady Aim, Good Fortune, the defender's Sanctuary, Blinding Light |
| `cp_aura_accuracy_defense` | `[chance_to_hit] add` | On defense: the attacker's Sanctuary |
| `cp_aura_resistance` | `[resistance]` ability | Always: Formation and Guard |

`traits.auras()` in `lua/hero_traits.lua` is the reference rule. The WFL formulas must give the same values. The smoke test compares them field by field.

The effects are unnamed, so the unit panel does not list them. The forecast includes auras from fogged or hidden enemy sources. It does not show which unit is the source.

### Live values and the combat snapshot

- Before combat, the formulas read live positions. The forecast for a move-and-attack uses the attack-from hex, because the engine moves the unit there for the preview.
- At `pre attack`, `cp_pre_attack` stores the aura values of both units in `cp_combat_snapshot` and `cp_snap_<field>` unit variables. During that combat, the formulas read only the snapshot. A source that dies, moves away, or arrives does not change the running combat.
- At `attack end`, `cp_attack_end` clears the snapshot. The live values apply again.
- Respawn clears all combat state and removes `cp_battle_effects` and `cp_shock_strike` objects from older versions.

### Rounding

The damage multiplier is `(100 + Leadership) * (100 - max(Winter Dread, Frost Ward)) / 10000`. The engine keeps two decimal places of a multiplier and truncates the modified base damage. Then it applies time of day and resistance with normal Wesnoth rounding.

Item damage and other `add` specials apply before the multiplier.

### Hit chance

On offense the order is:

1. Steady Aim (Archer): `max(50, min(90, base + 10 * Aimed Shot))`.
2. Good Fortune: `min(90, value + Fortune)`, only when Fortune is above 0.
3. Sanctuary or Blinding Light, the larger one: `max(20, value - penalty)`, only when the penalty is above 0.

On defense, only the attacker's Sanctuary applies, with the same 20% floor.

## Item damage

`shop_effects.refresh()` adds flat item damage and extra strikes to the hero's weapon with an `[effect] apply_to=attack`. Sword items change only physical weapons and staff items only magical weapons. These bonuses apply on offense and retaliation, before percentage multipliers. Bow damage is a creep-only `add` in the aura damage special. A `[dummy]` special named **Creep hunter** describes it. Daze, Slow, Pin, and Harvest Cleave apply only on offense.

## Strike-dependent effects

These effects change between strikes. The forecast shows only the next strike.

- **Shock**: each consecutive hit adds the Shock rank to the next strike. A miss or the end of combat resets the streak. The engine reads `cp_shock_chain` after each strike, so each strike uses the correct value. The special description says that the forecast shows the next strike only.
- **Critical hits**: hero and item critical chances add, up to 100%. Critical hits work only against heroes and creeps. Each landed strike rolls once, on offense and retaliation. A critical hit doubles the strike against the primary target only. Splash, Burn, Cold Snap, and vampirism use the non-critical damage. Critical Strike gives 10% per rank, so rank 5 (Killing Frenzy) gives 50%. The forecast does not include critical hits.

A kill by a critical hit pays the normal kill XP once. A hero kill pays 8 XP at levels 0-9, 16 XP at levels 10-19, and 24 XP at level 20. `unit.level` shows the hero level, so `progression.xp_level()` gives the XP level. At `attack end`, Lua replaces the native XP award with the award for that XP level.

## Secondary damage

Sweeping Spear, Chain Arrow, Fireburst, Aftershock, and Javelin Fan hit other units with Lua:

1. Raw damage is the non-critical strike damage before the primary target's resistance. It includes time of day, Leadership, Winter Dread, and the primary target's Frost Ward. Creep-only bow damage is in the raw damage only for creep victims.
2. Each extra victim takes `max(1, floor(raw * scale / 100))`, then its own resistance, rounded to the nearest integer and at least 1.
3. Splash never hits structures, never rolls a critical hit, and never heals by vampirism. Chain Arrow keeps 70% of the previous raw damage on each jump.

The victim's resistance is its live defending resistance. Formation, Guard, Steadfast, Brace, Conditioning, and items count. The victim's Frost Ward and Sanctuary do not count, because they change only the strikes of a combat.

## Old saves

Units created before this change have no `cp_combat_auras` object. Heroes get it when they respawn, and creeps get it when they spawn. On load, `hero_progression.lua` maps removed skills to their replacements, and the shop maps removed items to the items that replaced them.

## Tests

`tests/combat_forecast.lua` runs from the smoke test. It checks:

- WFL and Lua aura values for allies, enemies, creeps, and neutral units.
- Forecast, in-combat values, and every real strike for both units, with all auras active.
- Move-and-attack previews, and a source that dies or arrives during combat.
- Hit chance limits for Steady Aim, Good Fortune, Sanctuary, and Blinding Light.
- Creep damage against heroes, and creep retaliation.
- Shock strikes, the Critical Strike description, and 8 XP for both critical and native kills.
- Secondary damage with Guard and Frost Ward on the victim.
- Unchanged unit stats and no combat state after combat or respawn.

`tests/combat_rules.lua` also runs from the smoke test. It checks the section 5 rules of [the rework spec](hero-item-rework-spec.md) in real synced fights: the full attack profile with items on offense and retaliation, Parry, Searing Heat, Intercept, Cold Snap, Guiding Light, item control, and migration. `tests/scoreboard.lua` checks the assist pool.
