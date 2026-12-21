# Combat Balance Experiments (Todo #441)

> Historical record. The hero and item rework (see [hero-item-rework-spec.md](hero-item-rework-spec.md)) replaced the rules tested here and removed the experiment script. Get it from the evaluated revision with Git.

**Evaluated revision:** `ea4523d` (`master`, untouched)
**Balance target:** Crownstone Pass (official balance target; Crownstone Lake is compact turbo/duel test only)
**Methodology:** Reproducible, isolated Wesnoth 1.18.8 (`--nogui`) engine experiments run in disposable `TemporaryDirectory` profiles. Native combat forecasts (`wesnoth.simulate_combat`), exact synced strike logs (`wesnoth.sync.invoke_command("attack", ...)`), and real multi-turn `turn refresh` / `side turn end` lifecycles were recorded directly from the engine. Where Wesnoth's forecast excludes Lua combat hooks (such as Critical Strike rolls) or where multi-attacker focus fire is summarized, explicit deterministic arithmetic is separated from engine measurements. No multiplayer matches, win rates, or pick rates were invented.

**Role & format framing:** Supports are expected to be strong in 3v3 and usable in 2v2 (not necessarily 1v1). Carries should be strong late in 1v1; fighting two opponents should require a meaningful lead, and fighting three should stay hard.

---

## 0. Preserved Invariants (Engine-Verified on Baseline)

Both rules confirmed in `ea4523d` were verified in-engine on Turn 4 (Dusk, neutral ToD) before and across experiments:

| Invariant | Engine Fixture | Measured Result |
| --- | --- | --- |
| **Javelin Fan on all offensive hits** | Javelineer (`Javelin Quiver 4` + `Javelin Fan 4` + `Twinfang Blade` = `13x5`) attacking Vanguard with 2 Vanguard flanks, forced hits | `5` throws landed; `65` primary dmg, `65` left-flank dmg, `65` right-flank dmg (all 5 throws triggered Fan). |
| **Chain Arrow revisits at all ranks** | Archer (`8x3`, `Chain Arrow 2` and `Chain Arrow 5 / Tenfold Volley`) attacking Vanguard with 1 adjacent Vanguard, forced hits | R2: `24` direct + `12` revisit on primary + `12` on adjacent. R5: `24` direct + `60` revisit on primary + `60` on adjacent. |

---

## 1. Shop Control: Repeat Slow, Pin Cooldown, and Unchanged Daze

### Experimental Setup
Multi-turn engine runs across **Turns 2–6** on `Crownstone_Pass` (flat `Gg`, forced hits, 400 HP fixtures so units survive all 5 rounds). Side 1 initiates every turn; Side 2 (and Side 3 in 2v2) run real `turn refresh` and `side turn end` events.

- **Variant `slow_no_immune`:** Removes `cp_shop_slow_immune` from `lua/shop_control.lua` and `lua/shop_effects.lua` inside the disposable profile. Slow still clears naturally at the target's `side turn end`.
- **Variant `pin_user_cd`:** Removes target-side `cp_shop_pin_immune` and replaces it with a **user-side 1-turn cooldown**.
  - **Exact cooldown timing:** The cooldown starts **immediately when the user successfully applies Pin** in `control.finish` on the user's turn $T$ (`attacker.variables.cp_shop_pin_cooldown = T + 1`). It blocks that user from applying Pin on their next turn $T + 1$, and clears at `control.end_turn(attacker.side)` on turn $T + 1$, so the user can Pin again on turn $T + 2$.
- **Daze (`Breaker Blade`):** Left completely unchanged.

### 1A. Slow (`Frostbite Bow`): Baseline vs. No Target Immunity (1v1 Vanguard vs. Vanguard)

| Turn | Baseline: Forecast Slow / Active | Baseline: Move Cost / Retal / S2 Off | No-Immunity: Forecast Slow / Active | No-Immunity: Move Cost / Retal / S2 Off |
| --- | --- | --- | --- | --- |
| T2 | Yes / Slowed (`imm=0`) | `2` / `12` / `12` | Yes / Slowed | `2` / `12` / `12` |
| T3 | **No** / Clear (`imm=3`) | `1` / `24` / `24` | **Yes / Slowed** | `2` / `12` / `12` |
| T4 | Yes / Slowed (`imm=0`) | `2` / `12` / `12` | **Yes / Slowed** | `2` / `12` / `12` |
| T5 | **No** / Clear (`imm=5`) | `1` / `24` / `24` | **Yes / Slowed** | `2` / `12` / `12` |
| T6 | Yes / Slowed (`imm=0`) | `2` / `12` / `12` | **Yes / Slowed** | `2` / `12` / `12` |
| **5-Turn Total** | **3/5 turns slowed** | **84 retal / 84 S2 off** | **5/5 turns slowed** | **60 retal / 60 S2 off** |

