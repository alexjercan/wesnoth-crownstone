# Crownstone Pass Hero Rework Build Research (#321)

Source-linked build research for all ten reworked heroes against the current repository state (`HEAD` `bc715fe`; note that the local working tree also enables `cp_hero_rework=yes` in `scenarios/Crownstone_Pass.cfg`). This document is a research note under `clanker/` only; it does not change `clanker/game-design.html` or gameplay code.

## Sources audited

- Hero rework catalog and progression: [data/hero-rework.json](../data/hero-rework.json), [lua/hero_progression.lua](../lua/hero_progression.lua), [lua/hero_traits.lua](../lua/hero_traits.lua), [lua/hero_rework_support.lua](../lua/hero_rework_support.lua)
- Shop catalog, transactions, effects, and control: [lua/shop_catalog.lua](../lua/shop_catalog.lua), [lua/shop.lua](../lua/shop.lua), [lua/shop_effects.lua](../lua/shop_effects.lua), [lua/shop_control.lua](../lua/shop_control.lua)
- Combat, auras, economy, and map: [lua/combat_auras.lua](../lua/combat_auras.lua), [lua/hero_combat.lua](../lua/hero_combat.lua), [lua/gameplay.lua](../lua/gameplay.lua), [lua/lane_ai.lua](../lua/lane_ai.lua), [scenarios/Crownstone_Pass.cfg](../scenarios/Crownstone_Pass.cfg), [units/heroes.cfg](../units/heroes.cfg), [units/creeps.cfg](../units/creeps.cfg), [units/structures.cfg](../units/structures.cfg), [maps/Crownstone_Pass.map](../maps/Crownstone_Pass.map)
- Existing verification and test coverage: [clanker/hero-rework-verification.md](hero-rework-verification.md), [clanker/hero-rework-loopback-278.md](hero-rework-loopback-278.md), [clanker/combat.md](combat.md), [tests/shop_regression.lua](../tests/shop_regression.lua), [tests/hero_rework_progression.lua](../tests/hero_rework_progression.lua), [tests/hero_rework_match.lua](../tests/hero_rework_match.lua)

---

## Verified rules, economy, and mechanics

### 1. Economy and gold pacing

