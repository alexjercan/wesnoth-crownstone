# Hero and item rework: verification

This report maps each item of section 5 of [the rework spec](hero-item-rework-spec.md) to its proof. Branch: `hero-item-rework`, not committed. Engine: Wesnoth 1.18.8.

All combat checks run real synced attacks with fixed rolls. The forecast is checked only where the item says so.

## How to run

```fish
nix develop --command python3 scripts/smoke_test.py
nix develop --command python3 scripts/smoke_test.py --hero-ai
nix develop --command python3 scripts/smoke_test.py --hero-rework
nix develop --command python3 scripts/smoke_test.py --compact-rework
nix develop --command python3 scripts/test_scoreboard.py
nix develop --command python3 scripts/test_economy_playtest.py
nix develop --command python3 scripts/test_utility_slot_playtest.py
nix develop --command python3 scripts/test_lake_map.py
nix develop --command python3 scripts/test_wave_spawn.py
nix develop --command python3 scripts/test_developer_setup.py
nix develop --command python3 scripts/generate_hero_rework.py --check
python3 scripts/generate_item_icons.py --check
nix develop --command python3 tests/shop_native_352.py --output /tmp/shop-native --resolution 800x600
```

The main smoke test runs `tests/combat_forecast.lua`, `tests/combat_rules.lua`, `tests/shop_regression.lua`, `tests/hero_rework_progression.lua` and `tests/scenario_smoke.lua`. In the table, `rules:` means a check in `tests/combat_rules.lua`.

## Section 5 items