**Engine observation:** Removing Slow target immunity raises 1v1 uptime from **60% (3/5)** to **100% (5/5)** consecutive turns whenever the attacker keeps landing initiating hits. Because Wesnoth Slow halves both movement and damage (including immediate retaliation on the turn it lands), sustained defender damage drops by **28.6%** (`84 -> 60` on both retaliation and offense) and flat movement cost stays doubled every turn unless cleansed or escaped.

### 1B. Pin (`Snare Staff`): Baseline Target Immunity vs. User-Side 1-Turn Cooldown

All targets are Riders (`8` max MP) so Pin (`moves = 1`) is unambiguous.

| Scenario (Turns 2–6) | Baseline (Target Immunity) | `pin_user_cd` (User 1-Turn CD) | Mechanical Difference |
| --- | --- | --- | --- |
| **1v1 Single Target** (S1 vs S2 every turn) | Pinned T2, T4, T6 (**3/5** turns) | Pinned T2, T4, T6 (**3/5** turns) | **Identical** in 1v1. |
| **Target Switching** (S1 hits A on T2/T4/T6, B on T3/T5) | A pinned T2/T4/T6, B pinned T3/T5 (**5/5** total Pins) | A pinned T2/T4/T6, B **not** pinned T3/T5 (**3/5** total Pins) | User CD prevents a single Snare Staff from pinning a different enemy every turn. |
| **2v2 Focus-Fire** (S1 pins T2/T4/T6; S3 attacks after S2 on T2/T4) | S3 **blocked** by `def_pin_imm=3,5`; target pinned T2, T4, T6 (**3/5** turns) | S3 **lands Pin** for T3, T5; target pinned T2, T3, T4, T5, T6 (**5/5** consecutive) | User CD enables coordinated 2v2/3v3 consecutive Pin chains (requires two Snare Staves = 112g and turn-order timing). |
| **Cleanse on T2** (`Frost Mend 4` cleanses T2 Pin; healer removed before T3) | T2 cleansed (`moves=8`, sets `def_pin_imm=3`); T3 blocked (`moves=8`); T4 pinned | T2 cleansed (`moves=8`, no target imm); S1 still on CD (`att_pin_cd=3`) so T3 blocked in 1v1; T4 pinned | Identical vs. 1 attacker; in 2v2/3v3 a second Snare Staff can immediately re-pin after cleanse. |

### 1C. Daze (`Breaker Blade`, Unchanged Baseline Reference)

In the same 5-turn 1v1 fixture (Vanguard + Breaker Blade vs. Vanguard):
- Side 2 had `attacks_left = 0` on **5/5 consecutive turns (T2–T6)** while taking `30` damage per turn, though Side 2 still dealt `21` retaliation damage on Side 1's turns (native retaliation is unaffected by Daze).

### Control Takeaways
- **Repeat Slow without immunity** is strong and readable, but in 1v1 it creates a permanent 50% damage + 50% speed lock against slower melee heroes who cannot disengage or cleanse; it most strongly benefits ranged kiters (`Archer`, `Javelineer`, `Frostcaller`) and rewards cleanse (`Frost Mend 4`, `Radiant Mend 4`).
- **Pin user-side 1-turn cooldown** is a clean structural trade: it preserves 1v1 parity (3/5 turns), tones down solo multi-target peeling (5/5 -> 3/5), and shifts consecutive Pin chains into a **2v2/3v3 team-coordination payoff** (two 56g items) rather than a hard immunity wall.

---

## 2. Ember Brand: Fire-Resisted Tick vs. Baseline

### Experimental Setup
- **Baseline:** `combat.burn_turn` applies raw `brand_damage` (`3` for 1t at R1; `3x2` at R2; `4x2` at R3; `5x2` at R4) ignoring fire resistance.
- **Variant `ember_brand_resisted`:** Applies `rounded(brand_damage * (100 - unit:resistance_against("fire", false)) / 100)`, matching live `Cinderfield` and `Fireburst` splash.
- **Note on defensive auras:** `resistance_against("fire", false)` evaluates defensive resistance, so permanent resistance (`Spellshield`, `Spellguard Shield`) and adjacent defensive auras (`Lightkeeper Beacon`, `General Formation`) reduce the tick. Note that `Spellguard Shield` grants `+14%` fire resistance in the live catalog (verified in-engine: `fire_res_def = 14`).

### 2A. Exact Engine Burn Tick Damage (Ranks 1–4 Across Fire Resistance Profiles)

