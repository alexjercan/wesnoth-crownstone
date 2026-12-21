# Economy and Inventory Balance Analysis (Todo #442)

> Historical record. The hero and item rework (see [hero-item-rework-spec.md](hero-item-rework-spec.md)) replaced the rules tested here and removed the experiment script. Get it from the evaluated revision with Git.

> The live game now pays each player 1 gold per turn from turn 2. This document was written when passive income was 0.

**Evaluated revision:** `d7d0fe7` (`master`, untouched)
**Balance target:** Crownstone Pass (official balance target; Crownstone Lake is compact turbo/duel only)
**Reproducible script:** [`scripts/run_economy_balance_experiments.py`](../scripts/run_economy_balance_experiments.py)

```bash
python3 scripts/run_economy_balance_experiments.py
# Or math/assertions only (skips Wesnoth subprocesses):
python3 scripts/run_economy_balance_experiments.py --skip-engine
```

---

## 0. Evidence Boundary, Existing Stats, and Engine Verification

### Project Stats & Saves Audit
- **Scoreboard & tracking:** [`lua/scoreboard.lua`](../lua/scoreboard.lua) and [`clanker/match-stats.md`](match-stats.md) track per-hero `rank`, `kills`, `deaths`, `assists`, `last_hits`, `gold_earned`, `hero_damage_dealt`, `damage_taken`, and `healing_done` in synced `cp_scoreboard.slot_*` variables.
- **No match logs or saves in repository:** A repository search confirmed there are **no saved match files, replays, or human match telemetry logs** inside the project. Accordingly, this note **does not** infer real win rates, average match lengths, or observed gold distributions.
- **Separation of evidence:**
  - **Engine-Verified Facts (Section 0B):** Directly measured in Wesnoth 1.18.8 (`--nogui`) inside disposable `TemporaryDirectory` profiles without modifying any repository file.
  - **Computed Scenario Models (Sections 1–5):** Deterministic accounting models parsed directly from live [`lua/shop_catalog.lua`](../lua/shop_catalog.lua), [`lua/shop.lua`](../lua/shop.lua), [`lua/shop_effects.lua`](../lua/shop_effects.lua), [`lua/gameplay.lua`](../lua/gameplay.lua), [`lua/hero_progression.lua`](../lua/hero_progression.lua), and [`scenarios/Crownstone_Pass.cfg`](../scenarios/Crownstone_Pass.cfg), with automated assertions for catalog pricing, wave yields, rank XP math, and bounty conservation.

### 0B. Focused Engine Verification (Wesnoth 1.18.8, Disposable Profile)

Running `scripts/run_economy_balance_experiments.py` executes three parallel headless `Crownstone_Pass` runs (`income_0`, `income_1`, `income_2`, Turns 1–6) and asserts 41 engine log records:

| Verification Check | Disposable Variant | Engine-Measured Result |
| --- | --- | --- |
| **Passive income timing (`income=-2` / `-1` / `0`)** | `income_0` (`+0g/t`), `income_1` (`+1g/t`), `income_2` (`+2g/t`) | Turn 1 starts at **`30g` (`gold_earned=0`)** in all three variants (Wesnoth does **not** pay passive income on Turn 1). Turns 2–6 pay exactly `+0 / +1 / +2` per hero turn (`gold = 30 + (turn - 1) * inc`), and `scoreboard.player_row(side).gold_earned` tracks `(turn - 1) * inc` identically on Sides 1 and 2. |
| **Turn-1 30g opening, full-slot credit upgrade & resale** | `income_0` (SW Fountain) | `Wooden Shield` (20g) + `Iron Rivet` (10g) succeeds leaving `0g`; adding `Marching Boots` (20g) fills 3/3 slots; buying `Ward Bead` (10g) fails with `inventory_full`; upgrading to `Bulwark Shield` (42g) succeeds for `12g` net (consuming Shield + Rivet at `30g` full credit) and frees 1 slot (`2/3` occupied); selling `Bulwark Shield` refunds `21g` (`42 // 2`). |
| **Creep kill gold & XP** | `income_0` (`CP_NE_Creep_0/1/2`) | Tier 0: `+5g`, `+4 XP`; Tier 1: `+3g`, `+8 XP`; Tier 2: `+1g`, `+16 XP`. |
| **Hero bounty & live assist eligibility** | `income_0` (Side 3 damages Rank-5 Side 2, Side 1 kills Side 2) | Killer (Side 1): `+30g` (`20 + 2*5`); Assist (Side 3): **`+0g`**, `assists` incremented by `1`. |