| Item | Proof | Status |
| --- | --- | --- |
| Full basic attack profile | `rules: check_full_profile`: 2-, 3-, 5- and 6-strike weapons, offense and retaliation. Each strike rolls the same crit and drains the same amount. Distinct extra-strike items add; a second Twinfang does not. Physical items do not change magical weapons, and the reverse. | Pass |
| Parry | `rules: check_parry`: a miss gives one extra strike with normal hit and crit, at rank 1 and 4, both directions. No Parry on a landed strike, a ranged attacker, a target without a melee reply, or a dead foe. `rules: check_duelist_profile`: flat 40%, all other passable terrain and mixed hexes 30%, also after an old save loads, Evasion 40/50/60/70%, no new passable terrain. | Pass |
| Sustain and temporary buffs | `scenario_smoke.lua` restoration fixture: Radiant Mend and Frost Mend heal 2/4/6/8, rank 4 cleanses, overlap and same-side cases. `shop_regression.lua`: stacked heals and item-only recovery. No global heal cap. | Pass |
| Scaled Pyromancer | `rules: check_pyromancer`: Flame Mastery on all strikes, Searing Heat before the first landed strike, magical resistance -20% on offense and defense, no mark from splash, Fireburst only on offense, Burn 6+6 from 10 damage at rank 4, also 6+6 on a critical hit, stored ticks do not change. The per-level damage table at levels 0/6/11/20 is a balance task. | Pass; balance table needs playtest |
| Duelist power curve | Profiles are checked in `check_duelist_profile` and `check_full_profile`. Kill probability and item timing by level need live play. | Needs playtest |
| Mitigation across strikes | `rules: check_shieldbearer`: Shield Lock +8 per survived attack at 100 max HP, 40 after 5 attacks, no grant on own attack, no ordinary HP loss on expiry. Guard Aura +20 adds to +20 item resistance. Fortitude raises max HP. | Pass |
| Positive percentage rounding | `rules: check_percentages`: 5% on 10 gives +1, Shock after flat items. `rules: check_archer`: 14, 9, 6, 4 and the 10-bounce rank 5 chain. | Pass |
| Archer combat scope | `rules: check_archer`: no chain on retaliation, Woodland Marksman only on offense, Woodcraft floor 50/60/70/80, creep damage stays in the creep stream. | Pass |
| Starter items and boots | `rules: check_duplicates`: two Blades +4, two Oak Staves +4, two Hunter's Bows +4 creep damage and +2 vision, two Wooden Shields +6 HP and +20%. All stats of Cloaks, Vests, Orbs and upgrades stack, except boot movement and vampirism. Named effects apply once. `shop_regression.lua check_recipes`: boot cap, Fleetstep +2, all 27 recipes from exact ingredients. `test_utility_slot_playtest.py`: Wayfinder, Ironclad, multi-ingredient credit. `scenario_smoke.lua`: Bulwark, Bastion, Spellguard Cloak. Recovery items work after damage: `shop_regression.lua` recovery cases. | Pass |
| Sword recipes, Daze and tier III | `shop_regression.lua`: Crownbreaker credit 170/154/16, no subingredient credit. `rules: check_item_control`: Daze from Breaker Blade and Crownbreaker on offense only, not from a magical weapon, target can still move and retaliate. `check_full_profile`: physical items never change magical weapons. | Pass |
| Farm bows and magical staves | `rules: check_sweep_and_harvest`: Harvest Cleave with Slayer Bow 17/9, nothing from a hero target or on retaliation, creep damage in cleave only for creeps. `rules: check_rider`: Bounty Bow 6 gold and 4 XP. `rules: check_item_control`: Slow and Pin on offense only, from magical weapons only, with immunity. `rules: check_full_profile`: staff crit and drain only on magical weapons. | Pass |
| Hero-kill assists | `tests/scoreboard.lua`: killer keeps the full bounty, helper gets 40% gold and 50% XP, structure and creep kills and expired assists pay nothing. `rules: check_rider`: creeps pay 4 XP. | Pass |
| Status consistency | `rules: check_guiding_light`: the mark is not used up after two strikes. `rules: check_item_control`: every landed offensive hit applies control. `rules: check_cold_snap`: no recursive damage. | Pass |
| Vanguard | `rules: check_sweep_and_harvest`: 25/50/75/100% and rank 5 rear 50% in all six directions. `rules: check_intercept`: split only for hero attacks, minimum 1, cap at buffer plus HP above 1, no double resistance. `rules: check_hold_ground_and_command`: Hold Ground +22 HP at 1/58 HP, rank 4, in the turn-start recovery list. | Pass |
| Rider | `rules: check_rider`: Momentum 8/6/4/3/2 at 10 MP, Lance Charge ranks on offense and no Charge when defending, Second Wind only on offensive kills, no Momentum or Second Wind from a structure kill. | Pass |
| Javelineer | `rules: check_javelineer`: Javelin Fan ranks and Barrage ring, no fan on retaliation, Kite after combat without a kill, Javelin Mastery 15x3 with Twinfang. | Pass |
| General | `rules: check_general`: Field Command Leadership at distance 4. `rules: check_hold_ground_and_command`: Formation and Good Fortune 20 to 25. `rules: check_general`: Reserve Orders 12 temporary HP at 100 max HP, no ordinary HP loss when it ends. | Pass |
| Support aura and healing parity | `rules: check_suppression`: Winter Dread and Blinding Light at radius 2 for each rank, 20% hit chance floor. Heals: restoration fixture. | Pass |
| Cold Snap and Guiding Light | `rules: check_cold_snap`: 100 damage, 40% mark, 50% cold resistance gives 20 extra, no critical bonus, kill credit to the ally. `rules: check_guiding_light`. | Pass |
| Blessed March | `rules: check_blessed_march`: +4 MP at full HP for adjacent allied heroes, no creeps or self, refunds do not erase it, Frozen Crossing still applies. | Pass |
| Siege and map | Wave tiers and barracks: `test_wave_spawn.py`. Time to tower, barracks and Crownstone needs live 3v3 play. | Needs playtest |

## Migration

`rules: check_migration`: removed skills keep their rank in the replacement skill, unknown skills return their XP, and removed items become their replacements. Saved inventories use the `replaced` map in `lua/shop_catalog.lua`.

## Decisions

- Legacy hero mode is removed. Heroes from older saves get their XP back.
- The Duelist's 30% on non-flat terrain is a cap. A rank-0 Duelist gets 30% on mixed hexes such as forest on grass, a ford or a bridge. Decorations on flat keep 40%. For the other smallfoot heroes, mixed terrain uses the best defense of its parts.
- Shield Lock and Reserve Orders each keep a pool. The pools add up. Damage uses Reserve Orders first, then Shield Lock.
- The assist pool remainder goes to the lowest side numbers. A dead helper gets its XP on respawn. The test fixture has two heroes per team, so the three-way split has no test.
- The economy playtest variant "main" keeps its 70/30 split and turns off the live pool.
- The experiment scripts for Cinderfield, combat balance and economy balance tested removed rules and were removed. Their reports in `clanker/` are marked as historical.

## Needs live playtest

- Duelist power curve by level, and Pyromancer damage by level.
- Siege timing in Pass 3v3.
- Item prices, especially Slayer Bow and the tier-III weapons.
- The assist pool gold inflation in 3v3.