| Target Profile | Engine Fire Res (Def / Att) | Baseline (R1 / R2 / R3 / R4 Total) | Fire-Resisted (R1 / R2 / R3 / R4 Total) | R4 Delta |
| --- | --- | --- | --- | --- |
| `Shieldbearer` (weak) | `-25% / -25%` | `3 / 6 / 8 / 10` (`5+5`) | **`4 / 8 / 10 / 12`** (`6+6`) | **`+2`** |
| `Frostcaller` (weak) | `-25% / -25%` | `3 / 6 / 8 / 10` (`5+5`) | **`4 / 8 / 10 / 12`** (`6+6`) | **`+2`** |
| `Archer` / `Javelineer` / `Lightkeeper` | `0% / 0%` | `3 / 6 / 8 / 10` (`5+5`) | `3 / 6 / 8 / 10` (`5+5`) | `0` |
| `Archer + Spellguard Shield` | `+14% / +14%` | `3 / 6 / 8 / 10` (`5+5`) | **`3 / 6 / 6 / 8`** (`4+4`) | **`-2`** |
| `Archer + Beacon 4` (adjacent Lightkeeper) | `+20% / 0%` | `3 / 6 / 8 / 10` (`5+5`) | **`2 / 4 / 6 / 8`** (`4+4`) | **`-2`** |
| `Pyromancer` (native) | `+25% / +25%` | `3 / 6 / 8 / 10` (`5+5`) | **`2 / 4 / 6 / 8`** (`4+4`) | **`-2`** |
| `Pyromancer + Spellshield 4` | `+45% / +45%` | `3 / 6 / 8 / 10` (`5+5`) | **`2 / 4 / 4 / 6`** (`3+3`) | **`-4`** |

### 2B. Damage Timing (Engine-Verified Across Turns 2–4)

| Application Path (Turn 2, Side 1) | Burn Set After Combat | Tick 1 Occurs | Tick 2 Occurs | Cleanse / Fountain Window Before Tick 1 |
| --- | --- | --- | --- | --- |
| **Pyromancer initiates** (S1 Pyro -> S2 Archer) | `2` turns | Start of **S2 Turn 2** (`-5 HP`, `1` left) | Start of **S2 Turn 3** (`-5 HP`, `0` left) | Only if S2 already starts Turn 2 adjacent to a cleanser (`Frost Mend 4` / `Radiant Mend 4` / `Mender's Staff`). |
| **Pyromancer retaliates** (S1 Archer -> S2 Pyro) | `2` turns | Start of **S1 Turn 3** (`-5 HP`, `1` left) | Start of **S1 Turn 4** (`-5 HP`, `0` left) | Full S1 Turn 2 remainder + S2 Turn 2 for an ally to move adjacent or for S1 to step into Fountain before S1 Turn 3. |

### 2C. Typical Ranged Retaliation Exchanges (Engine Exact Damage, Dusk Neutral ToD)

Attacker initiates against `Pyromancer` (`33 HP`, `Ember Brand 4` + `Backdraft 4`, `8x3` fire) on flat `Gg`:

| Attacker (HP, Fire Res) | Attacker Forecast | Pyro Retal Forecast + Backdraft | Baseline: 1-Hit Spike / Full Retal+Burn | Resisted: 1-Hit Spike / Full Retal+Burn |
| --- | --- | --- | --- | --- |
| `Archer` (`36 HP`, `0%`) | `8x3 @ 60%` | `8x3 @ 60%` + `8` | `26` / `42` | `26` / `42` (unchanged) |
| `Javelineer` (`39 HP`, `0%`) | `10x2 @ 60%` | `8x3 @ 60%` + `8` | `26` / `42` | `26` / `42` (unchanged) |
| `Javelineer Quiver 2` (`39 HP`, `0%`) | `11x3 @ 60%` | `8x3 @ 60%` + `8` | `26` / `42` | `26` / `42` (unchanged) |
| `Frostcaller` (`34 HP`, `-25%`) | `14x2 @ 60%` | `10x3 @ 60%` + `10` | `30` / `50` | **`32` / `52`** (`+2` burn) |
| `Lightkeeper` (`35 HP`, `0%`) | `7x3 @ 60%` | `8x3 @ 60%` + `8` | `26` / `42` | `26` / `42` (unchanged) |
| `Pyromancer` mirror (`33 HP`, `+25%`) | `6x3 @ 60%` | `6x3 @ 60%` + `6` | `22` / `34` | **`20` / `32`** (`-2` burn) |
| `Pyromancer + SS4` (`33 HP`, `+45%`) | `6x3 @ 60%` | `4x3 @ 60%` + `4` | `18` / `26` | **`14` / `22`** (`-4` burn) |

**Time-of-Day note (engine-verified):** `Frostcaller` (Chaotic) drops to `10x2` at Morning and spikes to `17x2` at First Watch against Pyromancer (`-25%` cold), while Pyromancer's neutral fire retaliation stays `10x3`. `Lightkeeper` (Lawful) swings from `9x3` at Morning to `5x3` at First Watch.