---

## 1. Starting 30g and Passive Income (`0`, `+1`, `+2` Gold per Hero Turn)

### Live Rules Used in Model
- **Starting gold:** `30g` per hero; live `income=-2` cancels Wesnoth's `+2` base income (`0g/turn`); `village_gold=0`; loyal upkeep.
- **Wave schedule:** Every `5` turns starting Turn `5` (`3` melee + `2` ranged per lane). Every 5th wave (Turn `25`, `50`, …) adds `1` bonus melee creep at `min(2, tier + 1)`.
- **Decreasing tier gold:** Tier 0 = `5g` (`25g/wave`, `28g` bonus), Tier 1 = `3g` (`15g/wave`, `16g` bonus), Tier 2 = `1g` (`5g/wave`, `6g` bonus).
- **Realization lag assumption:** A wave spawning at Turn `5w` is modeled as realized in shop gold at Turn `5w + 3` (wave walk, clearing, and fountain access). Passive income starts on Turn `2`, matching the engine check (`(turn - 1) * inc`).

### Contrasting Lane-Access / Tempo Scenarios (Computed Models)

Five contrasting trajectories over Turns 1–50:
1. **`zoned_support_0lh`**: `0` last hits/wave, `0` kills/towers (hard-zoned support or roaming).
2. **`low_access_support_1lh`**: `1` last hit/wave, `0` kills/towers (lane support taking occasional creeps).
3. **`contested_lane_2lh`**: `2` last hits/wave + `0.5` bonus creep share (shared 2v2/3v3 lane).
4. **`steady_solo_3lh_1k1t`**: `3` last hits/wave, `1` hero kill (`26g` at T18) + `1` tower (`25g` at T26), enemy lane upgrades to T1 creeps at T30.
5. **`free_farm_carry_5lh_snowball`**: `5` last hits/wave, T1 at T30, T2 at T40, plus `3` hero kills (`24g/30g/36g`), `1` tower (`25g`), and `2` barracks (`35g` each).

| Scenario | Passive | Gold T10 | Gold T20 | Gold T30 | Gold T40 | Gold T50 | Wayfinder (`46g`) | 2-Item Support (`96g`) | 3-Item Std (`168g`) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `zoned_support_0lh` | `+0g/t` | `30` | `30` | `30` | `30` | `30` | Never | Never | Never |
| `zoned_support_0lh` | `+1g/t` | `39` | `49` | `59` | `69` | `79` | **T17** | Never | Never |
| `zoned_support_0lh` | `+2g/t` | `48` | `68` | `88` | `108` | `128` | **T9** | **T34** | Never |
| `low_access_support_1lh` | `+0g/t` | `35` | `45` | `55` | `65` | `75` | T23 | Never | Never |
| `low_access_support_1lh` | `+1g/t` | `44` | `64` | `84` | `104` | `124` | **T12** | **T37** | Never |
| `low_access_support_1lh` | `+2g/t` | `53` | `83` | `113` | `143` | `173` | **T8** | **T24** | T48 |
| `contested_lane_2lh` | `+0g/t` | `40` | `60` | `81` | `101` | `121` | T13 | T38 | Never |
| `contested_lane_2lh` | `+1g/t` | `49` | `79` | `110` | `140` | `170` | **T8** | **T27** | T48 |
| `contested_lane_2lh` | `+2g/t` | `58` | `98` | `139` | `179` | `219` | **T8** | **T19** | T38 |
| `steady_solo_3lh_1k1t` | `+0g/t` | `45` | `101` | `157` | `175` | `193` | T13 | T18 | T38 |
| `steady_solo_3lh_1k1t` | `+1g/t` | `54` | `120` | `186` | `214` | `242` | T8 | T18 | T28 |
| `steady_solo_3lh_1k1t` | `+2g/t` | `63` | `139` | `215` | `253` | `291` | T8 | T18 | T26 |
| `free_farm_carry_5lh_snowball` | `+0g/t` | `55` | `154` | `272` | `373` | `383` | T8 | T13 | T23 |
| `free_farm_carry_5lh_snowball` | `+1g/t` | `64` | `173` | `301` | `412` | `432` | T8 | T13 | T20 |
| `free_farm_carry_5lh_snowball` | `+2g/t` | `73` | `192` | `330` | `451` | `481` | T8 | T12 | T20 |