- **Starting gold and passive income:** Every player side starts with `gold=30`, `income=-2`, and `village_gold=0` ([scenarios/Crownstone_Pass.cfg](../scenarios/Crownstone_Pass.cfg#L17-L19)). Because Wesnoth's base income is `+2`, `income=-2` produces **0 passive gold per turn**. Every gold piece beyond the opening 30g must come from last hits or selling items.
- **Wave cadence and creep bounties:** Waves spawn every 5 turns starting on Turn 5, with 3 melee and 2 ranged creeps per lane plus 1 bonus melee creep every 5th wave ([lua/gameplay.lua](../lua/gameplay.lua#L23-L26), [lua/gameplay.lua](../lua/gameplay.lua#L335-L344), [lua/gameplay.lua](../lua/gameplay.lua#L672-L674)). Creep last hits pay **5g** at level 0, **3g** at level 1, and **1g** at level 2 ([lua/gameplay.lua](../lua/gameplay.lua#L52), [lua/gameplay.lua](../lua/gameplay.lua#L720)). Higher-tier creeps (after enemy barracks fall) pay *less* gold while awarding more XP.
- **Hero and structure bounties:** Enemy hero kills pay `20 + 2 * hero_rank` gold (20g at Rank 0, 40g at Rank 10, 60g at Rank 20). Any tower pays **25g**, a barracks pays **35g**, and assists pay **0g** ([lua/gameplay.lua](../lua/gameplay.lua#L53), [lua/gameplay.lua](../lua/gameplay.lua#L719-L728)).
- **Realistic budget bands:** A solo hero last-hitting 3–5 level-0 creeps per wave earns `15–25g` per 5 turns (`3–5g/turn`) plus skirmish/tower bounties. Practical cumulative gold targets (including the opening 30g):
  - **Opening (Turn 2):** `<= 30g` (shop opens on Turn 2 inside 2 hexes of the allied fountain; [lua/shop.lua](../lua/shop.lua#L28-L39)).
  - **First fountain visit (~Turns 10–15):** `50–95g` cumulative (one completed Tier-2 item).
  - **Mid-game (~Turns 20–25):** `110–170g` cumulative (two completed items, or three low-cost support/tank items).
  - **Standard 3-slot completion (~Turns 25–35):** `148–204g` cumulative (supports/tanks `148–180g`, carries `180–204g`).
  - **Late-game carry luxury (~Turns 35+):** `248–258g` cumulative (upgrading `Duelist's Edge` → `Crownbreaker` for `+54g`).

### 2. Progression, XP milestones, and rework stat changes

- **Rank cap and XP curve:** `RANK_LIMIT = 20`, with `cost(rank) = 10 + 2 * rank` ([lua/hero_progression.lua](../lua/hero_progression.lua#L8), [lua/hero_progression.lua](../lua/hero_progression.lua#L41-L43)). Native level becomes `2` at Rank 10 and `3` at Rank 20 ([lua/hero_progression.lua](../lua/hero_progression.lua#L118)).
  - **Rank 1:** 10 XP | **Rank 5:** 70 XP | **Rank 10 (Level 2):** 190 XP | **Rank 11 (earliest capstone):** 220 XP | **Rank 15:** 360 XP | **Rank 20 (Level 3):** 580 XP.
- **Real gate rule:** Every hero has 5 branches totaling **21** ranks (one 5-rank signature branch + four 4-rank branches). Because `RANK_LIMIT = 20`, every Rank-20 build purchases **20 of 21 ranks** and leaves **1 rank unpurchased**. Every hero's Rank-5 capstone has `min_rank: 10` ([data/hero-rework.json](../data/hero-rework.json)), checked against *current* `hero_rank >= choice.min_rank` ([lua/hero_progression.lua](../lua/hero_progression.lua#L84)). Therefore, the earliest legal purchase for any Rank-5 capstone is **Pick #11** (advancing from Hero Rank 10 to Hero Rank 11 at 220 cumulative XP).
- **Kill and fight XP:** Wesnoth's default `kill_experience = 8` awards `4 XP` per level-0 creep, `8 XP` per level-1 unit (Rank 0–9 hero, level-1 creep, outer tower, barracks), `16 XP` per level-2 unit (Rank 10–19 hero, level-2 creep, inner/base tower), and `24 XP` per Rank-20 hero ([lua/hero_progression.lua](../lua/hero_progression.lua#L168-L171), [clanker/combat.md](combat.md#L55)). Non-lethal combat awards `1 XP` per opponent level (`0 XP` against level-0 creeps).
- **Rework initialization deltas:** Rework heroes receive **no inherited perks** and no generic stat branches. At initialization, **Rider** replaces its saber (`10x2 blade`) with a **lance (`11x2 pierce`)** and **Archer** increases its bow from `7x3` to **`8x3 pierce`** ([lua/hero_progression.lua](../lua/hero_progression.lua#L48-L60)).

### 3. Shop rules, stacking, caps, and map facts (code-verified)

| Rule | Exact code behavior | Source |
| --- | --- | --- |
| Inventory capacity | **3 slots**. Full-inventory purchase is legal **only** if the target item consumes at least one held direct ingredient. | [lua/shop.lua](../lua/shop.lua#L6), [lua/shop.lua](../lua/shop.lua#L84-L87) |
| Ingredient credit & resale | Credits `full_price` of **direct** recipe ingredients only (no transitive credit; e.g., `Crownbreaker` credits `Duelist's Edge` and `Blade`, not `Keen Fang`). Selling pays `full_price // 2`. | [lua/shop.lua](../lua/shop.lua#L43-L78), [tests/shop_regression.lua](../tests/shop_regression.lua#L54-L60) |
| Duplicate stacking | Only `Iron Rivet`, `Padded Vest`, `Ward Bead`, `Keen Fang`, and `Field Dressing` set `stack_duplicates = true`. Duplicates of all other 23 items are ignored by `each_effect()`. | [lua/shop_catalog.lua](../lua/shop_catalog.lua#L58-L109), [lua/shop_effects.lua](../lua/shop_effects.lua#L13-L25) |
| Boots cap | All `cp254-*` items share `math.max` on `movement_points` (**max +1 movement** from boots), while distinct boots still sum `vision_hexes`. | [lua/shop_effects.lua](../lua/shop_effects.lua#L173-L183), [tests/shop_regression.lua](../tests/shop_regression.lua#L31-L33) |
| Vampirism cap | Uses `math.max` (`15%` / `25%` / `30%`). Applies via native `[drains]` on **both offense and retaliation** against heroes and creeps (not structures). | [lua/shop_effects.lua](../lua/shop_effects.lua#L59-L63), [lua/shop_effects.lua](../lua/shop_effects.lua#L125-L130) |
| Universal weapon scaling | Shop damage, extra strikes (`Twinfang Blade`), crit, vampirism, accuracy, and control (`Daze`/`Slow`/`Pin`) apply to **every hero's signature weapon** regardless of melee/ranged or damage type. | [lua/shop_effects.lua](../lua/shop_effects.lua#L102-L160), [lua/shop_control.lua](../lua/shop_control.lua#L18-L32) |
| Critical hit stacking | **No cap** in code. Distinct crit items sum additively with each other and with Duelist's `Critical Strike` (and with `Killing Frenzy`'s 50% retaliation crit). Applies on **offense and retaliation** and against **structures** (only checks `not target.status.invulnerable`). | [lua/hero_combat.lua](../lua/hero_combat.lua#L777-L791) |
| Resistance stacking | **No separate item cap.** Item `resistance_pp` modifies base resistances in both roles. Rework auras (`Guard Aura + Rime Armor`, `Formation`, `Beacon`) and traits (`Anchor Stance`, `Spellshield`) stack additively up to Wesnoth's `max_value = 100`. Resistance does **not** reduce tower pulses or `Ember Brand`. | [lua/shop_effects.lua](../lua/shop_effects.lua#L168-L181), [lua/combat_auras.lua](../lua/combat_auras.lua#L192-L199), [lua/hero_combat.lua](../lua/hero_combat.lua#L521-L533) |
| Control immunities | `Slow` (`Frostbite Bow`) and `Pin` (`Snare Staff`) grant 1 turn of immunity after expiry. **`Daze` (`Breaker Blade`) grants NO immunity turn.** | [lua/shop_control.lua](../lua/shop_control.lua#L23-L44), [lua/shop_control.lua](../lua/shop_control.lua#L81-L109) |
| Temporary HP buffers | `Hold Ground`, `Shield Lock`, `Reserve Orders`, and `Grand Rally` all call `support.grant()`, which keeps only the **highest** active buffer (`if amount <= current then return end`). | [lua/hero_rework_support.lua](../lua/hero_rework_support.lua#L24-L29) |
| Secondary hit rules | `Sweeping Spear`, `Chain Arrow`, `Fireburst`, `Aftershock`, and `Javelin Fan` hit mobile enemies via Lua `harm()` without rolling against secondary target terrain defense/Evasion/Blinding Light, and **never** damage structures. | [lua/hero_combat.lua](../lua/hero_combat.lua#L560-L568), [lua/hero_combat.lua](../lua/hero_combat.lua#L637-L699) |
| Map terrain & structures | `maps/Crownstone_Pass.map` has **0 village hexes (`*^V*`)** and **262 forest hexes** matching `woodcraft_terrain` (`*^F*,*^Qhhf,*^Qhuf`). All towers, barracks, and Crownstones sit on flat terrain (`smallfoot`: 40% defense → **60% base hit chance**, 0% physical/fire/cold resistance, **+10% arcane resistance**). | [maps/Crownstone_Pass.map](../maps/Crownstone_Pass.map), [units/structures.cfg](../units/structures.cfg#L3-L13), [lua/hero_traits.lua](../lua/hero_traits.lua#L7-L8) |

---

## Hero-by-hero builds

All ten openings spend `<= 30g`. All ten skill orders spend exactly 20 picks (out of 21 branch ranks), satisfy `min_rank: 10` at Pick #11 (Hero Rank 10 → 11, 220 cumulative XP), and declare the 1 skipped rank. All item paths obey 3-slot capacity and direct-ingredient credit at every step.

### 1. Crownstone Vanguard (`CP_Hero_Vanguard` — Frontline tank)

- **Base stats:** 42 HP, 5 moves (`smallfoot`), Neutral, `spear` **8x3 pierce melee**. Resistances: `+15%` blade, `0%` pierce, `-15%` impact, `0%` fire/cold/arcane ([units/heroes.cfg](../units/heroes.cfg#L68-L81)).
- **30-gold opening:** `Wooden Shield` (20g) + `Iron Rivet` (10g) = **30g** (0g left; 2/3 slots). Starts at **48 HP**, `+25%` blade, `+10%` pierce, `-5%` impact, and immediately unlocks a 12g `Bulwark Shield` upgrade.
- **Ranked skill order (20/21; skip `Hold Ground 4`):**
  1. `Sweeping Spear 1` (25% front cleave — waveclear & gold)
  2. `Iron Constitution 1` (+4 max HP; note: does not heal on purchase)
  3. `Hold Ground 1` (2 temp HP on first initiated spear hit/turn)
  4. `Sweeping Spear 2` (40% front cleave)
  5. `Anchor Stance 1` (+5% defensive physical resistance)
  6. `Iron Constitution 2` (+8 max HP)
  7. `Hold Ground 2` (4 temp HP)
  8. `Sweeping Spear 3` (60% front cleave)
  9. `Intercept 1` (-5% weapon damage taken by adjacent defending allies/creeps)
  10. `Sweeping Spear 4` (80% front cleave — **Hero Rank 10 / Level 2, 190 XP**)
  11. `Sweeping Spear 5` (**Whirlwind**, `min_rank: 10` met — 80% front + 50% rear 3 hexes, **220 XP**)
  12. `Iron Constitution 3` (+12 max HP)
  13. `Anchor Stance 2` (+10% def phys res)
  14. `Hold Ground 3` (6 temp HP)
  15. `Iron Constitution 4` (+16 max HP → 58 base HP)
  16. `Intercept 2` (-10% ally weapon dmg)
  17. `Anchor Stance 3` (+15% def phys res)
  18. `Intercept 3` (-15% ally weapon dmg)
  19. `Anchor Stance 4` (+20% def phys res)
  20. `Intercept 4` (-20% ally weapon dmg — **Hero Rank 20 / Level 3, 580 XP**)
  - *Skipped 21st rank:* `Hold Ground 4` (6 vs 8 temp HP is lower impact than `Intercept 4` in 3v3; in 1v1, defer `Intercept 1–4` to the end and take `Hold Ground 4` early).
- **Legal 3-slot item path (154g total):**

| Stage | Purchase | Direct credit | Net | Cum. | 3-slot inventory |
| --- | --- | --- | ---: | ---: | --- |
| Turn 2 | `Wooden Shield` (20g) + `Iron Rivet` (10g) | — | 30g | 30g | `[Wooden Shield, Iron Rivet, —]` |
| Trip 1 | `Bulwark Shield` (42g) | Wooden Shield (20) + Iron Rivet (10) | 12g | 42g | `[Bulwark Shield, —, —]` |
| Trip 2 | `Wooden Shield` (20g) + `Padded Vest` (16g) | — | 36g | 78g | `[Bulwark Shield, Wooden Shield, Padded Vest]` |
| Trip 3 | `Bastion Shield` (56g) | Wooden Shield (20) + Padded Vest (16) | 20g | 98g | `[Bulwark Shield, Bastion Shield, —]` |
| Trip 4 | `Blade` (24g) | — | 24g | 122g | `[Bulwark Shield, Bastion Shield, Blade]` |
| Trip 5 | `Breaker Blade` (56g) | Blade (24) | 32g | 154g | `[Bulwark Shield, Bastion Shield, Breaker Blade]` |

  - *Completed stats:* +12 max HP (70 HP at Rank 15), +36% physical resistance (+51% blade / +36% pierce / +21% impact before Anchor Stance), +2 HP/turn outside fountain even after damage, `10x3` spear + **Daze** on initiation.
- **Situational alternatives:**
  - *Anti-magic frontline (158g):* Open `Wooden Shield` (20g) + `Ward Bead` (10g) = 30g → `Spellguard Shield` (48g, net 18g) → `Bastion Shield` (56g, via Shield + Vest) → `Snare Staff` (54g, via `Oak Staff` 20g + 34g) for `+26%` magic resistance + Pin; max `Iron Constitution 4` ahead of `Anchor Stance`.
  - *Bruiser cleave (170g):* Swap Trip 5 from `Breaker Blade` (net 32g) to `Twinfang Blade` (72g, Blade credit 24g → net 48g) for `9x4` spears and 4 Sweeping Spear procs.
- **Counters:** **Pyromancer** (magic bypasses `Anchor Stance`, `Ember Brand` ignores resistance, `Fireburst` punishes allies hugging `Intercept`), **Shieldbearer** (`impact` hits Vanguard's `-15%` weakness and `Aftershock` punishes `Intercept` clumps), **Frostcaller** (`Winter Dread` cuts spear + cleave raw; `Frozen Crossing` kites 5-move engage), and **Javelineer / Archer** (unretaliated ranged poke + `Frostbite Bow` Slow).

---

### 2. Crownstone Archer (`CP_Hero_Archer` — Ricochet marksman)

- **Base stats:** 36 HP, 5 moves (`smallfoot`), Neutral, rework `bow` **8x3 pierce ranged** ([units/heroes.cfg](../units/heroes.cfg#L83-L96), [lua/hero_progression.lua](../lua/hero_progression.lua#L55-L58)). Resistances: `-15%` blade, `0%` pierce, `+15%` impact, `0%` fire/cold/arcane.
- **30-gold opening:** `Hunter's Bow` (20g) + `Iron Rivet` (10g) = **30g** (0g left; 2/3 slots). Immediately gives `10x3` initiating bow vs creeps (kills 20 HP melee creeps in 2 hits), `+1` vision in fog, and `39 HP`, with both pieces crediting core upgrades.
- **Ranked skill order (20/21; skip `Quiet Draw 4`):**
  1. `Chain Arrow 1` (1 bounce at 50% raw pierce)
  2. `Aimed Shot 1` (+10% offensive hit chance; no free rank-0 floor in rework)
  3. `Steady Aim 1` (+1 dmg per consecutive hit, up to +2; Chain Arrow inherits it)
  4. `Chain Arrow 2` (2 bounces)
  5. `Aimed Shot 2` (+20% hit)
  6. `Chain Arrow 3` (3 bounces)
  7. `Steady Aim 2` (up to +3 dmg)
  8. `Chain Arrow 4` (4 bounces)
  9. `Aimed Shot 3` (+30% hit)
  10. `Woodcraft 1` (+1 forest vision, -5% enemy hit in forest — **Hero Rank 10 / Level 2, 190 XP**)
  11. `Chain Arrow 5` (**Tenfold Volley**, `min_rank: 10` met — **10 bounces** per landed arrow, **220 XP**)
  12. `Aimed Shot 4` (+40% hit, cap 90%)
  13. `Steady Aim 3` (up to +4 dmg)
  14. `Steady Aim 4` (up to +5 dmg)
  15. `Woodcraft 2` (+2 forest vision, -10% enemy hit)
  16. `Woodcraft 3` (+3 forest vision, -15% enemy hit)
  17. `Woodcraft 4` (Forest Ambush)
  18. `Quiet Draw 1` (+1 ranged retal dmg in forest; *0 villages on main map*)
  19. `Quiet Draw 2` (+2)
  20. `Quiet Draw 3` (+3 — **Hero Rank 20 / Level 3, 580 XP**)
  - *Skipped 21st rank:* `Quiet Draw 4` (only applies to ranged retaliation in forest; zero villages exist on `Crownstone_Pass.map`).
- **Legal 3-slot item path (198g standard 3-slot; 252g late luxury):**

| Stage | Purchase | Direct credit | Net | Cum. | 3-slot inventory |
| --- | --- | --- | ---: | ---: | --- |
| Turn 2 | `Hunter's Bow` (20g) + `Iron Rivet` (10g) | — | 30g | 30g | `[Hunter's Bow, Iron Rivet, —]` |
| Trip 1 | `Blade` (24g) | — | 24g | 54g | `[Hunter's Bow, Iron Rivet, Blade]` |
| Trip 2 | `Twinfang Blade` (72g) | Iron Rivet (10) + Blade (24) | 38g | 92g | `[Hunter's Bow, Twinfang Blade, —]` |
| Trip 3 | `Harrier Bow` (60g) | Hunter's Bow (20) | 40g | 132g | `[Harrier Bow, Twinfang Blade, —]` |
| Trip 4 | `Duelist's Edge` (66g) | — *(or stage Blade 24 + 42)* | 66g | 198g | `[Harrier Bow, Twinfang Blade, Duelist's Edge]` |
| Luxury | `Crownbreaker` (120g) | Duelist's Edge (66) | 54g | 252g | `[Harrier Bow, Twinfang Blade, Crownbreaker]` |

  - *Completed stats (198g):* 39 HP, +1 vision, `11x4` bow (`12x4` vs heroes), **35% crit**, +5% initiating hit chance (to 90%), +2 moves on kill. *(At 252g luxury: `13x4` / `14x4` vs heroes, **50% crit**.)*
- **Situational alternatives:**
  - *Anti-dive / forest control (172g):* Open `Hunter's Bow` (20g) + `Ward Bead` (10g) = 30g → `Frostbite Bow` (58g, net 28g; Slow!) → `Wooden Shield` (20g) + `Iron Rivet` (10g) → `Bulwark Shield` (42g, net 12g; fixes `-15%` blade weakness to `-3%`) → `Twinfang Blade` (72g, via Blade 24g + 48g); move `Woodcraft 1–4` up to Picks #6–9.
- **Counters:** **Duelist** (`blade` hits `-15%` weakness, melee takes no bow reply, `Evasion 4` forces `Aimed Shot 4` just to hit at 60%), **Rider** (gap-closing `Lance Charge` with no bow reply), **isolated positioning** (`Chain Arrow` requires 1-hex adjacency — isolated targets take 0 bounces), and **Shieldbearer / General / Frostcaller** (high pierce resistance + `Winter Dread` crush 50% pierce bounces).

---

### 3. Crownstone Pyromancer (`CP_Hero_Pyromancer` — Cluster damage)

- **Base stats:** 33 HP (lowest in roster), 5 moves (`smallfoot`), Neutral, `fireball` **8x3 fire ranged**. Resistances: `-5%` blade, `0%` pierce/impact, `+25%` fire, `-25%` cold, `0%` arcane ([units/heroes.cfg](../units/heroes.cfg#L98-L111)).
- **30-gold opening:** `Oak Staff` (20g) + `Iron Rivet` (10g) = **30g** (0g left; 2/3 slots). Patches fragile 33 HP to **39 HP**, improves cold resistance from `-25%` to `-19%`, adds `+1` safe recovery, and feeds both `Twinfang Blade` and `Soulleech Staff`.
- **Ranked skill order (20/21; skip `Spellshield 4`):**
  1. `Fireburst 1` (20% fire splash adjacent to target)
  2. `Ember Brand 1` (3 true dmg x 1 turn on first direct offensive hit)
  3. `Fireburst 2` (30% splash)
  4. `Ember Brand 2` (3 true dmg x 2 turns = 6)
  5. `Fireburst 3` (40% splash)
  6. `Cinderfield 1` (2 fire dmg trap on target hex once/turn)
  7. `Ember Brand 3` (4x2 = 8 true dmg)
  8. `Fireburst 4` (50% splash)
  9. `Backdraft 1` (+2 fire burst on first ranged retaliation hit)
  10. `Ember Brand 4` (5x2 = 10 true dmg — **Hero Rank 10 / Level 2, 190 XP**)
  11. `Fireburst 5` (**Inferno**, `min_rank: 10` met — **65% fire splash**, **220 XP**)
  12. `Cinderfield 2` (4 fire dmg)
  13. `Backdraft 2` (+4 fire retal)
  14. `Cinderfield 3` (6 fire dmg)
  15. `Cinderfield 4` (8 fire dmg)
  16. `Backdraft 3` (+6 fire retal)
  17. `Backdraft 4` (+8 fire retal)
  18. `Spellshield 1` (+5% arcane/fire/cold res)
  19. `Spellshield 2` (+10% mag res)
  20. `Spellshield 3` (+15% mag res — **Hero Rank 20 / Level 3, 580 XP**)
  - *Skipped 21st rank:* `Spellshield 4` (against Frostcaller + Lightkeeper, advance `Spellshield 1–4` to Picks #6–9 and skip `Backdraft 4` or `Cinderfield 4`).
- **Legal 3-slot item path (202g total; 256g luxury):**

| Stage | Purchase | Direct credit | Net | Cum. | 3-slot inventory |
| --- | --- | --- | ---: | ---: | --- |
| Turn 2 | `Oak Staff` (20g) + `Iron Rivet` (10g) | — | 30g | 30g | `[Oak Staff, Iron Rivet, —]` |
| Trip 1 | `Blade` (24g) | — | 24g | 54g | `[Oak Staff, Iron Rivet, Blade]` |
| Trip 2 | `Twinfang Blade` (72g) | Iron Rivet (10) + Blade (24) | 38g | 92g | `[Oak Staff, Twinfang Blade, —]` |
| Trip 3 | `Soulleech Staff` (64g) | Oak Staff (20) | 44g | 136g | `[Soulleech Staff, Twinfang Blade, —]` |
| Trip 4 | `Duelist's Edge` (66g) | — *(or stage Blade 24 + 42)* | 66g | 202g | `[Soulleech Staff, Twinfang Blade, Duelist's Edge]` |

  - *Completed stats (202g):* 39 HP, `+6%` mag res, `12x4` fireballs (`13x4` vs heroes = 4 `Fireburst` splashes!), **30% vampirism** (offense & defense), **20% crit**. *(Optional luxury: `Crownbreaker` net 54g → 256g total.)*
- **Situational alternatives:**
  - *Anti-Frostcaller / Control Pyro (152g):* Open `Oak Staff` (20g) + `Ward Bead` (10g) = 30g → `Snare Staff` (54g, net 24g; `+12%` mag res + Pin) → `Breaker Blade` (56g, via `Blade` 24g + 32g; `+8%` phys res + ranged Daze) → `Bulwark Shield` (42g; `+12%` phys res, +7 HP).
- **Counters:** **Frostcaller** (chaotic night `14x2` cold into `-25%` cold weakness deals `17` per hit — 2-shotting base 33 HP Pyromancer — while `Frost Mend 4` cleanses `Ember Brand` and `Winter Dread` cuts `Fireburst`), **Duelist / Rider** (melee ignores `Backdraft` and takes zero fireball retaliation), and **`Mender's Staff` (50g) / `Radiant Mend 4`** (cleanse `Ember Brand` before it ticks).

---

### 4. Crownstone Shieldbearer (`CP_Hero_Shieldbearer` — Counter-tank)

- **Base stats:** 46 HP (highest in roster), 4 moves (slowest in roster; `smallfoot`), Neutral, `mace` **10x2 impact melee**. Resistances: `+20%` blade, `+20%` pierce, `0%` impact, `-25%` fire, `-10%` cold, `0%` arcane ([units/heroes.cfg](../units/heroes.cfg#L113-L126)).
- **30-gold opening:** `Marching Boots` (20g) + `Iron Rivet` (10g) = **30g** (0g left; 2/3 slots). Fixes the 4-move bottleneck to **5 moves / +1 vision** and pushes HP to **49**, with both pieces upgrading cleanly into `Ironclad Greaves` and `Twinfang Blade`.
- **Ranked skill order (20/21; skip `Heavy Footing 4`):**
  1. `Aftershock 1` (Ring 1: 25% impact wave from self and target)
  2. `Shield Lock 1` (2 temp HP after surviving any enemy attack, once/round)
  3. `Aftershock 2` (Ring 1: 50%)
  4. `Shock 1` (+2 direct / +1 wave on consecutive hits, offense & retaliation)
  5. `Guard Aura 1` (+5% adjacent ally physical resistance, offense & defense)
  6. `Aftershock 3` (Rings 1–2: 50% / 25%)
  7. `Shield Lock 2` (4 temp HP)
  8. `Aftershock 4` (Rings 1–3: 50% / 25% / 12.5%)
  9. `Shock 2` (+3 direct / +1 wave)
  10. `Heavy Footing 1` (-5% first defensive physical hit — **Hero Rank 10 / Level 2, 190 XP**)
  11. `Aftershock 5` (**Earthshatter**, `min_rank: 10` met — **100% / 50% / 25%** across 3 rings, **220 XP**)
  12. `Shock 3` (+4 direct / +2 wave)
  13. `Shield Lock 3` (6 temp HP)
  14. `Guard Aura 2` (+10% ally phys res)
  15. `Shock 4` (+5 direct / +2 wave)
  16. `Shield Lock 4` (8 temp HP)
  17. `Guard Aura 3` (+15% ally phys res)
  18. `Guard Aura 4` (+20% ally phys res)
  19. `Heavy Footing 2` (-10% first phys hit)
  20. `Heavy Footing 3` (-15% first phys hit — **Hero Rank 20 / Level 3, 580 XP**)
  - *Skipped 21st rank:* `Heavy Footing 4` (single-hit physical reduction only; against Rider `Lance Charge`, prioritize `Heavy Footing 1–4` earlier and skip `Guard Aura 4` in 1v1).
- **Legal 3-slot item path (172g total):**

| Stage | Purchase | Direct credit | Net | Cum. | 3-slot inventory |
| --- | --- | --- | ---: | ---: | --- |
| Turn 2 | `Marching Boots` (20g) + `Iron Rivet` (10g) | — | 30g | 30g | `[Marching Boots, Iron Rivet, —]` |
| Trip 1 | `Padded Vest` (16g) | — | 16g | 46g | `[Marching Boots, Iron Rivet, Padded Vest]` |
| Trip 2 | `Ironclad Greaves` (52g) | Marching Boots (20) + Padded Vest (16) | 16g | 62g | `[Ironclad Greaves, Iron Rivet, —]` |
| Trip 3 | `Blade` (24g) | — | 24g | 86g | `[Ironclad Greaves, Iron Rivet, Blade]` |
| Trip 4 | `Twinfang Blade` (72g) | Iron Rivet (10) + Blade (24) | 38g | 124g | `[Ironclad Greaves, Twinfang Blade, —]` |
| Trip 5 | `Spellguard Shield` (48g) | — *(or stage Shield 20 / Bead 10)* | 48g | 172g | `[Ironclad Greaves, Twinfang Blade, Spellguard Shield]` |

  - *Completed stats:* 52 HP, 5 moves, +1 vision, **`11x3` mace** (unlocks **two** `Shock` streak strikes and **three** `Aftershock` waves per combat!), `+40%` blade/pierce, `+20%` impact, `-11%` fire, `+4%` cold, `+14%` arcane.
- **Situational alternatives:**
  - *Pure physical aura tank (150g):* Open `Wooden Shield` (20g) + `Iron Rivet` (10g) = 30g → `Bulwark Shield` (42g, net 12g) → `Ironclad Greaves` (52g, via Boots + Vest) → `Bastion Shield` (56g) for 58 HP, 5 moves, `+58%` blade/pierce, `+38%` impact, and `+2 HP/turn` outside fountain; max `Guard Aura 4` + `Shield Lock 4` ahead of `Shock`.
- **Counters:** **Pyromancer** (`fire` hits `-25%` weakness, bypasses `Heavy Footing`, takes zero mace reply), **Frostcaller** (`cold` hits `-10%` weakness, `Frozen Crossing` drops 4–5 move Shieldbearer to 1–2 moves, `Winter Dread` cuts `Earthshatter`), and **Javelineer / Archer** (ranged `Kite` or `Frostbite Bow` Slow denies melee contact).

---

### 5. Crownstone Duelist (`CP_Hero_Duelist` — Single-target assassin)

- **Base stats:** 34 HP, 6 moves (`smallfoot`), Neutral, `saber` **6x4 blade melee**. Resistances: `+20%` blade, `-20%` pierce, `0%` impact/fire/cold/arcane ([units/heroes.cfg](../units/heroes.cfg#L128-L141)).
- **30-gold opening:** `Blade` (24g; **bank 6g**, 1/3 slots). Because Duelist starts with 4 strikes, `Blade` adds `+8` raw damage per combat immediately (`8x4 = 32` raw) and credits `Duelist's Edge` (needing only 36g earned on Trip 1).
- **Ranked skill order (20/21; skip `Ghost Step 4`):**
  1. `Flurry 1` (+1 dmg → `7x4`)
  2. `Flurry 2` (+1 dmg, +1 strike → `7x5`)
  3. `Evasion 1` (50% minimum defense on all passable terrain)
  4. `Critical Strike 1` (10% crit, offense & retaliation)
  5. `Riposte 1` (+1 dmg per missed/absent enemy reply)
  6. `Evasion 2` (60% min defense)
  7. `Critical Strike 2` (20% crit)
  8. `Critical Strike 3` (30% crit)
  9. `Critical Strike 4` (40% crit)
  10. `Flurry 3` (+2 dmg, +1 strike → `8x5` — **Hero Rank 10 / Level 2, 190 XP**)
  11. `Critical Strike 5` (**Killing Frenzy**, `min_rank: 10` met — **100% offensive crit x2**, 50% retal crit, **220 XP**)
  12. `Flurry 4` (+2 dmg, +2 strikes → `8x6`)
  13. `Evasion 3` (70% min defense)
  14. `Evasion 4` (**80% min defense** on all passable terrain, including flat/water!)
  15. `Riposte 2` (+2 dmg/exchange)
  16. `Riposte 3` (+3 dmg/exchange)
  17. `Riposte 4` (+4 dmg/exchange)
  18. `Ghost Step 1` (+1 max move & vision → 7)
  19. `Ghost Step 2` (+2 max move & vision → 8)
  20. `Ghost Step 3` (Skirmisher — *replaces* the +2 move/vision bonus, dropping back to 6 moves; **Hero Rank 20 / Level 3, 580 XP**)
  - *Skipped 21st rank:* `Ghost Step 4` (forest-only concealment on `Crownstone_Pass.map`, breaks on adjacency or attack). Note the **Ghost Step 2→3 tradeoff**: holding at Rank 19 preserves 8 moves/vision; Pick #20 trades 2 moves/vision for Skirmisher ([lua/hero_traits.lua](../lua/hero_traits.lua#L177-L184)).
- **Legal 3-slot item path (204g standard 3-slot; 258g late luxury):**

| Stage | Purchase | Direct credit | Net | Cum. | 3-slot inventory |
| --- | --- | --- | ---: | ---: | --- |
| Turn 2 | `Blade` (24g; bank 6g) | — | 24g | 24g | `[Blade, —, —]` |
| Trip 1 | `Duelist's Edge` (66g) | Blade (24) | 42g | 66g | `[Duelist's Edge, —, —]` |
| Trip 2 | `Blade` (24g) | — | 24g | 90g | `[Duelist's Edge, Blade, —]` |
| Trip 3 | `Twinfang Blade` (72g) | Blade (24) | 48g | 138g | `[Duelist's Edge, Twinfang Blade, —]` |
| Trip 4 | `Crimson Blade` (66g) | — *(or stage Siphon Vial 22 + 44)* | 66g | 204g | `[Duelist's Edge, Twinfang Blade, Crimson Blade]` |
| Luxury | `Crownbreaker` (120g) | Duelist's Edge (66) | 54g | 258g | `[Crownbreaker, Twinfang Blade, Crimson Blade]` |

  - *Completed stats (204g):* 37 HP, `13x7` saber (`14x7` vs heroes → **`28x7` native under Killing Frenzy BEFORE Riposte!**), **70% retaliation crit** (`50% + 20%`), **25% vampirism** (heals off Killing Frenzy's doubled native damage!). *(At 258g luxury: `15x7` / `16x7` vs heroes → `32x7` native Frenzy, **85% retal crit**.)*
- **Situational alternatives:**
  - *Anti-pierce skirmisher (180g):* Open `Wooden Shield` (20g) + `Iron Rivet` (10g) = 30g → `Bulwark Shield` (42g, net 12g; cuts `-20%` pierce weakness to `-8%`, 41 HP) → `Twinfang Blade` (72g, via `Blade` 24g + 48g) → `Crimson Blade` (66g); rush `Evasion 1–4` at Picks #3–6.
  - *Guaranteed retaliation crit:* Replace `Crimson Blade` with `Duelist's Edge` + `Crownbreaker` (`50% + 35% + 20% = 105%` retaliation crit).
- **Counters:** **Defense-bypassing secondary damage** (`Pyromancer` `Fireburst`, `Shieldbearer` `Aftershock`, `Archer` `Chain Arrow`, `Javelineer` `Javelin Fan` launched off an adjacent creep/ally ignore `Evasion 4` completely), **accuracy stacking** (`Aimed Shot 4` +40%, `Good Fortune 4` +20%, `Guiding Light 4` +20%), and **shop control** (`Breaker Blade` Daze strips Killing Frenzy initiation; `Frostbite Bow` Slow halves saber damage and moves).

---

### 6. Crownstone Rider (`CP_Hero_Rider` — Mounted finisher)

- **Base stats:** 39 HP, 8 moves (`mounted`), Neutral, rework `lance` **11x2 pierce melee** ([units/heroes.cfg](../units/heroes.cfg#L143-L156), [lua/hero_progression.lua](../lua/hero_progression.lua#L50-L54)). Resistances: `+20%` blade, `-25%` pierce, `+10%` impact, `0%` fire/cold/arcane.
- **30-gold opening:** `Blade` (24g; **bank 6g**, 1/3 slots). Immediately raises lance to `13x2` (`floor(13 * 1.25) = 16x2` at `Lance Charge 1`; `floor(13 * 1.75) = 22x2` at `Lance Charge 3`, one-shotting 20 HP melee creeps on Strike 1 with zero retaliation) and credits `Crimson Blade`.
- **Ranked skill order (20/21; skip `Trailblazer 4`):**
  1. `Momentum 1` (1 follow-up/turn with half-move refund)
  2. `Lance Charge 1` (+25% weapon dmg both sides on offense)
  3. `Trailblazer 1` (sand/hills/frozen 1; forest/reef 2)
  4. `Lance Charge 2` (+50% both sides)
  5. `Momentum 2` (2 follow-ups/turn)
  6. `Second Wind 1` (+2 HP on first offensive hero/creep kill/turn)
  7. `Lance Charge 3` (+75% both sides)
  8. `Momentum 3` (3 follow-ups/turn)
  9. `Lance Charge 4` (+100% both sides — one-shots creeps!)
  10. `Momentum 4` (4 follow-ups/turn — **Hero Rank 10 / Level 2, 190 XP**)
  11. `Momentum 5` (**Unbroken Charge**, `min_rank: 10` met — **5 follow-ups with FULL movement refund**, **220 XP**)
  12. `Trailblazer 2` (forest/reef drop to 1 move)
  13. `Recon 1` (ignore night vision penalty)
  14. `Recon 2` (+1 move & vision → 9)
  15. `Second Wind 2` (+4 HP)
  16. `Recon 3` (+2 moves & vision → 10)
  17. `Recon 4` (+3 moves & vision → **11 moves / 11 vision**)
  18. `Second Wind 3` (+6 HP)
  19. `Second Wind 4` (+8 HP)
  20. `Trailblazer 3` (shallow water/swamp/cave/fungus drop to 2 moves — **Hero Rank 20 / Level 3, 580 XP**)
  - *Skipped 21st rank:* `Trailblazer 4` (water/swamp cost 1 vs 2 is minor on an 11-move Rider using `Wwf` fords, which already cost 1 at Trailblazer 1).
- **Legal 3-slot item path (204g standard 3-slot; 258g late luxury):**

| Stage | Purchase | Direct credit | Net | Cum. | 3-slot inventory |
| --- | --- | --- | ---: | ---: | --- |
| Turn 2 | `Blade` (24g; bank 6g) | — | 24g | 24g | `[Blade, —, —]` |
| Trip 1 | `Crimson Blade` (66g) | Blade (24) | 42g | 66g | `[Crimson Blade, —, —]` |
| Trip 2 | `Blade` (24g) | — | 24g | 90g | `[Crimson Blade, Blade, —]` |
| Trip 3 | `Twinfang Blade` (72g) | Blade (24) | 48g | 138g | `[Crimson Blade, Twinfang Blade, —]` |
| Trip 4 | `Duelist's Edge` (66g) | — | 66g | 204g | `[Crimson Blade, Twinfang Blade, Duelist's Edge]` |
| Luxury | `Crownbreaker` (120g) | Duelist's Edge (66) | 54g | 258g | `[Crimson Blade, Twinfang Blade, Crownbreaker]` |

  - *Completed stats (204g):* 42 HP, `16x3` lance (`17x3` vs heroes → **`34x3` under Lance Charge 4!**), **25% vampirism** (heals 8 HP per hit vs heroes, offsetting Lance Charge retaliation), **20% crit**. *(At 258g luxury: `36x3` vs creeps/structures, **`38x3`** vs heroes, **35% crit** → 76 dmg crits!)*
- **Situational alternatives:**
  - *Anti-pierce bruiser (180g):* Open `Wooden Shield` (20g) + `Iron Rivet` (10g) = 30g → `Bulwark Shield` (42g, net 12g; raises pierce resistance from `-25%` to `-13%`, 46 HP) → `Crimson Blade` (66g, via `Blade` 24g + 42g) → `Twinfang Blade` (72g); hold `Lance Charge` at Rank 1–2 when fighting melee tanks.
- **Counters:** **Vanguard / Shieldbearer** (high pierce resistance lets them survive `Lance Charge` and return **doubled** retaliation — Vanguard's base `8x3` spear retaliates for `20x3` into Rider's `-25%` pierce weakness against `Lance Charge 4`!), **Archer / Javelineer** (pierce hits `-25%` weakness), and **movement/action locks** (`Snare Staff` Pin caps Rider to 1 move even *after* Momentum kills via `cap_pin_moves`; `Frozen Crossing` caps Momentum refunds via `cap_frozen_moves`; `Breaker Blade` Daze prevents the opening kill).

---

### 7. Crownstone Javelineer (`CP_Hero_Javelineer` — Ranged skirmisher)

- **Base stats:** 39 HP, 5 moves (`smallfoot`), Neutral, `javelin` **10x2 pierce ranged**. Resistances: `0%` blade, `+15%` pierce, `-20%` impact, `0%` fire/cold/arcane ([units/heroes.cfg](../units/heroes.cfg#L158-L171)).
- **30-gold opening:** `Blade` (24g; **bank 6g**, 1/3 slots). Immediately raises javelin to `12x2` (kills 16 HP ranged creeps and boosts `Javelin Fan` raw) and needs only 26g earned on Trip 1 to complete `Breaker Blade` (56g).
- **Ranked skill order (20/21; skip `Set Javelin 4`):**
  1. `Javelin Quiver 1` (+1 dmg → `11x2`)
  2. `Kite 1` (regain up to 1 move after initiated combat)
  3. `Javelin Quiver 2` (+1 dmg, +1 strike → `11x3`)
  4. `Javelin Fan 1` (25% front flank pierce on initiating hits)
  5. `Kite 2` (2 moves)
  6. `Javelin Fan 2` (50% front flanks)
  7. `Javelin Quiver 3` (+2 dmg, +1 strike → `12x3`)
  8. `Javelin Fan 3` (75% front flanks)
  9. `Javelin Fan 4` (100% front flanks)
  10. `Javelin Quiver 4` (+2 dmg, +2 strikes → `12x4` — **Hero Rank 10 / Level 2, 190 XP**)
  11. `Javelin Fan 5` (**Javelin Barrage**, `min_rank: 10` met — 100% front flanks + 5 forward ring-2 hexes at 50%, **220 XP**)
  12. `Kite 3` (3 moves)
  13. `Kite 4` (4 moves)
  14. `Pinpoint Throw 1` (+5% first-throw hit when starting turn unadjacent)
  15. `Pinpoint Throw 2` (+10%)
  16. `Set Javelin 1` (Firststrike while defending vs ranged)
  17. `Pinpoint Throw 3` (+15%)
  18. `Pinpoint Throw 4` (+20%)
  19. `Set Javelin 2` (Firststrike +5% ranged pierce res)
  20. `Set Javelin 3` (Firststrike +10% ranged pierce res — **Hero Rank 20 / Level 3, 580 XP**)
  - *Skipped 21st rank:* `Set Javelin 4` (+5% pierce resistance exclusively when defending against ranged pierce).
- **Legal 3-slot item path (180g total):**

| Stage | Purchase | Direct credit | Net | Cum. | 3-slot inventory |
| --- | --- | --- | ---: | ---: | --- |
| Turn 2 | `Blade` (24g; bank 6g) | — | 24g | 24g | `[Blade, —, —]` |
| Trip 1 | `Breaker Blade` (56g) | Blade (24) | 32g | 56g | `[Breaker Blade, —, —]` |
| Trip 2 | `Blade` (24g) | — | 24g | 80g | `[Breaker Blade, Blade, —]` |
| Trip 3 | `Twinfang Blade` (72g) | Blade (24) | 48g | 128g | `[Breaker Blade, Twinfang Blade, —]` |
| Trip 4 | `Ironclad Greaves` (52g) | — *(or stage Boots 20 + 32)* | 52g | 180g | `[Breaker Blade, Twinfang Blade, Ironclad Greaves]` |

  - *Completed stats:* 42 HP, **6 max moves** (raises `Kite 4`'s `max_moves` ceiling!), +1 vision, `+18%` blade / `+33%` pierce / `-2%` impact, **`15x5` javelin** (5 `Javelin Fan` triggers + 98.98% Daze chance at 60% hit).
  - *Item anti-synergy note:* Do **not** buy `Harrier Bow` expecting its `+2` kill-move refund to add on top of `Kite 2+`; rework combat takes `math.max` ([lua/hero_combat.lua](../lua/hero_combat.lua#L168), [lua/hero_combat.lua](../lua/hero_combat.lua#L179-L192)).
- **Situational alternatives:**
  - *Carry / anti-Archer duelist (180g, or 234g luxury):* Take `Set Javelin 1` at Pick #4 and build `Blade` (24g) → `Twinfang Blade` (72g, net 48g) → `Duelist's Edge` (66g) → `Bulwark Shield` (42g) = **180g** (upgrade `Duelist's Edge` → `Crownbreaker` for +54g → **234g**).
- **Counters:** **Shieldbearer** (`impact` hits `-20%` weakness, melee takes no javelin reply, high pierce resistance blunts `Javelin Fan`), **Rider / Duelist** (high movement/Skirmisher closes past `Kite` with zero melee retaliation), and **Frostcaller / Lightkeeper** (`Frost Mend 4` / `Radiant Mend 4` cleanse `Breaker Blade` Daze; `Frozen Crossing` and `Snare Staff` Pin cap `Kite`'s post-combat movement refund).

---

### 8. Crownstone General (`CP_Hero_General` — Army commander)

- **Base stats:** 41 HP, 5 moves (`smallfoot`), Neutral, `sword` **8x3 blade melee**. Resistances: `+10%` blade, `+15%` pierce, `-20%` impact, `-5%` fire, `0%` cold/arcane ([units/heroes.cfg](../units/heroes.cfg#L173-L186)).
- **30-gold opening:** `Wooden Shield` (20g) + `Field Dressing` (10g) = **30g** (0g left; 2/3 slots). Starts at **44 HP**, `+20%` blade, `+25%` pierce, `-10%` impact, `+1` safe recovery, and completes `Banner Buckler` for 20g on Trip 1.
- **Ranked skill order (20/21; skip `Reserve Orders 4`):**
  1. `Leadership 1` (+5% ally hero/creep offense & defense dmg; no free rank-0 aura in rework)
  2. `Formation 1` (+5% ally defensive resistance to all 6 types)
  3. `Good Fortune 1` (+5% ally offense & defense hit chance, cap 90%)
  4. `Grand Rally 1` (radius 1 + 2 temp HP to closest ally/creep)
  5. `Grand Rally 2` (radius 2 — lets General step out of adjacent splash)
  6. `Leadership 2` (+10% ally dmg)
  7. `Formation 2` (+10% ally def res)
  8. `Grand Rally 3` (radius 3)
  9. `Good Fortune 2` (+10% ally hit)
  10. `Grand Rally 4` (radius 4 — **Hero Rank 10 / Level 2, 190 XP**)
  11. `Grand Rally 5` (**Field Command**, `min_rank: 10` met — **radius 5** aura coverage, **220 XP**)
  12. `Leadership 3` (+15% ally dmg)
  13. `Formation 3` (+15% ally def res)
  14. `Leadership 4` (+20% ally dmg)
  15. `Formation 4` (+20% ally def res)
  16. `Good Fortune 3` (+15% ally hit)
  17. `Good Fortune 4` (+20% ally hit)
  18. `Reserve Orders 1` (2 temp HP to lowest-HP% *adjacent* allied hero)
  19. `Reserve Orders 2` (4 temp HP)
  20. `Reserve Orders 3` (6 temp HP — **Hero Rank 20 / Level 3, 580 XP**)
  - *Skipped 21st rank:* `Reserve Orders 4` (`Reserve Orders` stays strictly `distance == 1`, unaffected by `Grand Rally`, and does not stack with `Grand Rally`'s 2 temp HP on the same hero; [lua/hero_rework_support.lua](../lua/hero_rework_support.lua#L68-L91)). **1v1 caveat:** In 1v1 there are no allied heroes, so `Reserve Orders` has zero valid targets and serves only as end-of-tree filler.
- **Legal 3-slot item path (152g total):**

| Stage | Purchase | Direct credit | Net | Cum. | 3-slot inventory |
| --- | --- | --- | ---: | ---: | --- |
| Turn 2 | `Wooden Shield` (20g) + `Field Dressing` (10g) | — | 30g | 30g | `[Wooden Shield, Field Dressing, —]` |
| Trip 1 | `Banner Buckler` (50g) | Wooden Shield (20) + Field Dressing (10) | 20g | 50g | `[Banner Buckler, —, —]` |
| Trip 2 | `Oak Staff` (20g) + `Field Dressing` (10g) | — | 30g | 80g | `[Banner Buckler, Oak Staff, Field Dressing]` |
| Trip 3 | `Mender's Staff` (50g) | Oak Staff (20) + Field Dressing (10) | 20g | 100g | `[Banner Buckler, Mender's Staff, —]` |
| Trip 4 | `Ironclad Greaves` (52g) | — *(or stage Boots 20 + 32)* | 52g | 152g | `[Banner Buckler, Mender's Staff, Ironclad Greaves]` |

  - *Completed stats:* 49 HP, 6 moves, +1 vision, `+30%` blade / `+35%` pierce / `0%` impact, `+6%` mag res, `+2` safe recovery, and **`+7 HP/turn` adjacent ally/creep healing + Burn cleanse** at 100g!
- **Situational alternatives:**
  - *1v1 / frontline control commander (164g):* Open `Wooden Shield` (20g; bank 10g) → `Padded Vest` (16g) → `Bastion Shield` (56g, net 20g) → `Blade` (24g) → `Breaker Blade` (56g, net 32g; `10x3` sword + Daze) → `Ironclad Greaves` (52g). In 2v2/3v3 pocket-tank drafts, take `Reserve Orders 1–4` at Picks #6–9.
- **Counters:** **Focus-firing General directly** (none of General's auras or ally-healing items buff General himself), **Shieldbearer** (`impact` hits `-20%` weakness and `Aftershock` punishes aura/heal formations), and **Pyromancer / Archer / Javelineer** (splash/chain punishes allies grouping around `Banner Buckler` / `Mender's Staff` / `Reserve Orders`).

---

### 9. Crownstone Frostcaller (`CP_Hero_Frostcaller` — Damage suppression and sustained healing)

- **Base stats:** 34 HP, 5 moves (`smallfoot`), **Chaotic** (`+25%` night, `-25%` day), `frost` **11x2 cold ranged**. Resistances: `0%` blade, `-5%` pierce, `0%` impact, `-25%` fire, `+25%` cold, `0%` arcane ([units/heroes.cfg](../units/heroes.cfg#L188-L202)).
- **30-gold opening:** `Oak Staff` (20g) + `Field Dressing` (10g) = **30g** (0g left; 2/3 slots). Patches 34 HP → **37 HP**, trims `-25%` fire weakness to `-19%`, adds `+2` safe recovery, and upgrades directly into `Mender's Staff` for 20g on Trip 1.
- **Ranked skill order (20/21; skip `Frozen Crossing 4`):**
  1. `Frost Mend 1` (2 HP adjacent ally/creep heal)
  2. `Cold Snap 1` (+1 cold dmg per allied direct hit until Frostcaller's next turn)
  3. `Winter Dread 1` (-5% enemy weapon dmg within 1 hex, offense & defense)
  4. `Frost Mend 2` (4 HP heal)
  5. `Frost Mend 3` (6 HP heal)
  6. `Frost Mend 4` (8 HP heal + **full debuff cleanse** even at full HP)
  7. `Winter Dread 2` (-10%, 1 hex)
  8. `Winter Dread 3` (-15%, 1 hex)
  9. `Winter Dread 4` (-20%, 1 hex)
  10. `Rime Armor 1` (+5% adjacent ally phys res — **Hero Rank 10 / Level 2, 190 XP**)
  11. `Winter Dread 5` (**Whiteout**, `min_rank: 10` met — **-30% enemy weapon dmg within 3 hexes**, **220 XP**)
  12. `Cold Snap 2` (+2 cold/allied hit)
  13. `Cold Snap 3` (+3 cold/allied hit)
  14. `Cold Snap 4` (+4 cold/allied hit)
  15. `Rime Armor 2` (+10% ally phys res)
  16. `Rime Armor 3` (+15% ally phys res)
  17. `Rime Armor 4` (+20% ally phys res)
  18. `Frozen Crossing 1` (-1 move on first initiating cold hit)
  19. `Frozen Crossing 2` (-2 moves)
  20. `Frozen Crossing 3` (-3 moves, min 1 — **Hero Rank 20 / Level 3, 580 XP**)
  - *Skipped 21st rank:* `Frozen Crossing 4` (`-3` moves already reduces 5-move heroes to 2 and 4-move Shieldbearer to 1; against Rider/Duelist, take `Frozen Crossing 1–4` early and skip `Rime Armor 4` or `Cold Snap 4`).
- **Legal 3-slot item path (148g total):**

| Stage | Purchase | Direct credit | Net | Cum. | 3-slot inventory |
| --- | --- | --- | ---: | ---: | --- |
| Turn 2 | `Oak Staff` (20g) + `Field Dressing` (10g) | — | 30g | 30g | `[Oak Staff, Field Dressing, —]` |
| Trip 1 | `Mender's Staff` (50g) | Oak Staff (20) + Field Dressing (10) | 20g | 50g | `[Mender's Staff, —, —]` |
| Trip 2 | `Wooden Shield` (20g) + `Field Dressing` (10g) | — | 30g | 80g | `[Mender's Staff, Wooden Shield, Field Dressing]` |
| Trip 3 | `Banner Buckler` (50g) | Wooden Shield (20) + Field Dressing (10) | 20g | 100g | `[Mender's Staff, Banner Buckler, —]` |
| Trip 4 | `Spellguard Shield` (48g) | — *(or stage Shield 20 / Bead 10)* | 48g | 148g | `[Mender's Staff, Banner Buckler, Spellguard Shield]` |

  - *Completed stats:* 45 HP, `+20%` blade/impact, `+15%` pierce, `-5%` fire (nearly erases `-25%` weakness!), `+45%` cold, `+20%` arcane, and **`+15 HP/turn` adjacent ally/creep heal + full cleanse** (`8 Frost Mend + 4 Mender + 3 Banner`)!
- **Situational alternatives:**
  - *Night skirmisher / 1v1 lockdown (162g):* Open `Oak Staff` (20g) + `Iron Rivet` (10g) = 30g → `Soulleech Staff` (64g, net 44g; 30% vampirism on chaotic night `15x2` cold!) → `Breaker Blade` (56g, via `Blade` 24g + 32g; Daze) → `Bulwark Shield` (42g, credits `Iron Rivet` 10g → net 32g). *(Avoid pairing `Snare Staff` Pin with high `Frozen Crossing` because both cap movement to 1.)*
  - *No-Pyromancer mobility swap (146g–152g):* Replace Trip 4 `Spellguard Shield` with `Wayfinder Boots` (46g) or `Ironclad Greaves` (52g) for 6 moves to position `Whiteout`.
- **Counters:** **Pyromancer** (`fire` exploits `-25%` weakness, `Fireburst` punishes allies hugging `Frost Mend`/`Rime Armor`, `Backdraft` punishes Frostcaller initiating), **daytime engages** (chaotic `-25%` drops frost to `8x2`), and **focus-firing Frostcaller first** (cannot self-heal with `Frost Mend`/`Mender`/`Banner` or gain `Rime Armor`).

---

### 10. Crownstone Lightkeeper (`CP_Hero_Lightkeeper` — Group healer and accuracy suppression)

- **Base stats:** 35 HP, 5 moves (`smallfoot`), **Lawful** (`+25%` day, `-25%` night), `lightbeam` **7x3 arcane ranged**. Resistances: `0%` blade, `-20%` pierce, `0%` impact/fire/cold, `+25%` arcane ([units/heroes.cfg](../units/heroes.cfg#L204-L218)).
- **30-gold opening:** `Wooden Shield` (20g) + `Field Dressing` (10g) = **30g** (0g left; 2/3 slots). Immediately halves Lightkeeper's `-20%` pierce weakness to `-10%`, raises HP to **38**, and upgrades for 20g into `Banner Buckler` (which also triggers `Rescue Beacon`; [clanker/hero-rework-verification.md](hero-rework-verification.md#L139)).
- **Ranked skill order (20/21; skip `Guiding Light 4`):**
  1. `Radiant Mend 1` (2 HP adjacent ally/creep heal)
  2. `Blinding Light 1` (-5% enemy hit chance within 1 hex, offense & defense)
  3. `Radiant Mend 2` (4 HP heal)
  4. `Radiant Mend 3` (6 HP heal)
  5. `Radiant Mend 4` (8 HP heal + **full debuff cleanse** even at full HP)
  6. `Blinding Light 2` (-10%, 1 hex)
  7. `Beacon 1` (+5% adjacent allied *hero* defensive magic resistance)
  8. `Blinding Light 3` (-15%, 1 hex)
  9. `Blinding Light 4` (-20%, 1 hex)
  10. `Rescue Beacon 1` (+1 move on next turn when healing an allied hero below half HP — **Hero Rank 10 / Level 2, 190 XP**)
  11. `Blinding Light 5` (**Daybreak**, `min_rank: 10` met — **-30% enemy hit within 3 hexes, 20% floor**, **220 XP**)
  12. `Beacon 2` (+10% ally hero magic def)
  13. `Beacon 3` (+15%)
  14. `Beacon 4` (+20%)
  15. `Rescue Beacon 2` (+2 moves)
  16. `Rescue Beacon 3` (+3 moves)
  17. `Rescue Beacon 4` (+4 moves)
  18. `Guiding Light 1` (+5% hit on *next single strike* by another allied hero)
  19. `Guiding Light 2` (+10%)
  20. `Guiding Light 3` (+15% — **Hero Rank 20 / Level 3, 580 XP**)
  - *Skipped 21st rank:* `Guiding Light 4` (marks only a single allied hero strike, consumed hit or miss; advance `Guiding Light` earlier when paired with Rider's `Lance Charge` or facing an `Evasion 4` Duelist).
- **Legal 3-slot item path (152g total):**

| Stage | Purchase | Direct credit | Net | Cum. | 3-slot inventory |
| --- | --- | --- | ---: | ---: | --- |
| Turn 2 | `Wooden Shield` (20g) + `Field Dressing` (10g) | — | 30g | 30g | `[Wooden Shield, Field Dressing, —]` |
| Trip 1 | `Banner Buckler` (50g) | Wooden Shield (20) + Field Dressing (10) | 20g | 50g | `[Banner Buckler, —, —]` |
| Trip 2 | `Oak Staff` (20g) + `Field Dressing` (10g) | — | 30g | 80g | `[Banner Buckler, Oak Staff, Field Dressing]` |
| Trip 3 | `Mender's Staff` (50g) | Oak Staff (20) + Field Dressing (10) | 20g | 100g | `[Banner Buckler, Mender's Staff, —]` |
| Trip 4 | `Ironclad Greaves` (52g) | — *(or stage Boots 20 + 32)* | 52g | 152g | `[Banner Buckler, Mender's Staff, Ironclad Greaves]` |

  - *Completed stats:* 43 HP, 6 moves, +1 vision, `0%` pierce (fully neutralizes `-20%` weakness), `+20%` blade/impact, `+31%` arcane, `+6%` fire/cold, and **`+15 HP/turn` adjacent ally/creep heal + full cleanse**!
- **Situational alternatives:**
  - *Daytime control / 1v1 Lightkeeper (144g–156g):* Open `Wooden Shield` (20g) + `Iron Rivet` (10g) = 30g → `Bulwark Shield` (42g, net 12g) → `Blade` (24g) → `Breaker Blade` (56g, net 32g; daytime `11x3` arcane with 3-strike Daze + 0% pierce res!) → `Wayfinder Boots` (46g → **144g**) or `Frostbite Bow` (58g → **156g**).
- **Counters:** **Archer / Javelineer / Rider** (pierce hits `-20%` weakness; `Aimed Shot 4` +40% and `Good Fortune 4` +20% counteract `Daybreak`), **secondary splash/chain** (bypasses `Daybreak` and punishes `Radiant Mend`/`Beacon` clustering), and **nighttime focus-fire** (lawful `-25%` drops `lightbeam` to `5x3`, and Lightkeeper cannot self-heal with `Radiant Mend`/`Mender`/`Banner` or gain `Beacon`).

---

## Potentially overpowered combinations (worked examples)

### Declared assumptions for all examples

- **Time of day:** Dawn/Dusk (neutral `0%` modifier) unless explicitly stated.
- **Terrain & target baseline:** Defender stands on flat terrain (`smallfoot` 40% defense → **60% base hit chance**) with **0% resistance** to the incoming damage type unless specified otherwise.
- **Rounding:** Native strike multipliers truncate before time-of-day/resistance rounding ([clanker/combat.md](combat.md#L29)); Lua secondary effects (`Sweeping Spear`, `Chain Arrow`, `Fireburst`, `Aftershock`, `Javelin Fan`, `Cold Snap`, `Cinderfield`, `Backdraft`) use `math.floor(x + 0.5)` ([lua/hero_combat.lua](../lua/hero_combat.lua#L19)).
- **Crit expectation:** Native forecasts exclude random crit rolls; expected crit value is shown explicitly as `damage * (1 + crit_chance)` for single-target primary strikes (Lua crits do not double secondary splash/chain damage, because splash runs on lines 843–910 before `critical_hit` on line 913 of [lua/hero_combat.lua](../lua/hero_combat.lua#L843-L913)).

### Example 1 (Action economy): `Breaker Blade` permadaze loop (`Javelineer` / multi-strikers)

- **Mechanism:** `Breaker Blade` (56g) applies `Daze` on any landed initiating hit against heroes or creeps, removing 1 attack action on the target's next turn (`attacks_left`: `1 → 0`). Unlike `Slow` and `Pin`, `Daze` writes **no immunity variable** ([lua/shop_control.lua](../lua/shop_control.lua#L30), [lua/shop_control.lua](../lua/shop_control.lua#L86-L89)).
- **Calculation (Rank 10 Javelineer, `Javelin Quiver 4` = 4 throws; or `+Twinfang Blade` = 5 throws, 128g total):**
  - At 60% hit chance (flat): probability of landing ≥1 hit is `1 - 0.4^4 = 97.44%` (4 strikes) or **`1 - 0.4^5 = 98.98%`** (5 strikes). Even against 50% defense (forest/hills): `1 - 0.5^4 = 93.75%` (4 strikes) or **`96.88%`** (5 strikes).
  - After applying Daze, `Kite 3–4` moves Javelineer 3–4 hexes away. On the opponent's turn, `attacks_left = 0` prevents any counter-initiation (and blocks Rider from starting a `Momentum` chain). Next turn, Javelineer repeats with **zero immunity lockout** unless the victim has `Frost Mend 4` / `Radiant Mend 4` or retreats to Fountain.
- **Risk level:** **High (mid-game, 56g–128g).** Available on any ranged multi-striker (Javelineer, Archer, Pyromancer, Lightkeeper) by Trip 1–2.

### Example 2 (Single-target burst + defense floor): `Duelist` `Evasion 4` + `Riposte 4` + `Flurry 4` + `Killing Frenzy 5`

- **Mechanism:** `Evasion 4` sets an **80% defense floor** on all passable terrain including flat and shallow water ([lua/hero_traits.lua](../lua/hero_traits.lua#L185-L190), [tests/hero_rework_progression.lua](../tests/hero_rework_progression.lua#L215-L217)). `Killing Frenzy` (`critical_strike 5`) applies native `multiply = 2` on offense *after* `add` specials including `Riposte` ([lua/hero_traits.lua](../lua/hero_traits.lua#L159-L161), [lua/hero_traits.lua](../lua/hero_traits.lua#L203-L205), [clanker/combat.md](combat.md#L31)). Against any unit with 0 melee replies (all 5 ranged heroes and all structures), `cp_riposte_strikes_left == 0` grants `+4` base damage on **every single landed hit** ([lua/hero_combat.lua](../lua/hero_combat.lua#L467-L473)).
- **Calculation (Rank 17 Duelist, standard 204g 3-slot `[Duelist's Edge, Twinfang Blade, Crimson Blade]` vs. ranged hero on flat, 0% blade res, 0 melee replies):**
  - Base saber `6` + `Flurry 4` (`+2`, `+2` strikes) + `Twinfang` (`+1`, `+1` strike) + `Duelist's Edge` (`+3` vs hero) + `Crimson Blade` (`+2`) = **`14` base, `7` strikes**.
  - Under `Killing Frenzy` (`x2` native) + `Riposte 4` (`+4` per landed hit): consecutive landed hits deal **`28, 36, 44, 52, 60, 68, 76`**.
  - **Just 3 hits** (expected hits at 60% = `4.2`) deal **`108` damage** (one-shotting every hero in the roster) and heal `floor(28*0.25) + floor(36*0.25) + floor(44*0.25) = 7 + 9 + 11 = 27 HP` via `Crimson Blade`'s 25% vampirism!
  - Even **pre-Rank-10** (Rank 8: `Flurry 4` + `Riposte 4`, `Twinfang Blade` + `Blade` = 96g, `11x7`), 4 hits deal `11 + 15 + 19 + 23 = 68` damage.
  - Meanwhile, non-accuracy-boosted enemies have only **20% hit chance** against `Evasion 4`, feeding `Riposte` on every whiff while Duelist retaliates with `7` strikes at `70%` crit (`50%` Frenzy + `20%` Edge; or **`105%` guaranteed crit** with `Crownbreaker + Duelist's Edge`).
- **Risk level:** **High (Rank 11+ / late-game).**

### Example 3 (Pair/cluster burst): `Archer` `Tenfold Volley 5` + `Aimed Shot 4` + `Steady Aim 4`

- **Mechanism:** Each landed initiating bow hit launches **10 bounces** at 50% raw pierce that require 1-hex adjacency and **can revisit targets including the primary** ([lua/hero_combat.lua](../lua/hero_combat.lua#L676-L699), [clanker/hero-rework-verification.md](hero-rework-verification.md#L51)). `Steady Aim` raises each consecutive direct hit by `+1` (up to `+5`), and `Chain Arrow` scales from that boosted strike damage.
- **Calculation (Rank 14+ Archer, `[Harrier Bow, Twinfang Blade, Crownbreaker]` 252g, vs. two adjacent 0%-pierce-res heroes on flat; `Aimed Shot 4` +40% → **90% hit chance**):**
  - Base `8` + `Twinfang` (`+1`, `+1` strike) + `Crownbreaker` (`+5` vs hero) = **`14` base, `4` strikes**, `50%` crit (`Harrier 15% + Crownbreaker 35%`).
  - Strike 1 hits (`90%`): `14` direct (expected w/ 50% crit: `21.0`) + `10 * rounded(14/2) = 70` bounce damage (`35` each).
  - Strike 2 hits (`90%`): `15` direct (exp `22.5`) + `10 * rounded(15/2) = 10 * 8 = 80` bounce damage (`40` each).
  - **In just 2 landed arrows (81% chance both hit):** `29` direct (`43.5` expected w/ crit) + **`150` bounce damage** = **~118.5 expected damage to Primary + ~75 to Neighbor**, killing both heroes in a single attack! (Across all 4 arrows if targets survived: `62` direct + `320` bounce damage = `382` non-crit raw!)
  - Even with the leaner **198g** 3-slot build (`Duelist's Edge` instead of `Crownbreaker`, `12` base → `12, 13, 14, 15`), Strikes 1–2 alone deal `25` direct + `10*6 + 10*7 = 130` bounce damage (**~90 to Primary + ~65 to Neighbor**).
- **Risk level:** **High (Rank 11+ whenever two enemies stand adjacent).**

### Example 4 (Action economy + burst): `Rider` `Lance Charge 4` + `Unbroken Charge 5`

- **Mechanism:** `Lance Charge 4` (`multiply = 2.0` on offense) doubles flat item bonuses added to Rider's `11x2` pierce lance ([lua/hero_progression.lua](../lua/hero_progression.lua#L50-L54), [lua/hero_traits.lua](../lua/hero_traits.lua#L193-L195)). `Unbroken Charge` (`momentum 5`) refunds **1 attack and full `max_moves`** up to **5 times per turn** (6 attacks/turn total) on offensive hero/creep kills ([lua/hero_combat.lua](../lua/hero_combat.lua#L551-L558)).
- **Calculation (Rank 11+ Rider, 258g `[Crimson Blade, Twinfang Blade, Crownbreaker]`):**
  - Vs. creeps/structures: `(11 + 2 + 1 + 4) * 2 = 36x3` pierce (`35%` crit). **Every** creep in the game (level-0 `20 HP`, level-1 `28 HP`, level-2 `36 HP`) dies on **Strike 1** with zero retaliation!
  - Rider can wipe an entire 5-creep wave in 5 attacks, refunding **full movement** (`8–11` hexes) after each kill, and still hold a **6th attack + full movement** to charge a hero across the lane for **`(11 + 2 + 1 + 5) * 2 = 38x3`** pierce (`76` on a `35%` crit; **`46` / `92` crit** against `-20%` pierce Duelist/Lightkeeper) while healing `floor(38 * 0.25) = 9 HP` per hit!
  - Against unarmed structures (0% pierce res, no retaliation): `36x3 = 108` raw (`145.8` expected w/ 35% crit) threatens to 1-turn a 100 HP Crownstone if 3 strikes connect (or 2 with a crit).
- **Risk level:** **High (Rank 11+ snowball / wave-to-hero chain).** Note that [data/hero-rework.json](../data/hero-rework.json#L686) already flags `"Test a half-movement fallback if chains dominate."`

### Example 5 (Cone burst + code vs. description discrepancy): `Javelineer` `Javelin Quiver 4` + `Javelin Barrage 5`

- **Mechanism:** [data/hero-rework.json](../data/hero-rework.json#L849) states `"Only the original throws can trigger Javelin Fan."` However, [lua/hero_combat.lua](../lua/hero_combat.lua#L907-L909) invokes `revised_fan()` on **every** landed initiating throw with no strike counter, and [clanker/hero-rework-verification.md](hero-rework-verification.md#L107) confirms: `"Each landed initiating throw produces one Fan, with no recursion or Fan on retaliation."`
- **Calculation (Rank 11+ Javelineer, `[Twinfang Blade, Crownbreaker, Bulwark Shield]` 234g, vs. 3-hero frontline on flat, 0% pierce res, 60% hit → 3 expected hits out of 5):**
  - Base `10` + `Quiver 4` (`+2`, `+2` strikes) + `Twinfang` (`+1`, `+1` strike) + `Crownbreaker` (`+5` vs hero) = **`18x5` pierce ranged** (`35%` crit).
  - At 3 landed hits: Primary takes `54` native (`72.9` expected w/ crit); **each** of the 2 front-flank enemies takes **`54` guaranteed pierce** (no defense roll!); **each** of up to 5 forward ring-2 enemies takes **`27` guaranteed pierce**.
  - Against a 3-hero front line (primary + 2 flanks): **`180.9` expected damage in one attack**, followed by `Kite` retreat.
- **Risk level:** **High (Rank 11+ teamfight cone).**

### Example 6 (3v3 healing + additive resistance deathball): `Frostcaller` + `Lightkeeper` + `Vanguard` / `Shieldbearer`

- **Mechanism:**
  - **Healing:** Each hero occupies a distinct player side (`1, 3, 5` or `2, 4, 6`), so `apply_pulses(side)` heals adjacent allies on **each** support's turn ([lua/gameplay.lua](../lua/gameplay.lua#L601-L618)). On a single support, `Mend 4` (`8`) + `Mender's Staff` (`4`) + `Banner Buckler` (`3`) sum to **`15 HP/turn` + full cleanse** ([tests/shop_regression.lua](../tests/shop_regression.lua#L206)).
  - **Resistance & damage reduction:** `Guard Aura` (`+20%`) + `Rime Armor` (`+20%`) + `Formation` (`+20%` def) + `Anchor Stance` (`+20%` def) + items stack **additively** up to `100%` ([lua/combat_auras.lua](../lua/combat_auras.lua#L192-L199)), while `Whiteout` (`-30%`) and `Intercept 4` (`-20%`) multiply incoming damage separately (`0.70 * 0.80 = 0.56x`; [lua/combat_auras.lua](../lua/combat_auras.lua#L103-L107)).
- **Calculation (3v3 deathball, ~150g per hero):**
  - *Dual-support heal:* `Frostcaller` (`15 HP` + cleanse) + `Lightkeeper` (`15 HP` + cleanse) + frontline `Bastion Shield` (`+2 HP` even after damage) = **`32 HP/round` guaranteed healing + 2 full debuff cleanses/round** + `8` temp HP (`Hold Ground` / `Shield Lock`).
  - *Resistance stack (Vanguard + Shieldbearer + Frostcaller):* Vanguard base (`+15%` blade / `0%` pierce / `-15%` impact) + `Anchor Stance 4` (`+20%`) + `Bastion` (`+16%`) + `Bulwark` (`+12%`) + `Guard Aura 4` (`+20%`) + `Rime Armor 4` (`+20%`) = **`100%` blade (capped from 103%), `88%` pierce, `73%` impact** while defending.
  - Against a `14`-damage physical strike under `Whiteout` (`floor(14 * 0.70) = 9`), Vanguard takes **`0` blade, `1` pierce, or `2` impact** per hit — completely outhealed by Frostcaller alone (`15 + 2 = 17 HP/round`), while enemies targeting adjacent Shieldbearer hit a `0.56x` (`Whiteout` × `Intercept 4`) damage wall!
- **Risk level:** **Medium–High in 3v3** (vulnerable to coordinated `Fireburst` / `Chain Arrow` / `Aftershock` punishing adjacency and to focus-firing the supports, who cannot self-heal).

### Example 7 (Teamfight amp + creep bypass): `Frostcaller` `Cold Snap 4` + multi-strike allies & lane creeps

- **Mechanism:** `Cold Snap 4` marks an enemy hero/creep until Frostcaller's next turn (not consumed on hit). Every direct hit from *any* other ally (offense or retaliation) deals `+4` cold damage via `direct_rework_hit()` ([lua/hero_combat.lua](../lua/hero_combat.lua#L488-L518)). Because `cp_combat_damage` calls `direct_rework_hit()` for non-hero attackers too ([lua/gameplay.lua](../lua/gameplay.lua#L516-L518)), **allied creeps trigger the full `+4` cold damage without their `0.25x` hero-damage penalty**.
- **Calculation:**
  - *With Duelist (`Flurry 4 + Twinfang` = 7 strikes, 60% hit → 4.2 expected hits):* adds **`+16.8` expected cold damage** (`+28` max; **`+21.0` expected / `+35` max** vs. Pyromancer's `-25%` cold resistance, since `rounded(4 * 1.25) = 5`).
  - *With 3 adjacent allied lane creeps (6 strikes @ 60% → 3.6 expected hits):* creeps' native `0.25x` hits deal ~1–2 each (`~5–7` total), but `Cold Snap 4` adds **`+14.4` expected cold damage** (`+18.0` vs. Pyromancer), tripling creep threat against a marked hero.
- **Risk level:** **Medium–High (synergy-dependent; requires Frostcaller landing 1 cold hit first).**

---

## Observed behavior vs. predictions

### Observed in code and automated / GUI tests

- **Exact shop mechanics verified in engine tests:** 3-slot capacity, direct-only ingredient credit (`Crownbreaker` ignoring transitive `Keen Fang`), Boots `+1` movement cap with stacked vision, `Banner Buckler (3) + Mender's Staff (4) + Restoration` additive healing, `Mender's Staff` clearing Burn without cleansing Pin/Daze/Slow, `Restoration` cleansing all control and granting 1-turn Pin/Slow immunity, and `Bastion Shield` healing after taking damage ([tests/shop_regression.lua](../tests/shop_regression.lua#L20-L269)).
- **Exact rework combat & progression verified in engine/GUI tests:**
  - All 10 heroes' `min_rank: 10` capstone gate (earliest purchase Pick #11), 20-rank limit, Level 2/3 transitions, Rider `11x2` lance, `Trailblazer` costs, `Spellshield`, `Iron Constitution` non-healing max HP, `Ghost Step` 2→3 movement-to-Skirmisher replacement, and `Evasion 4` 80% defense on flat and shallow water ([tests/hero_rework_progression.lua](../tests/hero_rework_progression.lua#L9-L218)).
  - `Chain Arrow` Tenfold revisits and 1-hex adjacency rule; `Javelin Quiver` + `Twinfang` firing `Javelin Fan` on every landed initiating throw; `Shock` wave bonus exclusion from primary scaling; `Frozen Crossing` capping `Kite` and `Momentum` refunds; `Cold Snap` strongest-only stacking and ally kill XP; `Reserve Orders` lowest-HP% selection excluding temp HP; `Daybreak + Woodcraft` 20% floor; `Banner Buckler` triggering `Rescue Beacon`; and structure exclusion from `Sweeping Spear`, `Fireburst`, and `Aftershock` ([clanker/hero-rework-verification.md](hero-rework-verification.md#L30-L139)).
  - Code-observed (not yet balance-tested): `Breaker Blade` Daze has no immunity variable in [lua/shop_control.lua](../lua/shop_control.lua#L30-L109); `Ember Brand` bypasses fire resistance in [lua/hero_combat.lua](../lua/hero_combat.lua#L521-L533); `critical_hit` applies to structures in [lua/hero_combat.lua](../lua/hero_combat.lua#L777-L791); `maps/Crownstone_Pass.map` has 0 villages (`*^V*`).

### Predictions (extrapolated — not yet observed in live human matches)

- **`Breaker Blade` permadaze** will feel oppressive in 1v1 and small skirmishes on `Javelineer` (with `Kite`) and multi-strike ranged heroes when no Rank-4 Mend cleanse is drafted.
- **Rank-11 capstones (`Tenfold Volley`, `Killing Frenzy`, `Unbroken Charge`, `Javelin Barrage`)** may swing matches abruptly on Turn 20–30 because their scaling jumps sharply relative to Rank 4.
- **`Duelist` `Evasion 4` + `Riposte 4` + `Killing Frenzy`** may dominate 1v1 and late-game duels against non-splash comps unless enemies build accuracy auras or exploit adjacent-creep splash.
- **3v3 additive physical resistance + dual-support `15 HP/turn` healing** may stall sieges into unbreakable stalemates unless `Pyromancer` (`Fireburst` + true-damage `Ember Brand`) or dive comps burst the supports first.
- **`Crownbreaker` (120g)** may rarely be completed in standard matches under 30 turns because 0 passive gold and declining tier-1/2 creep bounties (`3g`/`1g`) keep most heroes in the `140–205g` band.
- **`Cold Snap 4` + creep waves** may create surprising early/mid-game lane kills if Frostcaller marks an aggressive melee hero inside a friendly wave.

---

## Playtesting agenda

1. **Daze lockdown check (1v1 & 2v2, priority #1):** Play `Javelineer` (`Breaker Blade` rush at 56g + `Kite`) vs. `Vanguard`, `Shieldbearer`, and `Rider` without a healer. Test whether missing Daze immunity creates a no-counterplay lock, and compare against adding a 1-turn `cp_shop_daze_immune` matching `Slow`/`Pin`.
2. **Rank-11 capstone spike pacing (2v2 & 3v3):** Log the turn number and cumulative gold when the first hero hits Rank 10 (190 XP) and Rank 11 (220 XP). Check whether `Tenfold Volley` (pair revisits), `Unbroken Charge` (full-move vs. half-move fallback), `Killing Frenzy` (+ `Riposte 4`), or `Javelin Barrage` (all-throw triggers vs. original-2-throw cap) end games immediately on unlock.
3. **Duelist `Evasion 4` & `Ghost Step 2→3` feel (1v1 & 3v3):** Test whether 80% defense on flat/water is answered reliably by `Aimed Shot`, `Good Fortune`, and adjacent-creep splash, and whether players intentionally avoid `Ghost Step 3` to keep 8 moves/vision.
4. **3v3 sustain & resistance deathball:** Pit `Frostcaller + Lightkeeper + Vanguard` (or `Shieldbearer + Frostcaller + General`) with `Mender's Staff + Banner Buckler` against `Pyromancer + Archer + Duelist`. Track whether additive physical resistance (`Guard + Rime + Formation + Anchor + Shields`) or `32 HP/round` healing requires a resistance/aura cap or support item cap.
5. **Economy & `Crownbreaker` reachability:** Record hero gold at Turns 15, 25, and match end across 1v1, 2v2, and 3v3, especially after barracks fall (when creep bounties drop from 5g → 3g → 1g). Check whether supports reliably reach 100g (`Mender's Staff` + `Banner Buckler`) and whether carries realistically reach 200g–258g.
6. **Code-vs-text cleanup decisions:** Confirm intended design for (a) `Javelin Quiver` wording `"Only the original throws can trigger Javelin Fan"` vs. current all-throw behavior, (b) `Ember Brand` ignoring fire resistance while `Cinderfield`/`Backdraft` respect it, (c) `critical_hit` affecting structures, and (d) village references in `Quiet Draw` / `Ghost Step 4` on a 0-village map.