#### Separated Deterministic Arithmetic (Retaliation Expected Damage at 60% Flat Hit)
*Assumptions:* Pyromancer gets 3 retaliation strikes at 60% hit ($P(\ge 1\text{ hit}) = 1 - 0.4^3 = 0.936$); Backdraft + both Brand ticks trigger on the first hit; no cleanse before ticks.
- `Archer (36 HP, 0% fire)`: `31.2` EV (`87%` HP) in both baseline and resisted.
- `Frostcaller (34 HP, -25% fire)`: `36.7` EV (`108%` HP) baseline vs. **`38.6` EV (`114%` HP)** resisted.
- `Pyromancer (33 HP, +25% fire)`: `25.8` EV (`78%` HP) baseline vs. **`23.9` EV (`72%` HP)** resisted.
- `Pyromancer + Spellshield 4 (33 HP, +45% fire)`: `20.3` EV (`62%` HP) baseline vs. **`16.6` EV (`50%` HP)** resisted.

### Ember Brand Takeaways
- Making Ember Brand fire-resisted **improves rule consistency** (matches Cinderfield and Fireburst) and **creates real item/support counterplay** (`Spellguard Shield` `-2`, `Beacon 4` `-2`, `Spellshield 4` `-4` over 2 turns).
- However, it is **not a nerf against fire-neutral ranged heroes** (`Archer`, `Javelineer`, `Lightkeeper` stay at `26` 1-hit spike / `31.2` EV), and it is a **slight buff (`+2` total) against fire-weak targets** (`Frostcaller`, `Shieldbearer`), where Frostcaller already faces a lethal retaliation spike (`32` on 1 hit + Backdraft + 2 ticks vs. `34` HP).

---

## 3. Heavy Footing: First-Hit Percentages vs. Flat `-1/-2/-3/-4` per Physical Strike (Min 1)

### Experimental Setup
- **Baseline:** `cp_heavy_footing_reduction` applies `multiply = (100 - 5 * rank) / 100.0` to the **first landed physical hit only** (`blade,pierce,impact`, `active_on = "offense"`).
- **Variant `heavy_footing_flat`:** Replaces that special with `add = -min(max(0, base_value - 1), rank)` on every physical strike (`blade,pierce,impact`, `active_on = "offense"`), keeping minimum 1 damage.

### Engine Strike-by-Strike Results Against Shieldbearer (Heavy Footing R0, R2, R4)

All attacks are forced hits on flat `Gg` (Dusk neutral ToD). Shieldbearer has native `+20%` blade/pierce, `0%` impact, `-25%` fire, `-10%` cold, `0%` arcane.

| Attacker (Weapon / Type) | HF0 (Base) | Baseline HF2 (`-10%` 1st) | Baseline HF4 (`-20%` 1st) | Flat HF2 (`-2`/hit) | Flat HF4 (`-4`/hit) | HF4 Total Delta (Flat vs. Base) |
| --- | --- | --- | --- | --- | --- | --- |
| **Single / Few Heavy Physical** | | | | | | |
| `Rider` base (`11x2` pierce) | `[9,9] = 18` | `[7,9] = 16` | `[6,9] = 15` | `[7,7] = 14` | `[6,6] = 12` | `-3` (`-20%`) |
| `Rider Lance Charge 4` (`22x2` pierce) | `[18,18] = 36` | `[15,18] = 33` | `[14,18] = 32` | `[14,14] = 28` | **`[11,11] = 22`** | **`-10` (`-31%`)**\* |
| `Shieldbearer` mirror (`10x2` impact) | `[10,10] = 20` | `[9,10] = 19` | `[8,10] = 18` | `[8,8] = 16` | `[6,6] = 12` | `-6` (`-33%`) |
| **Medium Physical** | | | | | | |
| `Vanguard` (`8x3` pierce) | `[6,6,6] = 18` | `[6,6,6] = 18` | `[5,6,6] = 17` | `[5,5,5] = 15` | `[3,3,3] = 9` | `-8` (`-47%`) |
| `Archer` (`8x3` pierce) | `[6,6,6] = 18` | `[6,6,6] = 18` | `[5,6,6] = 17` | `[5,5,5] = 15` | `[3,3,3] = 9` | `-8` (`-47%`) |
| **Many Light Physical** | | | | | | |
| `Duelist` base (`6x4` blade) | `[5,5,5,5] = 20` | `[4,5,5,5] = 19` | `[3,5,5,5] = 18` | `[3,3,3,3] = 12` | **`[2,2,2,2] = 8`** | **`-10` (`-56%`)** |
| `Duelist Flurry 4` (`8x6` blade) | `[6,6,6,6,6,6] = 36` | `[6,6,6,6,6,6] = 36` | `[5,6,6,6,6,6] = 35` | `[5,5,5,5,5,5] = 30` | **`[3,3,3,3,3,3] = 18`** | **`-17` (`-49%`)** |
| `Duelist Late` (`13x7` blade) | `[11 x 7] = 77` | `[10,11 x 6] = 76` | `[9,11 x 6] = 75` | `[10 x 7] = 70` | **`[8 x 7] = 56`** | **`-19` (`-25%`)** |
| **Minimum-1 Floor Check** | | | | | | |
| `CP_NE_Creep_0` (`2x2` impact vs hero) | `[2,2] = 4` | `[1,2] = 3` | `[1,2] = 3` | `[1,1] = 2` | **`[1,1] = 2`** | Min 1 preserved |
| **Magic Controls (Must Be Untouched)** | | | | | | |
| `Pyromancer` (`8x3` fire) | `[10,10,10] = 30` | `30` | `30` | `30` | **`30`** | `0` (untouched) |
| `Frostcaller` (`11x2` cold) | `[12,12] = 24` | `24` | `24` | `24` | **`24`** | `0` (untouched) |
| `Lightkeeper` (`7x3` arcane) | `[7,7,7] = 21` | `21` | `21` | `21` | **`21`** | `0` (untouched) |
| **Shieldbearer Offense Control** | | | | | | |
| `Shieldbearer HF4` attacking `Vanguard` | — | — | `[11,11] = 22` | — | **`[11,11] = 22`** | `0` (untouched) |

