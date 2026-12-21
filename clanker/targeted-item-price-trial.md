# Targeted Item Price Trial

> The live game now pays each player 1 gold per turn from turn 2. This document was written when passive income was 0.

Proposal only. No catalog, price, or recipe changed. Use Crownstone Pass for this comparison. The [isolated Utility slot](utility-slot-playtest-isolated.md) uses baseline economy and live prices. Keep the [economy variants](economy-playtest-isolated.md) separate until each rule has a baseline.

## First candidates

| Item | Live | Trial | Change only | Why |
| --- | ---: | ---: | --- | --- |
| Twinfang Blade | 72g | 84g | Recipe fee 38g to 50g | One extra strike is 50% more strikes on a two-strike weapon. It also triggers more per-hit effects. Delay the purchase without weakening a basic opener. |
| Crownbreaker | 120g | 140g | Recipe fee 30g to 50g | It combines weapon damage with 35% crit chance and stacks with Killing Frenzy. Make the finished item a later commitment. |

Keep components and ingredient credit unchanged. For example, the Twinfang upgrade still consumes Blade and Iron Rivet. With both, the upgrade costs 50g, not 84g. Resale still uses half of the full item price, rounded down: Twinfang 36g to 42g and Crownbreaker 60g to 70g. Keep starting items, Wayfinder Boots, support recipes and counters unchanged for the first test. Defer Harrier Bow pricing until its movement rule is settled, and defer Frostbite Bow and Snare Staff pricing until the control tests. Do not raise a utility or resistance item's price just because it can occupy slot 4; log which extra slot items actually affect survival or rotations first.

## Timing and spending estimates

Starting gold is 30g. The model credits a fixed amount every five turns, starting on turn 8 (first wave plus three turns to realize gold). It assumes no passive income, kills, bonus creeps, previous unrelated purchases, or blocked shop access. These are isolated first affordability points, not predictions of when players will finish the items.

| Regular lane gold per wave | Twinfang: live to trial | Crownbreaker: live to trial |
| ---: | --- | --- |
| 10g | Turn 28 to 33 | Turn 48 to 58 |
| 15g | Turn 18 to 23 | Turn 33 to 43 |
| 25g | Turn 13 to 18 | Turn 23 to 28 |

The high-spend Crownbreaker, Twinfang and Duelist's Edge kit rises from 258g to 290g. With the 52g Ironclad Greaves in the Utility slot it rises from 310g to 342g. That extra 32g changes when the kit comes online; it cannot absorb a 1,000g late bank. See the [economy model](economy-balance-playtest.md) for affordability and inventory limits.

## Test order

1. Record the live-price three-slot and Utility-slot baselines. Log purchase turn, gold sources, shop access, completed items, resales, and unspent gold at turns 25 and 45 and at the end. Use actual play to measure these; the engine checks did not collect human games.
2. Compare Twinfang alone first, on a two-strike hero and on Duelist. Use matched Pass games with swapped players and sides. Check whether it moves the extra-strike breakpoint without forcing everyone onto one cheaper recipe.
3. Test Crownbreaker separately on Duelist and at least one other carry. Log damage from initiation and retaliation, and whether players switch items rather than waiting. Repeat the accepted price with the Utility slot and the proposed economy rules before considering a public change.
4. Revert or narrow a hike if it consistently delays a contested buyer by more than two regular waves, barely changes purchase timing for the intended fed buyer, or collapses a build path into a single fallback. Do not use a blanket price multiplier. If slots are saturated and the late bank stays high, test a separately bounded late-game spending outlet instead.
