# Combat forecast and auras

The native attack forecast, the sidebar resistances, and the real strikes use the same values. Wesnoth 1.18 calculates all three from weapon specials and abilities. Crownstone Pass puts hero auras and item damage in those specials. Lua does not change unit stats during combat. It only stores aura values and the Steady Aim hit count (`cp_steady_hits`) in unit variables.

## Auras

`lua/combat_auras.lua` adds the hidden object `cp_combat_auras` to each hero and creep. The object holds these WFL effects. Only the two tower effects have names:

| Effect | Type | Applies |
| --- | --- | --- |
| `cp_aura_damage_offense`, `cp_aura_damage_defense` | `[damage] add` | Creep-only item damage, Steady Aim, Shock, Woodland Marksman, Leadership, Lance Charge, Winter Dread. On offense against a hero: Intercept |
| `cp_aura_accuracy_offense`, `cp_aura_accuracy_defense` | `[chance_to_hit] add` | Aimed Shot (offense only), Good Fortune, Guiding Light, Pinpoint Throw, Blinding Light |
| `cp_structure_damage` | `[damage] add` | 25% damage against towers (minimum 1). For heroes only against a guarded tower, named **Guarded (25%)** |
| `cp_tower_exposed` | `[damage] add` | Heroes only: full damage against an exposed tower, named **Exposed (100%)**. Barracks and the Crownstone always take full damage |
| `cp_rework_physical`, `cp_rework_magical` | `[resistance]` abilities | Formation, Guard Aura, Rime Armor, Beacon, and the Searing Heat penalty |

`traits.auras()` in `lua/hero_traits.lua` is the reference rule. The WFL formulas must give the same values. The smoke test compares them field by field.

The unnamed effects do not show in the unit panel. The tower effects set an empty `name_inactive`, so the panel shows only the active one in the attack forecast. A tower is guarded while a hero or lane creep (not a camp creep) of its team is on the map within 3 hexes of it (`auras.GUARDED_FORMULA`). The check reads live positions with no fog, so the status changes when the last defender leaves or dies, and needs no saved state. The forecast includes auras from fogged or hidden enemy sources. It does not show which unit is the source.

### Live values and the combat snapshot

- Before combat, the formulas read live positions. The forecast for a move-and-attack uses the attack-from hex, because the engine moves the unit there for the preview.
- At `pre attack`, `cp_pre_attack` stores the aura values of both units in `cp_combat_snapshot` and `cp_snap_<field>` unit variables. During that combat, the formulas read only the snapshot. A source that dies, moves away, or arrives does not change the running combat.
- At `attack end`, `cp_attack_end` clears the snapshot. The live values apply again.
- Respawn clears all combat state and removes `cp_battle_effects` and `cp_shock_strike` objects from older versions.

### Rounding

The damage special computes the weapon damage in this order. Each step drops the fraction.

1. Flat: weapon damage, plus creep-only item damage against creeps, plus Steady Aim rank times the hit count (Archer, offense).
2. Percentages, each `value + max(1, value * percent / 100)` when the percent is above 0: Shock (5% per rank, Shieldbearer), Woodland Marksman (5% per rank, Archer on forest, offense), Leadership.
3. Lance Charge and Winter Dread together: `max(1, value * (4 + Lance Charge) * (100 - Winter Dread) / 400)`. The attacker's Lance Charge rank counts for both units.
4. Intercept: on a hero's attack against a hero, the special removes the share that an adjacent Vanguard takes. During combat it reads the exact split from `cp_intercept_base`.

The engine then applies time of day and resistance with normal Wesnoth rounding.

Item damage and other `add` specials apply before the multiplier.

### Hit chance

The order is:

1. Aimed Shot (Archer): `max(base, min(90, base + 10 * Aimed Shot))`.
2. Good Fortune, Guiding Light and Pinpoint Throw (5% per rank, Javelineer) together: `max(value, min(90, value + bonus))`.
3. Blinding Light: `min(value, max(20, value - penalty))`.

On defense, the same order applies without Aimed Shot. Neither limit moves a hit chance that is already beyond it. Guiding Light counts only for allied heroes other than the Lightkeeper that placed the mark.

## Item damage

`shop_effects.refresh()` adds flat item damage and extra strikes to the hero's weapon with an `[effect] apply_to=attack`. Sword items change only physical weapons and staff items only magical weapons. These bonuses apply on offense and retaliation, before percentage multipliers. Bow damage is a creep-only `add` in the aura damage special. A `[dummy]` special named **Creep hunter** describes it. Daze, Slow, Pin, and Harvest Cleave apply only on offense.

## Strike-dependent effects

These effects change between strikes. The forecast shows only the next strike.

- **Steady Aim**: when the Archer initiates combat, each hit adds 1 to the hit count. Each later strike deals the Steady Aim rank times the count as flat damage. A miss or the end of combat resets the count. Shock is a percentage, so it does not change between strikes.
- **Critical hits**: hero and item critical chances add, up to 100%. Critical hits work only against heroes and creeps. Each landed strike rolls once, on offense and retaliation. A critical hit doubles the strike against the primary target only. Splash, Ember Brand, Cold Snap, and vampirism use the non-critical damage. Critical Strike gives 10% per rank, so rank 5 (Killing Frenzy) gives 50%. The forecast does not include critical hits.

A kill by a critical hit pays the normal kill XP once. A hero kill pays 8 XP at levels 0-9, 16 XP at levels 10-19, and 24 XP at levels 20-21. `unit.level` shows the hero level, so `progression.xp_level()` gives the XP level. At `attack end`, Lua replaces the native XP award with the award for that XP level.

## Secondary damage

Sweeping Spear, Chain Arrow, Fireburst, Aftershock, and Javelin Fan hit other units with Lua:

1. Raw damage is the non-critical strike damage before the primary target's resistance. It includes time of day, Leadership and Winter Dread. Creep-only bow damage is in the raw damage only for creep victims.
2. Each extra victim takes `max(1, floor(raw * scale / 100))`, then its own resistance, rounded to the nearest integer and at least 1.
3. Splash never hits structures, never rolls a critical hit, and never heals by vampirism. Chain Arrow keeps 70% of the previous raw damage on each jump.

The victim's resistance is its live defending resistance. Formation, Guard Aura, Rime Armor, Beacon, Searing Heat, skills and items count.

## Old saves

Units created before this change have no `cp_combat_auras` object. Heroes get it when they respawn, and creeps get it when they spawn. On load, `hero_progression.lua` maps removed skills to their replacements, and the shop maps removed items to the items that replaced them.

## Tests

`tests/combat_forecast.lua` runs from the smoke test. It checks:

- WFL and Lua aura values for allies, enemies, creeps, and neutral units.
- Forecast, in-combat values, and every real strike for both units, with all auras active.
- Move-and-attack previews, and a source that dies or arrives during combat.
- Hit chance limits for Aimed Shot, Good Fortune, Guiding Light, Pinpoint Throw, and Blinding Light.
- Creep damage against heroes, and creep retaliation.
- Steady Aim strikes, the Critical Strike description, and 8 XP for both critical and native kills.
- Secondary damage with Guard Aura on the victim.
- Unchanged unit stats and no combat state after combat or respawn.

`tests/combat_rules.lua` also runs from the smoke test. It checks the section 5 rules of [the rework spec](hero-item-rework-spec.md) in real synced fights: the full attack profile with items on offense and retaliation, Parry, Searing Heat, Intercept, Cold Snap, Guiding Light, item control, guarded and exposed tower damage, and migration. `tests/scoreboard.lua` checks the assist pool.