*\*Engine pipeline finding:* In Wesnoth 1.18, `[damage]` specials apply `add` **before** `multiply`. Against `Rider Lance Charge 4` (`multiply = 2.0`), `add = -4` computes `(11 - 4) * 2.0 * 0.80 = 11.2 -> 11` per strike (`-7` per strike after resistance, `-14` total vs. HF0), rather than `(11 * 2.0 - 4) * 0.80 = 14.4 -> 14`. Conversely, against `Duelist` (`6x4`, no multiplier), `(6 - 4) * 0.80 = 1.6 -> 2` per strike (`-3` per strike after resistance).

### Heavy Footing Takeaways
- Baseline Heavy Footing is nearly invisible: at R4 it saves only **1–2 damage** against `Vanguard`, `Archer`, and `Duelist Flurry 4` (where rounding even makes HF2 save **0 damage** on `8x3` and `8x6`!).
- Flat `-1/-2/-3/-4` per physical strike transforms Heavy Footing into a genuine anti-multi-strike tank skill (cutting `Duelist Flurry 4` by **49%** and `Duelist Late` by **25%** while leaving magic completely untouched and preserving the min-1 floor against creeps).
- **Tuning caution:** `-4` per strike at R4 is very strong against `8x3` physical attackers (`Vanguard`/`Archer` drop from `18 -> 9`, `-50%`) and doubles up against `Lance Charge` via Wesnoth's pre-multiplier `add` ordering. If flat reduction moves forward, consider testing `-1/-1/-2/-3` or `-1/-2/-2/-3` (or documenting the Lance Charge interaction explicitly) so physical frontline trades do not stall out completely.

---

## 4. Duelist: Evasion (70% vs. 80%) and Base Saber Strikes (4 vs. 3 vs. 2), Isolated

### Experimental Setup
Each lever was tested **in isolation** on `Crownstone_Pass` (flat `Gg`, Dusk neutral ToD, units healed to `max_hitpoints` after upgrades/items):
- **`baseline`:** `6x4` base saber; Evasion `50/60/70/80%` min defense (`50/40/30/20%` enemy hit).
- **`duelist_evasion_70`:** `6x4` base saber; Evasion `50/55/60/70%` min defense (`50/45/40/30%` enemy hit).
- **`duelist_strikes_3`:** `6x3` base saber; baseline Evasion (`80%` top).
- **`duelist_strikes_2`:** `6x2` base saber; baseline Evasion (`80%` top).

### 4A. Evasion Rank Curve (Engine Forecast Hit Chance on Flat `Gg` / Forest `Gg^Fet`)

| Evasion Rank | Baseline: Enemy Hit (`Vanguard` / `Archer Aim 4`) | `duelist_evasion_70`: Enemy Hit (`Vanguard` / `Archer Aim 4`) |
| --- | --- | --- |
| R0 | `60%` flat / `50%` forest (`90%` Aim 4) | `60%` flat / `50%` forest (`90%` Aim 4) |
| R1 | `50%` / `90%` Aim 4 | `50%` / `90%` Aim 4 |
| R2 | `40%` / `80%` Aim 4 | `45%` / `85%` Aim 4 |
| R3 | `30%` / `70%` Aim 4 | `40%` / `80%` Aim 4 |
| **R4** | **`20%` / `60%` Aim 4** | **`30%` / `70%` Aim 4** |

### 4B. Early Effect (Rank 0, Turn 1–2): Base Strikes `4` vs. `3` vs. `2` (Engine `simulate_combat`)

Evasion is R0 here, so `duelist_evasion_70` equals `baseline`.

