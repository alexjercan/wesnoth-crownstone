# Hero rework verification

> Historical record. This report documents the development of the opt-in hero rework.

Audit baseline: `a87281d`, staged opt-in rework on Wesnoth 1.18.8. The catalog generator and both smoke modes passed. The audit compares `data/hero-rework.json` to the Lua and WML used in matches. A passing smoke test is not full branch coverage.

## Release blockers

- Rework variations now have generated descriptions listing the revised branches and no inherited perks. Tests check all ten heroes at draft and ranks 10 and 20, including unchanged Javelineer art. Wesnoth 1.18.8 GUI checks verified Javelineer's Upgrade Branches preview and native Help at draft and rank 10. Native Help opened the variation, not the legacy base page.
- Fix the reproduced gameplay discrepancies below. Use actual combat events for regressions; helper-only tests can miss event order and engine forecast differences.
- Verify combat, shop transactions, and mandatory offensive and defensive rank-up choices across two clients and replay before switching standard matches to the new catalog.

## Fixed rework art (#308/#309-310)

Rework heroes use the former rank-10 sprite from draft through rank 20. The draft preview uses the same sprite. The existing variation IDs and the rank-10 and rank-20 native level transitions remain unchanged. No legacy art changes.

| Hero | Standing art and weapon frames |
| --- | --- |
| Vanguard | Pikeman with directional spear thrusts. |
| Archer | Elven Marksman with matching bow frames and all four arrow styles. |
| Pyromancer | Red Mage with matching fireball casting frames. |
| Shieldbearer | Shock Trooper with mace swings. |
| Duelist | Duelist with saber lunge frames. |
| Rider | Knight with four stock lance-charge sequences covering all six facings on offense and retaliation. No Cavalryman body frames. |
| Javelineer | Existing Javelineer art and throw frames. |
| General | Lieutenant with sword slashes. |
| Frostcaller | Dark Sorcerer with matching casting frames and the existing chill wave. |
| Lightkeeper | White Mage with existing lightbeam casting frames. |

Attack animations for both catalogs live on the base type and are filtered by the rework flag where they differ. This prevents inherited variations from merging legacy body frames into rework attacks. Engine checks verify one eligible animation per facing, loadable frames from the correct sprite family, unchanged projectile tracks, and fixed art on purchase and after serialization. The fixed-art recapture (`ed9e366`) checked Lance Charge frame by frame in both formats from ready pose through impact, spear reply, and recovery. No Horseman or Cavalryman frames appeared.

## Gameplay decisions for #277

- Sweeping Spear, Fireburst, and Aftershock never deal secondary damage to structures. Native combat verifies the shared filter for all three branches.
- Shock adds only the flat wave bonus to Aftershock. Native combat against a primary with 50% impact resistance verifies that Shock still increases the direct hit but does not increase the scaled part of the wave.