### Income Takeaways
- **Ratio compression vs. flat gold:** `+1g/turn` adds `+5g/wave` (equal to 1 Tier-0 creep) and `+2g/turn` adds `+10g/wave` (equal to 2 Tier-0 creeps). At Turn 30:
  - Under `+0g/t`, a snowballing carry (`272g`) has **4.9×** the gold of a `1 LH/wave` support (`55g`).
  - Under `+1g/t`, the ratio compresses to **3.6×** (`301g` vs. `84g`) while adding only `+29g` to the carry (moving the carry's 3-item spike by 3 turns, T23 → T20) and moving the `1 LH/wave` support's first recipe from **T23 → T12**.
  - Under `+2g/t`, the ratio compresses further to **2.9×** (`330g` vs. `113g`), **but** even a `0 LH/wave` hero finishes `Wayfinder Boots` by Turn 9 without killing a single creep, and a snowballing carry reaches `481g` by Turn 50 (worsening late gold surplus).
- **Resale pivot friction:** Because resale returns `full_price // 2` (`Marching Boots` loses `10g`, `Bulwark Shield` loses `21g`, `Duelist's Edge` loses `33g`), `+1g/t` also recovers a basic-item swap in 10 turns instead of stalling a low-farm hero permanently.
- **Fit for Crownstone Pass:** **`+1g/hero turn` (`income=-1`)** is the cleaner Pass candidate: it establishes a floor for zoned heroes and supports without making last-hitting optional (`+2g/t` gives `10g/wave` passively, which equals an entire contested lane's creep income).

---

## 2. Creep Kill XP: Live `4 / 8 / 16` vs. Flat `4` per Creep Tier

### Wave Yield Comparison (Kill XP Separated from Combat XP)

In Wesnoth 1.18 (`kill_experience=8`, `combat_experience=1`), killing a creep awards kill XP **instead of** combat XP; non-lethal combat against a creep awards `level` combat XP (`0 / 1 / 2` for T0 / T1 / T2). The table separates **kill XP** from **combat XP**:

| Wave Type | Creeps | Gold | Live Kill XP (`4/8/16`) | Flat-4 Kill XP (`4/4/4`) | Separate Combat XP (if 1 non-lethal trade/creep) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Tier 0 Regular | 5 | `25g` | `20` | `20` | `0` |
| Tier 0 Bonus (W5, W10, …) | 6 (5 T0 + 1 T1) | `28g` | `28` | `24` | `1` (from the T1 bonus creep) |
| Tier 1 Regular | 5 | `15g` | `40` | `20` | `5` |
| Tier 1 Bonus | 6 (5 T1 + 1 T2) | `16g` | `56` | `24` | `7` |
| Tier 2 Regular | 5 | `5g` | `80` | `20` | `10` |
| Tier 2 Bonus | 6 (5 T2 + 1 T2) | `6g` | `96` | `24` | `12` |

### Rank Breakpoints & Timing (Creep Kill XP Only)

Live hero progression ([`lua/hero_progression.lua`](../lua/hero_progression.lua)): `cost(r) = 10 + 2r`, cumulative XP `C(R) = R(9 + R)`:
- **Rank 4:** `52 XP` | **Rank 5 (Signature):** `70 XP` | **Rank 6 (R4 skills):** `90 XP`
- **Rank 10 (Lv2 transform, hero kill XP 8 → 16, respawn 3t):** `190 XP`
- **Rank 11 (Capstone):** `220 XP` | **Rank 15:** `360 XP` | **Rank 20 (Max / Lv3, respawn 6t):** `580 XP`

Table shows the **wave spawn turn** (`5 * wave`) on which a hero farming `3` or `5` creeps per wave (plus the bonus creep every 5th wave) crosses each rank from **creep kill XP alone** (excluding hero kills and non-lethal combat XP):

| Scenario (Barracks Loss Timing) | Kill XP Mode | R5 (`70`) | R10 (`190`) | R11 (`220`) | R20 (`580`) |
| --- | --- | ---: | ---: | ---: | ---: |
| Intact barracks (`3 LH/wave`) | Live `4/8/16` | T30 | T75 | T85 | >T100 |
| Intact barracks (`3 LH/wave`) | Flat `4` | T30 | T75 | T90 | >T100 |
| Intact barracks (`5 LH/wave`) | Live `4/8/16` | T20 | T50 | T55 | >T100 |
| Intact barracks (`5 LH/wave`) | Flat `4` | T20 | T50 | T55 | >T100 |
| **1 Barracks down at W5 (T25)** (`3 LH/wave`) | Live `4/8/16` | T25 | **T50** | **T50** | >T100 |
| **1 Barracks down at W5 (T25)** (`3 LH/wave`) | Flat `4` | T30 | T75 | T90 | >T100 |
| **1 Barracks down at W5 (T25)** (`5 LH/wave`) | Live `4/8/16` | T20 | **T35** | **T40** | **T80** |
| **1 Barracks down at W5 (T25)** (`5 LH/wave`) | Flat `4` | T20 | T50 | T55 | >T100 |
| **2 Barracks down at W5/W7 (T25/T35)** (`3 LH/wave`) | Live `4/8/16` | T25 | **T40** | **T45** | **T80** |
| **2 Barracks down at W5/W7 (T25/T35)** (`3 LH/wave`) | Flat `4` | T30 | T75 | T90 | >T100 |
| **2 Barracks down at W5/W7 (T25/T35)** (`5 LH/wave`) | Live `4/8/16` | T20 | **T35** | **T35** | **T55** |
| **2 Barracks down at W5/W7 (T25/T35)** (`5 LH/wave`) | Flat `4` | T20 | T50 | T55 | >T100 |

### Creep XP Takeaways
- **Quantifying the Barracks Paradox:** Under live `4/8/16` kill XP, taking an enemy barracks cuts their lane gold (`25g -> 15g -> 5g`), **but** if the defender clears upgraded waves safely near their fountain, their Rank 11 Capstone accelerates by **15–45 turns** (`T55 -> T35` at 5 LH/wave; `T85 -> T45` at 3 LH/wave), and Rank 20 becomes reachable by **Turn 55** from creep kills alone.
- **What Flat `4` changes:** Flat `4` kill XP completely removes the Barracks Paradox while leaving intact-barracks pacing virtually unchanged (only `-4 XP` per bonus wave at T25/T50).
- **Separate Combat XP note:** Even under Flat `4` kill XP, higher-tier creeps have more HP (`20 -> 28 -> 36` melee) and level `1/2`, so non-lethal trades against T1/T2 creeps still award `+1` or `+2` **combat XP** per engagement (up to `+5` to `+10` combat XP/wave if every creep takes a non-lethal hit first). That is a mild, natural defender consolation rather than a 4× XP explosion.

---

## 3. Deterministic Integer Hero Bounty Splits

### Live Assist Definition & Scope Constraints
- **Unchanged payouts:** Towers (`25g`), Barracks (`35g`), and Creeps (`5/3/1g`) stay killer-only and unchanged.
- **Total conservation:** Hero kill bounty remains `B(r) = 20 + 2r` (`20g` at R0 to `60g` at R20); `killer + sum(assists) == B(r)` for every rank `r ∈ [0, 20]` and assist count `k`.
- **Eligible assist rule ([`lua/scoreboard.lua`](../lua/scoreboard.lua)):** An enrolled enemy hero (`contributor ~= killer.side`) who dealt `> 0` effective HP damage to `victim` within `SIDES_PER_ROUND = 8` side-turns (one full 8-side round, including empty slots). *Live edge case:* off-map delayed damage (`absent_source_id`, e.g., Burn/Cinderfield from a dead caster) counts for `hero_damage_dealt` but does **not** stamp assist eligibility; a split using live assist eligibility inherits that rule automatically.
- **Remainder rules compared:**
  - **`remainder-to-killer` (recommended):** `pool = (B * assist_num) // assist_den`, `each_assist = pool // k`, `killer = B - k * each_assist`. Strictly symmetric across assists with **zero side-order bias**, and `k = 0` pays `100%` to the killer.
  - **`slot-order`:** Distributes `pool % k` as `+1g` to the lowest-numbered assisting side(s). Introduces deterministic side-slot bias (favors Side 1/2 over Side 5/6) whenever `pool` is odd with `k = 2`.

### Integer Payout Table (Selected Ranks, Conserved Across All Ranks 0–20)

| Victim Rank (`B`) | Assists (`k`) | Live `100/0` | `70/30` (Rem → Killer) | `60/40` (Rem → Killer) | `70/30` (Slot Order) | `60/40` (Slot Order) |
| --- | ---: | --- | --- | --- | --- | --- |
| **R0** (`20g`) | `0` / `1` / `2` | `20` / `20` / `20` | `20` / `14 + [6]` / `14 + [3, 3]` | `20` / `12 + [8]` / `12 + [4, 4]` | `20` / `14 + [6]` / `14 + [3, 3]` | `20` / `12 + [8]` / `12 + [4, 4]` |
| **R1** (`22g`) | `0` / `1` / `2` | `22` / `22` / `22` | `22` / `16 + [6]` / `16 + [3, 3]` | `22` / `14 + [8]` / `14 + [4, 4]` | `22` / `16 + [6]` / `16 + [3, 3]` | `22` / `14 + [8]` / `14 + [4, 4]` |
| **R2** (`24g`) | `0` / `1` / `2` | `24` / `24` / `24` | `24` / `17 + [7]` / **`18 + [3, 3]`** | `24` / `15 + [9]` / **`16 + [4, 4]`** | `24` / `17 + [7]` / `17 + [4, 3]` | `24` / `15 + [9]` / `15 + [5, 4]` |
| **R5** (`30g`) | `0` / `1` / `2` | `30` / `30` / `30` | `30` / `21 + [9]` / **`22 + [4, 4]`** | `30` / `18 + [12]` / `18 + [6, 6]` | `30` / `21 + [9]` / `21 + [5, 4]` | `30` / `18 + [12]` / `18 + [6, 6]` |
| **R10** (`40g`) | `0` / `1` / `2` | `40` / `40` / `40` | `40` / `28 + [12]` / `28 + [6, 6]` | `40` / `24 + [16]` / `24 + [8, 8]` | `40` / `28 + [12]` / `28 + [6, 6]` | `40` / `24 + [16]` / `24 + [8, 8]` |
| **R15** (`50g`) | `0` / `1` / `2` | `50` / `50` / `50` | `50` / `35 + [15]` / **`36 + [7, 7]`** | `50` / `30 + [20]` / `30 + [10, 10]` | `50` / `35 + [15]` / `35 + [8, 7]` | `50` / `30 + [20]` / `30 + [10, 10]` |
| **R20** (`60g`) | `0` / `1` / `2` | `60` / `60` / `60` | `60` / `42 + [18]` / `42 + [9, 9]` | `60` / `36 + [24]` / `36 + [12, 12]` | `60` / `42 + [18]` / `42 + [9, 9]` | `60` / `36 + [24]` / `36 + [12, 12]` |

### 3v3 Team-Fight Redistribution Illustration (6 Kills, Total Conserved = `198g`)
Kills at victim ranks `[1, 3, 5, 8, 10, 12]`: Carry gets 4 kills + 1 assist, Bruiser gets 2 kills + 2 assists, Support gets 0 kills + 5 assists (3 with `k=1`, 2 with `k=2`):

| Scheme | Carry | Bruiser | Support | Team Total |
| --- | ---: | ---: | ---: | ---: |
| Live `100/0` | `124g` | `74g` | **`0g`** | `198g` |
| **`70/30` (Rem → Killer)** | `94g` (`-30g`) | `75g` (`+1g`) | **`29g`** | `198g` |
| **`60/40` (Rem → Killer)** | `82g` (`-42g`) | `75g` (`+1g`) | **`41g`** | `198g` |

**Takeaway:** Because total team gold is strictly conserved, hero bounty splits **cannot** inflate team economy or worsen late-game surpluses. **`70/30` (remainder to killer)** keeps solo/carry kills decisive (`70%+` to killer) while paying a participating 3v3 support `~29g` across 5 assists—nearly an entire recipe upgrade fee—without requiring last-hit steals. `60/40` is slightly friendlier to supports (`+41g`) if 3v3 playtests still leave supports gold-starved.

---

## 4. Inventory Slots: Live `3 General` vs. `3 General + 1 Utility Slot`

### Why Live `category` Alone Is Insufficient (Broad Effect-Based Whitelist)

Inspecting all 28 items in [`lua/shop_catalog.lua`](../lua/shop_catalog.lua) shows that live `category` labels are mixed across combat and utility roles:
- **Live `category = "Utility"` contains 3 offensive/control items:** `Soulleech Staff` (`+1` weapon damage/strike), `Frostbite Bow` (offensive `Slow`), and `Snare Staff` (offensive `Pin`).
- **Live `category = "Defense"` / `"Attack"` contain 3 utility/mobility/vision/sustain items:** `Ironclad Greaves` (Boots: `+1 MP`, `+1` vision, `+10%` phys res), `Bastion Shield` (`+2` recovery per turn, `+16%` phys res), and `Hunter's Bow` (`+1` vision, creep-only initiation damage, `0` hero damage).

**Proposed effect-based eligibility rule (`utility_slot = true`):**
An item is eligible for the Utility slot if it grants **mobility (Boots), vision, sustain/recovery/ally-healing, or cleanse/counter-control**, AND grants **no** direct hero weapon damage (`weapon_damage_per_strike`), **no** extra strikes (`strikes_per_combat`), **no** crit chance, **no** offensive accuracy, and **no** offensive hit-control (`Slow`/`Pin`/`Daze`).

| Item (Price) | Live Category | Effect-Based Utility? | Qualifying / Disqualifying Effects |
| --- | --- | --- | --- |
| `Marching Boots` (`20g`) | Utility | **Yes** | Boots (`+1 MP`), vision (`+1`) |
| `Wayfinder Boots` (`46g`) | Utility | **Yes** | Boots (`+1 MP`), vision (`+2`), safe recovery (`+2`) |
| `Ironclad Greaves` (`52g`) | **Defense** | **Yes** | Boots (`+1 MP`), vision (`+1`), `+10%` phys res *(missed by category-only)* |
| `Field Dressing` (`10g`, stack) | Utility | **Yes** | Safe recovery (`+1`) |
| `Oak Staff` (`20g`) | Utility | **Yes** | Safe recovery (`+1`), `+6%` mag res, `+3` HP |
| `Siphon Vial` (`22g`) | Utility | **Yes** | Vampirism sustain (`15%`, no weapon dmg) |
| `Banner Buckler` (`50g`) | Utility | **Yes** | Ally heal (`+3`), `+10%` phys res, `+4` HP |
| `Mender's Staff` (`50g`) | Utility | **Yes** | Ally heal (`+4`) + Burn cleanse, safe rec (`+2`), `+6%` mag res, `+4` HP |
| `Bastion Shield` (`56g`) | **Defense** | **Yes (Broad)** / No (Strict) | Recovery per turn (`+2`), `+16%` phys res, `+5` HP *(heavy defense)* |
| `Hunter's Bow` (`20g`) | **Attack** | **Yes** | Vision (`+1`), `+2` vs creeps only (`0` hero dmg) *(missed by category-only)* |
| `Frostbite Bow` (`58g`) | **Utility** | **No** | Excluded: offensive `Slow` |
| `Snare Staff` (`54g`) | **Utility** | **No** | Excluded: offensive `Pin` |
| `Soulleech Staff` (`64g`) | **Utility** | **No** | Excluded: `+1` weapon damage/strike |
| All other 15 items | Attack / Defense | **No** | Pure combat stats, crit, strikes, or offensive `Daze` |

*(Future counter-control, cleanse, or true-sight items naturally inherit `utility_slot = true` through the same explicit tag.)*

### Legal Builds, Spend Ceilings, and Stat Ceilings (Live Duplicate Rules)

Only 5 basics allow duplicate stacking (`Iron Rivet`, `Padded Vest`, `Ward Bead`, `Keen Fang`, `Field Dressing`). Under [`lua/shop_effects.lua`](../lua/shop_effects.lua), non-stacking duplicates have no effect, Boots cap at `+1 MP`, and Vampirism takes the highest value. Enumerating all effective-legal full builds:

| Metric | Live 3 General Slots | 3+1 Broad Utility (10 items) | 3+1 Strict Utility (9 items, no Bastion) | Delta (Live → 3+1 Broad) |
| --- | ---: | ---: | ---: | --- |
| Effective-legal full builds | `3,416` | `30,956` | `27,896` | `9.1×` |
| **Max Spend Ceiling** | **`258g`** | **`314g`** | **`310g`** | **`+56g`** (`+21.7%`) |
| Max Weapon Damage / Strike | `+8` (`+10` init vs hero) | `+8` (`+10` init vs hero) | `+8` (`+10` init vs hero) | **`0` (unchanged)** |
| Max Bonus Strikes | `+1` | `+1` | `+1` | **`0` (unchanged)** |
| Max Item Crit Chance | `+70%` | `+70%` | `+70%` | **`0` (unchanged)** |
| Max Physical Resistance | `+38%` | **`+48%`** | **`+48%`** | **`+10 pp`** |
| Max Magical Resistance | `+32%` | **`+38%`** | **`+38%`** | **`+6 pp`** |
| Max Bonus HP | `+16` | **`+20`** | **`+20`** | **`+4 HP`** |
| Max Vision Bonus | `+4` | **`+5`** | **`+5`** | **`+1` hex** |
| Max Safe Recovery / Turn | `+5` | **`+6`** | **`+6`** | **`+1` HP/turn** |
| Max Boots MP / Vampirism / Ally Heal | `+1` / `30%` / `+7` | `+1` / `30%` / `+7` | `+1` / `30%` / `+7` | **`0` (unchanged)** |

**Key structural finding:**
- **Zero offensive burst inflation:** Because direct weapon damage, extra strikes, crit, accuracy, and offensive control are excluded from the Utility slot, **maximum burst (`+8/+10` dmg, `+1` strike, `+70%` crit) is identical** to 3 slots.
- **Defensive ceiling rises by `+10%` phys res (`38% → 48%`) even under Strict Utility:** Because `Bastion Shield` can still sit in a General slot while `Ironclad Greaves` (`+10%` phys res) or `Banner Buckler` (`+10%` phys res) sits in the Utility slot, excluding `Bastion Shield` from Utility does **not** lower the `48%` physical resistance ceiling—it only drops max spend from `314g` to `310g`.
- **Real gameplay win:** Carries and 4-MP tanks can keep `Wayfinder Boots` or `Ironclad Greaves` in the Utility slot without paying a core-slot tax, and supports can carry Boots + `Mender's Staff` + `Banner Buckler` + one defensive/control slot.

### Handling the First 30g Shop and Full-Slot Ingredient Credit

1. **Turn-1 30g Shop:** With `30g` starting gold, there are `66` effective-legal 1–3 item openings (unchanged by 3+1). A hero buying `Marching Boots` (`20g`) + `Iron Rivet` (`10g`) auto-routes `Marching Boots` into the Utility slot and `Iron Rivet` into General Slot 1, leaving **2 General slots open** instead of 1—reducing early ingredient-clutter without increasing Turn-1 combat stats.
2. **Full-Slot Upgrades & Credit Routing:**
   - **Auto-routing on purchase:** Utility-eligible items fill the Utility slot first if empty, otherwise a General slot; non-utility items can only occupy General slots.
   - **Cross-slot ingredient credit:** Upgrading consumes matching direct ingredients from **any** slot (General or Utility) at `100%` full catalog credit, matching live [`lua/shop.lua`](../lua/shop.lua).
   - **Explicit edge case to specify before implementation:** Suppose General Slots 1–3 are full of non-ingredients, and the Utility slot holds `Oak Staff` (`20g`). Buying `Mender's Staff` (`50g`, Utility-eligible) consumes `Oak Staff` and lands cleanly in the Utility slot. Buying `Soulleech Staff` (`64g`, **not** Utility-eligible) using `Oak Staff` as credit cannot land in the Utility slot—`shop.lua` must either reject with `no_general_slot` (unless an existing General-slot item is Utility-eligible and auto-swaps into the freed Utility slot) so a non-utility item can never bypass the slot restriction.

---

## 5. Late `1,000g` Surplus: Can Prices Alone Solve It?

Live spend ceilings are **`258g`** (3 slots, max carry kit: `Crownbreaker` 120 + `Twinfang` 72 + `Duelist's Edge` 66) and **`168g`** (typical 3-slot kit: `Wayfinder` 46 + `Bastion` 56 + `Duelist's Edge` 66). Even `3+1 Broad Utility` caps at **`314g`**.

Testing blanket price multipliers and advanced-fee-only multipliers against a `1,000g` late bank and early-access timing (`Wayfinder` at `10g/wave`, `Duelist's Edge` at `15g/wave`, `+0g/t` passive):

| Price Scaling Mode | Std 3-Slot Kit | Surplus from `1,000g` | Max 3-Slot Kit | Surplus from `1,000g` | Wayfinder (`10g/w`) | Duelist's Edge (`15g/w`) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| **Live (`1.00×`)** | `168g` | **`832g`** | `258g` | **`742g`** | T13 | T18 |
| Fees only `1.25×` | `182g` | `818g` | `286g` | `714g` | T13 | T18 |
| Fees only `1.50×` | `196g` | `804g` | `312g` | `688g` | T18 | T23 |
| Fees only `2.00×` | `224g` | `776g` | `366g` | `634g` | T23 | T23 |
| Blanket `1.25×` | `210g` | `790g` | `322g` | `678g` | T18 | T23 |
| Blanket `1.50×` | `252g` | `748g` | `387g` | `613g` | T23 | T28 |
| Blanket `2.00×` | `336g` | `664g` | `516g` | `484g` | **T38** | **T38** |
| Blanket `3.00×` | `504g` | `496g` | `774g` | `226g` | **T58** | **T63** |

### Early Access vs. Late Sinks
- **Prices alone cannot solve a `1,000g` surplus:** Even tripling every item price (`3.00×`) still leaves **`496g`** unspent on a standard 3-slot kit (`226g` on the max carry kit) while pushing a contested laner's first finished recipe from **Turn 13 → Turn 58**—completely breaking early/mid-game access.
- **Keep early access and late sinks separate:**
  - **Early access (Turns 1–25)** is governed by `30g` starting gold, basic item prices (`10–24g`), first-recipe fees (`42–72g`), passive income (`+1g/t`), and assist splits (`70/30`). Do **not** raise base/first-tier prices to chase a marathon surplus.
  - **Late sinks (Turns 35+)** require dedicated top-end spending outlets once 3 (or 3+1) slots are full—for example: (a) additional Tier-3 capstone upgrades (`110–140g` like `Crownbreaker`) for defense/support/utility lines, (b) bounded late-game consumables or team/siege buffs (with strict caps so they break stalemates rather than inflating 1v1 burst), or (c) match-ending tempo tools.

---

## 6. Limits of This Analysis

1. **No live match telemetry:** Without human 2v2/3v3 Pass match logs, lane-access rates (`0–5 LH/wave`), kill rates, and match durations are explicit scenario assumptions, not empirical averages.
2. **Engine verification scope:** The disposable Wesnoth 1.18.8 runs verified exact live income timing (`Turn 2+`), scoreboard accounting, shop credit/full-slot/resale rules, creep kill XP/gold, and assist window counting. They did **not** play full 50-turn human or AI matches or prototype the `3+1` UI/slot code in-engine.
3. **Combat XP & PvP XP excluded from Section 2 tables:** Real matches include hero kill XP (`8` at Lv1, `16` at Lv2) and non-lethal combat XP (`1–2` per engagement vs. Lv1/2 units), so real rank-up turns will be earlier than the creep-kill-only bounds in Section 2.
4. **Resale & travel opportunity cost:** Scenario models apply a uniform `+3`-turn wave-to-shop lag; real fountain trips on Pass cost ~4–5 turns of lane presence and depend on hero movement and respawn timing.
5. **Defensive ceiling under 3+1:** Raising max item physical resistance from `+38%` to `+48%` (`+10 pp`) should be spot-checked against tank/bruiser combat math if `3+1` advances to playtest.

---

## 7. Staged Recommendations (Crownstone Pass)

Test changes in small, isolated stages on Crownstone Pass (keep Crownstone Lake as compact turbo/duel):

1. **Stage 1 — Economy floor & XP sanity (lowest UI/code surface, no catalog churn):**
   - Test **`+1g/hero turn` (`income=-1`)** vs. live `0g/t` (skip `+2g/t` unless Stage 1 still leaves supports unable to finish a first recipe by Turn 15).
   - Test **Flat `4` creep kill XP** across Tiers 0/1/2 while keeping `5g/3g/1g` declining creep gold, eliminating the Barracks Paradox.
   - Test **`70/30` hero bounty split (remainder to killer)** using live `scoreboard.lua` assist eligibility (`<= 8` side-turns), keeping tower/barracks/creep payouts unchanged.
2. **Stage 2 — Inventory expansion (`3 General + 1 Utility Slot`):**
   - Implement an explicit `utility_slot = true` tag in `shop_catalog.lua` using the **broad effect-based whitelist** (including `Ironclad Greaves`, `Hunter's Bow`, and sustain/vision/boots/cleanse items; excluding `Frostbite Bow`, `Snare Staff`, and `Soulleech Staff`).
   - Enforce clear full-slot credit routing (cross-slot ingredient credit, never placing a non-utility output in the Utility slot) and spot-check the `+48%` physical resistance ceiling on tanks.
3. **Stage 3 — Late-game sinks (only after Stage 1–2 pacing data from real Pass matches):**
   - Do **not** use blanket price hikes to absorb late gold. If real Pass matches still stall with large late banks, add targeted Tier-3 capstones (`110–140g`) or stalemate-breaking late consumables rather than raising early recipe prices.