| Early Matchup (Flat `Gg`, `60%` hit) | `4` Strikes (Base) | `3` Strikes (`-25%`) | `2` Strikes (`-50%`) |
| --- | --- | --- | --- |
| Duelist (`6xN`) -> `Vanguard` (`42 HP`) | `5x4` vs `10x3` · HP `16.0 / 30.0` | `5x3` vs `10x3` · HP `16.0 / 33.0` | `5x2` vs `10x3` · HP `16.0 / 36.0` |
| Duelist (`6xN`) -> `Archer` (`36 HP`, no retal) | `7x4` · Archer HP `19.2` | `7x3` · Archer HP `23.4` | `7x2` · Archer HP `27.6` |
| Duelist + **Blade** (`8xN`) -> `Vanguard` (`42 HP`) | `7x4` vs `10x3` · HP `16.0 / 25.2` | `7x3` vs `10x3` · HP `16.0 / 29.4` | `7x2` vs `10x3` · HP `16.0 / 33.6` |
| Duelist + **Blade** (`8xN`) -> `Archer` (`36 HP`) | `9x4` · Archer HP `14.4` (`13.0%` kill) | `9x3` · Archer HP `19.8` (`0%` kill) | `9x2` · Archer HP `25.2` (`0%` kill) |
| Duelist + **Blade** (`8xN`) -> `Pyromancer` (`33 HP`) | `8x4` · Pyro HP `13.8` | `8x3` · Pyro HP `18.6` | `8x2` · Pyro HP `23.4` |

**Early observation:** At Rank 0, `2` strikes drops Duelist's naked `6x2` (`7.2` EV) far below every other hero in the roster (`12.0–14.4` EV), leaving Duelist unable to threaten even melee-unarmed ranged heroes (`Archer` takes only `8.4` EV). `3` strikes (`6x3`, `10.8` EV naked; `8x3`, `14.4` EV with Turn-1 Blade) removes the Turn-1 Blade `13.0%` one-round kill on Archer while keeping Duelist viable in early lane trades.

### 4C. Late Effect (Rank 11+: `Flurry 4 + Evasion 4 + Killing Frenzy + Twinfang + Crownbreaker`, `37 HP`)

Native engine `simulate_combat` results (excludes Lua Critical Strike rolls, which are computed separately below):

| Late Matchup (Attacker -> Defender) | `baseline` (`7s`, `80%` Ev) | `duelist_evasion_70` (`7s`, `70%` Ev) | `duelist_strikes_3` (`6s`, `80%` Ev) | `duelist_strikes_2` (`5s`, `80%` Ev) |
| --- | --- | --- | --- | --- |
| **Duelist -> Vanguard Tank** (`63 HP`, Anchor 4, Bastion) | `7x7@60` vs `10x3@20` · HP `31.0 / 33.6` | `10x3@30` · Duelist HP **`28.0`** | `7x6@60` · Van HP **`37.8`** | `7x5@60` · Van HP **`42.0`** |
| **Vanguard Tank -> Duelist** | `10x3@20` vs `9x7@60` · HP `25.2 / 31.0` (`2.8%` Van die) | Duelist HP **`28.0`** | Van HP **`30.6`** (`0%` die) | Van HP **`36.0`** (`0%` die) |
| **Duelist -> Shieldbearer Tank** (`51 HP`, HF4, Bastion) | `7x7@60` vs `10x2@20` · HP `33.0 / 21.6` | Duelist HP **`31.0`** | SB HP **`25.8`** | SB HP **`30.0`** |
| **Duelist -> Archer Aim 4** (`36 HP`, Steady 4, Crown) | `16x7@60` · Arc HP `0.7` (**`90.4%`** kill) | Same (`90.4%` kill) | Arc HP `1.4` (**`82.1%`** kill) | Arc HP `2.8` (**`68.3%`** kill) |
| **Archer Aim 4 -> Duelist** (no melee retal) | `16x3@60` · Duelist HP `10.6` (**`21.6%`** kill) | `16x3@70` · Duelist HP **`7.2`** (**`34.3%`** kill) | Same (`21.6%` kill) | Same (`21.6%` kill) |
| **Duelist -> Rider Lance 4** (`42 HP`, Twinfang, Crown) | `11x7@60` vs `19x3@20` · HP `25.9 / 6.1` (`10.4% / 63.6%` die) | `19x3@30` · HP **`20.6 / 8.4`** (**`21.6% / 55.7%`** die) | `11x6@60` · Rider HP `8.5` (**`48.8%`** die) | `11x5@60` · Rider HP `12.0` (**`30.2%`** die) |
| **Rider Lance 4 -> Duelist** | `41x3@20` vs `21x7@60` · HP `15.5 / 20.7` (`54.8% / 44.2%` die) | `41x3@30` · HP **`21.4 / 14.7`** (**`39.0% / 60.4%`** die) | Rider die `53.7%` | Rider die `51.4%` |