No reproduced combat-rule discrepancy or undecided gameplay rule remains open in this audit. The approved stock-client Ghost Step redesign (#313) resolves the native path preview mismatch without a custom client or overlay. The remaining branch checks below are coverage gaps, not known failures. Two-client verification and standard-match enablement are separate from #277.

## Vanguard

| Branch | Finding or remaining check |
| --- | --- |
| Sweeping Spear | Native rank-4 combat checks all six facings, structure exclusion, and no retaliation cleave. |
| Iron Constitution | All four ranks increase maximum HP by the expected amount without healing on purchase. |
| Anchor Stance | Native forecasts and strikes cover ranks 1 to 4, all three physical types, no effect against magic or on incoming retaliation, and additive stacking with the strongest Guard Aura while defending. |
| Intercept | Rank-4 forecast covered. Check lower ranks, creep targets, overlap, and adjacency. |
| Hold Ground | Native combat checks misses grant nothing, a multi-hit attack grants one buffer, a second combat cannot reapply it, and expiry preserves base HP. |

## Archer

| Branch | Finding or remaining check |
| --- | --- |
| Chain Arrow | Bounces now require adjacency (#292). Native combat and replay verify Tenfold revisits and no hop when the only other enemy is two hexes away. Native strikes check the lower rank limits and that Steady Aim changes launch damage without adding streaks from bounces. All six projectile directions use a 360 ms flight. The fixed-art recapture (`ed9e366`) shows two adjacent flights and verifies that the two-hex decoy takes no damage. |
| Aimed Shot | Native forecasts cover no free rank-0 floor, every purchased rank on offense, unchanged retaliation, and Good Fortune stacking up to 90% without lowering an existing 95% chance. |
| Woodcraft | Fixed forest accuracy against melee and ranged heroes and on retaliation. Forecast tests cover each rank and open ground. Engine tests check exactly one Marksman bow animation for each upgrade mix at draft and ranks 10 and 20. Tests cover forest vision on purchase and hex entry, removal outside forest, and Ambush activation at rank 4. Actual concealment and adjacent-enemy reveal still need coverage. |
| Steady Aim | Fixed base bow damage and retaliation streaks. Native strikes check all ranks in both roles, including caps and resets on miss or combat end. Chain Arrow uses the launch strike's bonus without adding to the streak. |
| Quiet Draw | Forecasts check every rank on forest, village, and open ground in both roles. Native forest retaliation matches the forecast. Composite terrain still needs coverage. |

## Pyromancer

The tier-matched Fireball fix from #294 now uses stock Red Mage casting frames at all ranks under #308. Engine tests verify one matching animation per variation and for the legacy Red Mage, with unchanged timing and projectile offsets.

| Branch | Finding or remaining check |
| --- | --- |
| Fireburst | Fixed: non-fire hits no longer splash. Native combat checks ranks 0 to 5, secondary fire resistance, and the target-centered ring, including a hex outside the caster's ring. Splash does not recurse or damage structures. |
| Ember Brand | Native strikes check rank-0 absence, all misses, application on the first direct hit, and no application from retaliation, splash, or hits on structures. A direct non-fire hit still brands. The side-turn burn routine checks every rank's damage and duration, refresh without stacking, and no tick on the caster's side. |
| Cinderfield | Fixed: a landed hit arms the field even if the caster dies. Native combat covers caster death and expiry on the caster's side. Native combat verifies no field on all misses and one field per turn. Hex-entry events verify allies leave it armed and the first enemy consumes it for fire damage. |
| Backdraft | Fixed: melee retaliation no longer procs. Native combat checks rank-0 absence and each purchased rank against fire resistance, one proc on the first ranged retaliation hit after a miss, reset in the next combat, no burn or splash, and lethal kill XP. |
| Spellshield | On-map engine checks cover fire, cold, and arcane resistance at every rank in both roles, including the base cold weakness and unchanged physical resistance. |

## Shieldbearer

| Branch | Finding or remaining check |
| --- | --- |
| Aftershock | Native strikes check ranks 0 to 5, falloff from both origins, one hit in overlap, and no extra damage to the primary target. A tower inside the first ring takes no splash. With Shock, the inner and outer rings scale the unboosted hit, then receive the same flat wave bonus. |
| Guard Aura | Native hero combat verifies strongest-only stacking for overlapping Guard Auras, physical resistance in both roles, and no magic reduction while defending. Creep and revised splash coverage remains open. |
| Shock | Fixed retaliation streaks. Native strikes check all ranks in both roles and resets on miss or combat end. Native rank-1 and rank-3 tests verify the +1 and +2 flat wave bonuses on the second hit, with no contribution from Shock's direct bonus to wave scaling. |
| Shield Lock | Native combat checks survival with no reply and all misses, damage spending the buffer, expiry only on the owner's side, and no second grant in the same round. A lethal incoming strike still kills the defender; a defender that kills the attacker on retaliation still gets the buffer. |
| Heavy Footing | Native forecasts and strikes cover ranks 0 to 4, a miss before the first physical hit, all three physical types, all three magic bypasses, and rearming in the next combat. Checks verify that it does not reduce retaliation damage and that it works with Intercept. |

## Duelist

Wesnoth 1.18 renders the native strike number before Lua runs and does not expose a handle to replace it. Scripted revised Critical Strike now shows only the additional HP removed, labeled `extra` (#368). The bonus number is capped at the HP left after the native strike. If the native strike kills, it shows no second number. Native Killing Frenzy offense already displays the doubled damage without a second number. See the [martial feedback proofs](capture/martial-feedback-368.md).

| Branch | Finding or remaining check |
| --- | --- |
| Critical Strike | Fixed: native-lethal revised Critical Strike rolls without applying or crediting damage twice. Native strikes check ranks 1 to 4 at each chance boundary, double damage on success, and one roll per hit. Checks in both roles cover the displayed total on surviving targets and the pre-hit HP cap and single kill XP award for both bonus-lethal and native-lethal criticals. Killing Frenzy and item stacking remain covered. |
| Flurry | Native forecasts and strikes verify damage and strike counts at ranks 0 to 4, both initiating and retaliating. |
| Ghost Step | Ranks 1 and 2 grant +1 and +2 maximum movement and vision. Rank 3 adds native Skirmisher and keeps both +2 bonuses; rank 4 adds concealment. A purchase never refills movement. Stock Wesnoth 1.18.8 GUI checks compare hover previews with actual clicks and movement at ranks 0 to 4 on flat ground and through visible enemy control. Ranks 0 to 2 stop in the first controlled hex; ranks 3 and 4 continue. GUI checks also cover cliff detour and blockage, fog, and rank-4 forest concealment. Native tests cover movement through multiple controlled hexes, the normal stop when fog clears during movement, movement and vision across rank changes and dawn, and concealment in forest and village with reveal on adjacency or attack. |
| Evasion | Check all floors, terrains already above the floor, composite terrain, and unchanged passability. |
| Riposte | First-rank offense tested. Check mixed hits and misses, absent or exhausted replies, and retaliation. |

## Rider

| Branch | Finding or remaining check |
| --- | --- |
| Momentum | Native creep kill chains verify rank-4 halving, rank-5 full movement, follow-up limits, and reset when the turn number changes. Check hero kills, retaliation, and structures separately. |
| Recon | All rank stats covered at night. Check map visibility and day transition. |
| Lance Charge | Native forecasts and strikes match at ranks 0 to 4. The bonus applies to both combatants when the Rider initiates, still applies without a reply, and does not apply when the Rider defends. |
| Trailblazer | Engine movement-cost checks cover every listed terrain at all four ranks, including forest and fungus overlays, fords, and unchanged impassable hexes. |
| Second Wind | First kill healed without a Momentum purchase in the audit. Native creep kill chains verify the HP cap, no healing on repeat kills, and reset when the turn number changes. Check hero kills, retaliation, and structures separately. |

## Javelineer

| Branch | Finding or remaining check |
| --- | --- |
| Javelin Fan | All ranks and facings covered. A native regression verifies Javelin Fan resolves before lethal Cold Snap. Check multistrike attacks. |
| Kite | Nonlethal recovery probe passed. Check interaction with item refunds and no added attacks. |
| Javelin Quiver | Native forecasts and strikes verify damage and strike counts at ranks 0 to 4 in both roles. Twinfang adds its strike in both roles. Each landed initiating throw produces one Fan, with no recursion or Fan on retaliation. |
| Set Javelin | Fixed melee pierce resistance leak. Native forecast and strikes now test each rank against melee pierce, ranged pierce, and ranged fire. |
| Pinpoint Throw | Native combat checks all four forecast bonuses, start-of-turn adjacency, hit and miss consumption, no retaliation bonus, defensive combat consumption, and turn-end expiry. The 90% cap applies at every rank without lowering an already higher chance. |

## General

| Branch | Finding or remaining check |
| --- | --- |
| Leadership | Aura fields covered. Check native hero and creep strikes in both roles, with no self bonus. |
| Formation | Aura field covered. Check actual defensive damage for all types and interaction with other resistance auras. |
| Good Fortune | Check native forecast and strikes at the cap and with items and first-strike accuracy effects. |
| Grand Rally | Fixed: independently chooses the closest allied hero or creep within the current Rally radius. Tests cover a separate creep recipient, expanded radius, and expiry. |
| Reserve Orders | Fixed: ranks adjacent allied heroes by lowest HP percentage, excluding temporary HP. Ties use unit ID. Tests verify a 25/50 hero wins over a 19/20 hero and the grant expires on the source side's refresh. |

## Frostcaller

| Branch | Finding or remaining check |
| --- | --- |
| Winter Dread | Blue frost ring shows radius 1 or 3 at Whiteout. Wesnoth 1.18.8 GUI checks covered movement, save/load, and enemy visibility. Native forecast and strike tests check both combat roles at distances 1 to 4 for every rank. |
| Frost Mend | Scenario refresh checks rank-4 healing and full-HP cleanse on another allied side, and verifies rank 3 does not cleanse. |
| Rime Armor | Aura field covered. Check physical resistance in both roles and no magical or out-of-range bonus. |
| Frozen Crossing | Fixed movement refunds bypassing the penalty. Native combat checks Kite and Momentum under the cap, preserves the Momentum attack refund, and checks expiry. A native cold attack applies the mark and movement penalty. A non-cold hit does neither. Check unchanged weapon damage separately. |
| Cold Snap | Direct initiating hero effects resolve before Cold Snap can remove the target. Marks are tracked by source and expire on that source's side turn. Tests check serialization, strongest-only damage, and fallback to a weaker mark after expiry. Lethal bonus damage credits the ally who landed the hit; the native combat regression checks kill XP. Marks apply to heroes and creeps. |

## Lightkeeper

| Branch | Finding or remaining check |
| --- | --- |
| Blinding Light | Fixed the combined Daybreak and Woodcraft floor; native forecasts check both combat roles. Warm halo renders without changing time of day. GUI checks covered movement, save/load, visibility, and overlap with burn and equipment. Both healer visuals survived respawn in a separate fixture. |
| Radiant Mend | Rank-1 cross-side heal and rank-4 full-HP cleanse are covered in scenario refresh, including shop and rework debuffs. Check no cleanse at ranks 1 to 3. |
| Guiding Light | Native combat checks an all-miss attack does not mark, the first hit marks a hero or creep, and the next allied hero's strike consumes the mark on a hit or miss. The marked forecast includes the accuracy bonus. Refresh checks expiry on the caster's side, not the recipient's. |
| Beacon | Aura field covered. Check actual magical defensive resistance, with creep, self, and out-of-range controls. |
| Rescue Beacon | Correct Mend source and one movement grant covered. Item healing also qualifies; a Banner Buckler test at the start of the recipient's turn verifies a movement grant without Radiant Mend. Check ties, exactly half HP, and the once-per-turn limit after reload. |
