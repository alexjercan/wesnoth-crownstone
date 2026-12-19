# Native skill capture proof plan (#324)

## Inventory

Use the rework roster in [`lua/hero_rework.cfg`](../../lua/hero_rework.cfg) at `bc715fe`, not the legacy upgrade catalog. It has 50 branches and 210 purchasable rank slots. A video counts only for the branch and rank it demonstrates. MP4 and WebM are two encodes of one clip; the WebP is a poster. Engine tests, screenshots, and GUI playtest notes are useful fixture references, not verified videos for this inventory.

The [fixed-art checks](README.md#fixed-art-refresh-checks-312--311) cover 12 clips; the [expanded acceptance](acceptance-307.md) covers 20 more. These are 32 clips, 28 distinct branch/rank pairs, and 10 of 50 branches. Four older representative clips duplicate ranks in the accepted 1-5 sets. Forty branches have no verified video; 182 rank slots are not filmed. The first pass demonstrates each missing branch and each missing effect-changing capstone, not every numeric increment.

| Hero | Verified media stems and ranks in [media](../media/) | Branches without verified video |
| --- | --- | --- |
| Vanguard | `sweeping-spear-rank-{1..5}`; `sweeping-spear` = R4 | Iron Constitution, Anchor Stance, Intercept, Hold Ground |
| Archer | `chain-arrow-rank-{1..5}`; `chain-arrow` = R2 | Aimed Shot, Woodcraft, Steady Aim, Quiet Draw |
| Pyromancer | `fireburst-rank-{1..5}`; `fireburst` = R4 | Ember Brand, Cinderfield, Backdraft, Spellshield |
| Shieldbearer | `aftershock-rank-{1..5}`; `aftershock` = R3 | Guard Aura, Shock, Shield Lock, Heavy Footing |
| Duelist | `killing-frenzy` = Critical Strike R5, sample successful roll on attack | Flurry, Ghost Step, Evasion, Riposte |
| Rider | `lance-charge` = R4 | Momentum, Recon, Trailblazer, Second Wind |
| Javelineer | `javelin-fan-rank-{1,4,5}` | Kite, Javelin Quiver, Set Javelin, Pinpoint Throw |
| General | `leadership` = R4 | Formation, Good Fortune, Grand Rally, Reserve Orders |
| Frostcaller | `winter-dread` = R4 | Frost Mend, Rime Armor, Frozen Crossing, Cold Snap |
| Lightkeeper | `radiant-mend` = R4 | Blinding Light, Guiding Light, Beacon, Rescue Beacon |

**Killing Frenzy is not a separate branch or a legacy berserk proof.** The [fixture](hero-demos.lua) initializes the rework Duelist, buys `critical_strike` R5, and checks a 6-to-12 damage critical and its stain. The clip does not establish R1-4 chance thresholds or the R5 retaliation rule. Do not recapture it as an unfilmed branch.

**Capstones:** Whirlwind, Tenfold Volley, Inferno, Earthshatter, Killing Frenzy, and Javelin Barrage have R5 footage. Unbroken Charge, Field Command, Whiteout, and Daybreak do not. Include those four in the batches below. Among the ten filmed branches, the other rank gaps are Fan R2-3 and Critical Strike, Lance Charge, Leadership, Winter Dread, and Radiant Mend R1-3, plus Critical Strike R4. Do not count R4 Winter Dread as Whiteout. If filling Fan R2-3 later, reuse its verified facing and witnesses so only front-flank damage changes.

## Fixture contract

- Use Wesnoth 1.18.8 with stock GUI, fixed hero art and the native grid. Give each hero batch its own temporary profile, Xvfb display, capture inputs and log. Stage from the same committed revision; do not use dirty working-tree gameplay or edit shared HTML. See [capture setup](README.md) and [engine checks](../hero-rework-verification.md).
- Buy ranks through progression. For R5, buy prerequisites first and match them in the R4 control; avoid purchases that affect the measured result. Match terrain, time, facing, HP, weapons and unrelated upgrades. Reset the board between takes. Use local human sides for turn and fog cases; keep waves and AI out of the stage. Preserve scenario event wiring and mark staged heroes as leaders where refresh filters require it. Exclude incidental healing, including rest healing, from HP comparisons.
- Show a short baseline and result, or show both witnesses in one shot. Keep the affected hexes and relevant native HP, movement, attack counters, status or forecast visible. Pause on the result; log the board, ranks, observed values and a single PASS assertion. Repeat each case on a fresh board before publishing. Do not draw synthetic effects, labels, UI or state changes as proof.
- **Forecast:** open the actual stock attack dialog for matched controls. Do not force hit chance on an accuracy or defense proof. Use the actual attack-from hex. Where an effect changes later strikes, show the strikes, not just the pre-combat forecast.
- **Combat:** use native attacks. For damage-only proofs, isolate a guaranteed hit or use a validated repeatable hit/miss sequence; do not alter weapon damage, resistance, or the effect under test. **Turn:** use stock End Turn and the normal side refresh, not a direct call to a recovery helper. For pathing and fog, record the native preview, click or active-side view. Use an engine log to assert exact values even when the frame only shows the visible consequence.

## Parallel capture batches

Each hero is one independent capture batch. In each row, the setup names the control or baseline; the last column specifies the result to assert. Capture the strongest distinct visible effects before similar numeric modifiers. Start with Pyromancer. In parallel, start Rider and Lightkeeper (kill chain, fog, halo, mark and movement), then Archer, Duelist, Frostcaller, Javelineer, Shieldbearer, Vanguard and General as workers free up. Use separate output stems for each branch and rank.

### Pyromancer - first separable batch

One Red Mage grass stage with a ranged enemy, a spare entrant, and adjacent witness. Reset and change only the requested branch and roles for each take. Fireburst is already covered. Capture in this order:

| Proof | Board and visible control | Key assertion |
| --- | --- | --- |
| Cinderfield R4 | **Combat/Turn/Move:** land a fire hit on a surviving enemy. On its side turn, move it off the target hex; move two same-side enemy entrants through that hex in succession before the caster's turn. Leave an exit for the first entrant and keep enemy control off the route. Show the field before entry and the same route after consumption. | Only the first enemy entrant takes the 8-base fire damage; the field disappears on that entry. |
| Ember Brand R4 | **Combat/Turn:** hit one sturdy enemy; keep an identical unhit enemy in view. Hold on the branded unit through two starts of its side's turn; use no Fireburst, healing terrain or replies. | Only the branded target takes the two scheduled 5 HP burn ticks. |
| Backdraft R4 | **Combat:** let a sturdy enemy initiate ranged combat. Compare rank 0 and R4 with the same two landed Red Mage replies and an adjacent enemy witness. | The first landed reply adds one 8-base fire burst to the attacker only; the second reply and witness receive no burst. |
| Spellshield R4 | **Forecast:** same ranged fire attacker and Pyromancer hex before/after purchase; open a matched physical attack as control. | Fire damage falls from the +20 percentage-point resistance gain; physical damage is unchanged. Choose damage that makes the change visible after rounding. |

### Rider - kill chain, night view, terrain

| Proof | Board and visible control | Key assertion |
| --- | --- | --- |
| Momentum R4/R5 (Unbroken Charge) | **Combat/Move:** line of six low-HP enemy creeps with space to ride to the next attack-from hex. No Second Wind. Start each take with the same movement and an ordinary attack. | R5 grants five follow-ups with full movement refunds; R4 refunds decreasing movement and stops at four. Show the counter after every kill and the first action with no refund. |
| Recon R1 | **Turn/fog:** keep the Rider stationary at a day/night boundary. Place one enemy on the outer daylight vision hex; no other allied scouts reveal it. Compare rank 0 and R1 at night. | The daylight-edge hex stays visible at night only with Recon. |
| Trailblazer R4 | **Move:** use a narrow mixed passable corridor including forest and swamp, with impassable sides; compare the same destination at rank 0. | The native route spends one move per entered passable hex with R4. |
| Second Wind R4 | **Combat/Turn:** wound the Rider by more than 8 HP; use the same Momentum setup in both takes and kill two low-HP creeps in one turn. | The first kill restores 8 HP, the second restores none. |

### Lightkeeper - halo, target mark, movement grant

| Proof | Board and visible control | Key assertion |
| --- | --- | --- |
| Blinding Light R4/R5 (Daybreak) | **Forecast:** move the Lightkeeper so the attacking enemy is three hexes from it; keep the enemy's target/terrain fixed. Compare R4 and R5 at distance 3, then step to 4. Use a baseline above 50%. | Daybreak alone subtracts 30 percentage points at distance 3, and neither rank affects distance 4. The warm halo is not a time-of-day change. |
| Guiding Light R4 | **Combat/Forecast:** Lightkeeper hits a sturdy enemy; a different allied hero on the same side opens its attack dialog against that enemy before and after the mark. Use a one-strike ally and restore its action only for the post-strike forecast. | The ally's next strike gets +20 percentage points below the cap and consumes the mark even on a miss. |
| Rescue Beacon R4 | **Turn/Move:** heal the same adjacent wounded allied leader on another human side with Radiant Mend in both runs. Put it below half before the heal and keep it below half after; give it a clear straight route when its own side refreshes. | Only the Rescue Beacon run grants that ally +4 movement on its next turn, not an extra attack. |
| Beacon R4 | **Forecast:** put a friendly hero adjacent to the Lightkeeper, then move only the Lightkeeper out of range; use a cold attacker. | The friendly hero takes less cold damage while defending inside the aura. |

### Archer - consecutive hits, forest concealment, forecast

| Proof | Board and visible control | Key assertion |
| --- | --- | --- |
| Steady Aim R4 | **Combat:** fire at a sturdy melee-only enemy; replay a hit, hit, miss, hit sequence with no Chain Arrow. Show rank 0 or the starting strike as baseline. | The second hit is +1 damage; the hit after the miss returns to baseline. |
| Woodcraft R4 | **Move/Turn/fog:** use the elven rework Archer on an isolated forest hex; see it from the opposing active side with an enemy within vision but not adjacent. Compare R3, then move that enemy adjacent in R4. | R4 adds forest Ambush: the Archer is hidden until the enemy is adjacent. |
| Aimed Shot R4 | **Forecast:** same bow and target on the same terrain; pick baseline hit chance at or below 50%. Compare opening attack and ranged reply at rank 0 and R4. | The opening chance rises by 40 percentage points; the reply does not change. |
| Quiet Draw R4 | **Forecast:** place Archer in forest with a ranged enemy at a fixed attack-from hex; compare rank 0 and R4 on that exact board, then initiate as Archer. | R4 adds 4 damage to the forest ranged reply only. |

### Duelist - pathing, reply state, saber forecast

| Proof | Board and visible control | Key assertion |
| --- | --- | --- |
| Ghost Step R2/R3 | **Move:** use a flat corridor beside a visible enemy with a zone of control. Pick a route that costs fewer moves than either rank's maximum. | R3 passes through native control where R2 stops. Use the native movement implementation, not a scripted teleport. |
| Ghost Step R4 threshold | **Turn/fog:** compare opposing views of R3 and R4 in the same forest while within enemy vision; then move a scout adjacent. | R4 adds forest concealment that ends on enemy adjacency. |
| Riposte R4 | **Combat:** against the same sturdy melee enemy, land the first saber strike and compare a missed first reply with a landed first reply. Keep the Duelist's second strike outcome fixed. | Only the missed reply adds 4 damage to the next saber hit. |
| Flurry R4 | **Forecast:** same saber target before and after purchase. | The native forecast shows +2 damage per strike and +2 strikes. |
| Evasion R4 | **Forecast:** target the same Duelist on passable flat ground before and after buying R4; remove accuracy modifiers. | A lower terrain defense rises to 80%, shown as 20% incoming hit chance. |

### Frostcaller - movement cap, ally follow-up, ring boundary

| Proof | Board and visible control | Key assertion |
| --- | --- | --- |
| Frozen Crossing R4 | **Combat/Turn/Move:** cold-hit a high-movement hero on a flat lane; compare it to its rank-0 run when its side refreshes, and again on its following turn. | The victim loses four moves on the affected turn (minimum one remains) and regains its normal reach on the following turn. |
| Cold Snap R4 | **Combat:** cold-hit a sturdy enemy, then strike it with a different ally with no splash; match the opener and ally hit in a rank-0 run. | The ally's direct hit adds the separate 4-base cold damage only on the marked take. |
| Winter Dread R5 (Whiteout) | **Forecast:** keep enemy attacker and defender fixed; compare R4 and R5 with Frostcaller three hexes from the attacker, then move Frostcaller to four. Keep the blue ring in frame. | Only R5 cuts enemy damage by 30% at distance 3; distance 4 is unaffected. |
| Frost Mend R4 | **Turn:** adjacent wounded ally and a full-HP ally with a removable negative effect, plus a wounded ally two hexes away; compare R3 and R4 on the caster's refresh. | R4 cleanses the adjacent full-HP ally without needing an HP gain. Show the adjacent heal and distant control on the same refresh. |
| Rime Armor R4 | **Forecast:** fixed physical attacker against a friendly hero; move Frostcaller from two hexes away to adjacent. | The adjacent ally gains 20 percentage points of physical resistance; choose damage where rounding shows the reduction. |

### Javelineer - post-attack move, first strike, first throw

| Proof | Board and visible control | Key assertion |
| --- | --- | --- |
| Kite R4 | **Combat/Move:** throw at a sturdy enemy with no ranged reply; leave empty retreat hexes away from enemy control. Repeat with no Kite. | After the nonlethal attack R4 restores four moves, but no attack; click the retreat path. |
| Set Javelin R4 | **Forecast/Combat:** incoming ranged pierce from Archer with both combatants surviving. Compare rank 0, then R4; force hits only in the combat take. | Defender's javelin lands first at R4, and the incoming pierce hit is reduced. Do not simulate a reply to melee. |
| Pinpoint Throw R4 | **Turn/Forecast:** repeat the same opening throw after a turn start with or without a spare enemy adjacent. Keep the spare in place on an adjacent hex away from the target. Use the same attack-from hex in both takes and retain the same terrain and time of day. | Only the safe start grants +20 percentage points on the first throw, below the cap. Compare the opening-throw forecast before any hit-chance fixture is applied. |
| Javelin Quiver R4 | **Forecast:** compare the same throw and target before/after purchase with Fan off. | The forecast shows +2 damage per throw and +2 throws. |

### Shieldbearer - temporary HP, first-hit reduction, streak

| Proof | Board and visible control | Key assertion |
| --- | --- | --- |
| Shield Lock R4 | **Combat/Turn:** take a surviving ranged hit without a ranged reply; compare rank 0 and R4 and cycle to the Shieldbearer's next turn away from healing. | R4 grants 8 temporary HP after defense despite no reply; the unspent buffer expires at refresh. |
| Heavy Footing R4 | **Combat:** a physical melee attacker lands two equal hits against Shieldbearer, with no damage-changing reply effects. Repeat at rank 0. | The first landed physical hit is reduced by 20% at R4 and the second is not. |
| Shock R4 | **Combat:** use a sturdy target and two successive mace hits, with no Aftershock or changing reply effects. | The second direct hit adds the 5-base Shock bonus over the first; rank 0 has equal damage on both hits. |
| Guard Aura R4 | **Forecast:** fixed physical attacker and friendly defender; move Shieldbearer adjacent to the defender from distance 2, outside other auras. | Adjacent defender gets 20 percentage points of physical resistance, visible as reduced incoming damage. |

### Vanguard - on-hit buffer, max HP, defense controls

| Proof | Board and visible control | Key assertion |
| --- | --- | --- |
| Hold Ground R4 | **Combat/Turn:** initiate a spear attack with two landed hits against a sturdy enemy; show Vanguard HP before combat, after the first hit resolves and on its next turn. Repeat at rank 0. | Only the first initiated hit grants the 8 temporary HP; the unspent buffer expires on Vanguard's refresh. |
| Iron Constitution R4 | **Purchase:** wounded Vanguard on grass, no healing or turn boundary. Show its HP readout before and after four purchases. | Maximum HP rises by 16 without raising current HP. |
| Anchor Stance R4 | **Forecast:** compare same physical enemy and terrain before/after purchase, first with Vanguard defending and then initiating into retaliation. | Incoming physical damage falls only when Vanguard is the defender. |
| Intercept R4 | **Forecast:** fixed enemy attacking an allied creep or hero, with Vanguard two hexes away, then adjacent to the defender. | The adjacent defender takes 20% less incoming weapon damage, with a rounding-visible setup. |

### General - extended coverage and recipient selection

| Proof | Board and visible control | Key assertion |
| --- | --- | --- |
| Grand Rally R4/R5 (Field Command) | **Forecast/Turn:** buy Leadership in both runs. Put an allied attacker exactly five hexes from General and another at six, with no closer recipients. Compare native forecast before the attack and observe General's refresh. | R5 extends the aura to distance five, not six. Show the selected distance-five ally's 2 temporary HP as the turn-start cue for the same boundary. |
| Reserve Orders R4 | **Turn:** two adjacent wounded allied heroes with different max HP; choose values so the lower percentage hero has more raw HP. Do not buy Grand Rally. | The lower percentage hero receives the 8 temporary HP at General's turn start. |
| Good Fortune R4 | **Forecast:** fixed allied attacker and target with a baseline below 70%; move General adjacent to the attacker from distance 2. | Good Fortune adds 20 percentage points without a terrain change. |
| Formation R4 | **Forecast:** fixed hostile cold attacker and friendly defender; move General adjacent to the defender from distance 2. | The defender's cold resistance rises by 20 percentage points in the aura, unlike a physical-only aura. |

## Follow-up order

After the distinct effects above, fill useful rank comparisons, starting with Fan R2-3 on the existing board and a separate Critical Strike comparison if proc chances need footage. Use a validated deterministic sequence of rolls in the native combat stream for probabilistic comparisons; a single lucky critical is not a probability proof. Prefer R4/R5 threshold or role comparisons over four clips of the same scalar increment. No capture, media, gameplay or HTML change is part of this plan commit.