*(Mid-game Rank 6 `mid_ev4_fl2` and `mid_fl4_ev2` showed the exact same directional pattern: `duelist_evasion_70` raises Archer Aim 4 kill chance on `mid_ev4_fl2` Duelist from `21.6% -> 34.3%` and Rider Lance 4 kill chance from `48.8% -> 65.7%`, while `duelist_strikes_3` trims `mid_fl4_ev2` kill chance on Archer from `54.4% -> 33.7%`.)*

### 4D. Separated Deterministic Arithmetic (Lua Critical Strike & 1v2 / 1v3 Focus Fire)

*Assumptions:* Late Duelist has `Killing Frenzy` (`50%`) + `Crownbreaker` (`30%`) = **`80%` critical chance** on both offense and retaliation (`combat.critical_chance` verified `80` in-engine), so each landed strike deals $1.80\times$ native damage on average. Ignore overkill truncation for raw EV comparison.

1. **Late Duelist Expected Damage with 80% Crit (`7` vs. `6` vs. `5` strikes):**
   - vs. `Vanguard Tank (63 HP)`: `7s` = `52.9` off / `68.0` retal · `6s` = `45.4` off / `58.3` retal · `5s` = `37.8` off / `48.6` retal.
   - vs. `Shieldbearer Tank (51 HP)`: `7s` = `52.9` off / `60.5` retal · `6s` = `45.4` off / `51.8` retal · `5s` = `37.8` off / `43.2` retal.
   - vs. `Archer Aim 4 (36 HP)`: `7s` = `121.0` off · `6s` = `103.7` off · `5s` = `86.4` off (all three still delete an exposed ranged carry in 1v1).
   - vs. `Rider Lance 4 (42 HP)`: `7s` = `83.2` off / `158.8` retal · `6s` = `71.3` off / `136.1` retal · `5s` = `59.4` off / `113.4` retal.
2. **Evasion 80% vs. 70% Under 1v2 and 1v3 Focus Fire (`37 HP` Late Duelist, No Aimed Shot):**
   - Dropping Evasion R4 from `80%` (`20%` hit) to `70%` (`30%` hit) increases expected incoming damage from every non-Aimed-Shot attacker by exactly **`+50%`** (`1.50x`).
   - **1v2** (`Vanguard 10x3` + `Pyromancer 8x3`): `10.8` EV/turn (`3.43` turns to kill) at 80% vs. **`16.2` EV/turn (`2.28` turns)** at 70%.
   - **1v3** (`Vanguard` + `Pyromancer` + `Shieldbearer 10x2`): `14.8` EV/turn (`2.50` turns) at 80% vs. **`22.2` EV/turn (`1.67` turns)** at 70%.

### Duelist Takeaways
- **Evasion 70% (isolated)** directly aligns with the 1v1/1v2/1v3 goal: Duelist remains a lethal late 1v1 carry, while non-Aimed-Shot 2v1 and 3v1 focus fire gains `+50%` reliability and `Rider` / `Archer Aim 4` become credible counters (`Rider` initiation kill chance jumps `44.2% -> 60.4%`, `Archer` `21.6% -> 34.3%`).
- **Base Saber 3 strikes (isolated)** trims late-game burst by `14.3%` (`7 -> 6` strikes) and early-game burst by `25%` (`4 -> 3`), curbing tank one-round retaliation kills (`68.0 -> 58.3` EV vs. Vanguard) without breaking early laning.
- **Base Saber 2 strikes (isolated)** is too harsh early (`6x2 = 7.2` EV naked) and leaves Duelist overly reliant on Flurry + Twinfang just to reach normal strike counts.
- **Recommendation:** Test **Evasion 70% first** as the primary lever; if late Duelist still one-rounds tanks on retaliation, test **3 base strikes** (or offense-only Flurry) next, rather than jumping to 2 base strikes.

---

## 5. Recommended Next Experimental Directions (Design Only — Not Coded)

### Cinderfield (Pyromancer)
- **Current gap:** Leaves a single-hex `2/4/6/8` fire trap on the target hex, once per turn, consumed by the first enemy to enter. On open Crownstone Pass lanes, enemies can step around a single marked hex or clear it cheaply with a lane creep.
- **Next experiments to run:**
  1. **Hero-only trigger or non-consumed duration:** Compare live "consumed by first mobile unit (including creeps)" against "persists until Pyromancer's next turn, damaging each enemy that enters once" or "triggered by heroes only (creeps ignore it)" so a creep wave does not trivially defuse it.
  2. **2-hex / target-plus-adjacent hazard or immediate tick on stay:** Test whether dealing Cinderfield damage when an enemy *ends or starts* its turn on the hex (instead of only on entry) creates real zone-denial against stationary ranged/frontline heroes on Pass.

### Shock (Shieldbearer)
- **Current gap:** Requires consecutive direct mace hits (`10x2` base weapon) to trigger `+2/+3/+4/+5` direct and `+1/+1/+2/+2` wave bonus on the second hit. At `60%` flat hit without `Twinfang Blade`, the probability of landing 2/2 is only `0.36`, making Shock feel dependent on Twinfang.
- **Next experiments to run:**
  1. **First-hit proc with streak scaling, or cross-turn/combat-persistent charge:** Test granting a small base bonus on the *first* hit (or letting the second hit trigger even if hit 1 missed, e.g., "+X on your last strike" or "every hit after a miss doesn't reset" vs. "+2/+3/+4/+5 on the first hit when initiating, +wave bonus on every hit").
  2. **Compare with and without `Twinfang Blade`:** Measure 2-strike (`10x2`) vs. 3-strike (`11x3`) EV and Aftershock wave output at `50%/60%/70%` hit so Shock is viable on a tank-item build (`Bastion Shield` / `Marching Boots`) rather than requiring a carry item.

### Lightkeeper (`Guiding Light`, `Rescue Beacon`, `Beacon`, `Daybreak`)
- **Current gap:** `Radiant Mend 4` and `Blinding Light / Daybreak` are strong 3v3 anchors, but `Guiding Light` (`+5/10/15/20%` on *one single* allied hero strike, consumed hit or miss) is weak per skill point compared to General's persistent `Good Fortune`, and `Rescue Beacon` (`+1..4` MP when healing an ally below 50% HP) is situational in 2v2 and inactive in 1v1.
- **Next experiments to run:**
  1. **`Guiding Light` for full next allied combat (not 1 strike):** Test marking the target so the *entire next combat* initiated by an allied hero gains `+5/10/15/20%` hit chance (capped at 90%), then compare its expected damage swing in 2v2/3v3 against `Beacon` and `Good Fortune` (and against Duelist Evasion 70% / 80%).
  2. **`Rescue Beacon` threshold & timing:** Test raising the trigger threshold from `<50%` HP to `<=60%` or `<=70%` HP (or triggering on any ally healed by Radiant Mend/items) in 2v2 retreat/re-engage fixtures on Pass.
  3. **3v3 aura ceiling check:** Measure combined `Daybreak (-30% hit, 3 hexes)` + `Beacon (+20% magic res)` + `Radiant Mend 4` in a 3v3 cluster against `Pyromancer` (`Inferno`) and `Archer` (`Aimed Shot 4`) to ensure Lightkeeper stays strong in 3v3 without making backlines untouchable.

---

## 6. Evidence Gaps & Engine Limitations

- **No human or multi-turn tactical AI playtests:** These fixtures isolate combat math, strike logs, and multi-turn debuff lifecycles. They do not measure macro map positioning, fog ambushes, shop trip timing on Pass, or human target selection in 2v2/3v3.
- **Native forecast excludes Lua post-hit hooks:** `wesnoth.simulate_combat` does not include Lua `Critical Strike`, `Backdraft`, `Ember Brand` ticks, `Hold Ground` / `Shield Lock` temp HP, `Chain Arrow`, or `Javelin Fan`. Forced-hit synced attacks and separated deterministic arithmetic were used to cover those hooks.
- **Wesnoth `[damage]` ordering:** As observed in Experiment 3, native `[damage] add` runs before `multiply` (`Lance Charge`). If post-multiplier flat reduction is desired, it cannot be expressed with a simple `add` special without accounting for active multipliers.

---

## 7. How to Rerun & Main Worktree Integrity

### New Test-Only Files Added
- [`tests/combat_balance_experiments.lua`](../tests/combat_balance_experiments.lua) — isolated engine fixture (not loaded by any public scenario or `smoke_test.py`).
- [`scripts/run_combat_balance_experiments.py`](../scripts/run_combat_balance_experiments.py) — stages each variant in a disposable `TemporaryDirectory` profile and runs headless Wesnoth 1.18.
- [`clanker/combat-balance-playtest.md`](combat-balance-playtest.md) — this results note.

### Rerun Commands
```bash
# Run all 12 baseline + isolated variant engine experiments (~9s with 6 workers):
python3 scripts/run_combat_balance_experiments.py --workers 6

# Optionally save raw JSON measurements:
python3 scripts/run_combat_balance_experiments.py --workers 6 --json-out /tmp/combat_balance_results.json

# Run a single experiment group (invariants, control, ember, heavy_footing, duelist):
python3 scripts/run_combat_balance_experiments.py --only control
```

### Main Worktree Integrity
All existing gameplay, unit, scenario, era, data, and test files in `master` (`ea4523d`) remained **completely untouched**, including:
- `lua/shop_control.lua`, `lua/shop_effects.lua`, `lua/hero_combat.lua`, `lua/combat_auras.lua`, `lua/hero_traits.lua`, `lua/hero_progression.lua`, `lua/hero_rework.cfg`
- `units/heroes.cfg`
- `scenarios/Crownstone_Pass.cfg`, `scenarios/Crownstone_Lake.cfg`
- `data/hero-rework.json`
- `tests/combat_forecast.lua`, `tests/shop_regression.lua`, `scripts/smoke_test.py`
