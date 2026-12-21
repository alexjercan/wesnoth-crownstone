# Cinderfield Delayed Eruption Prototype (Todo #447)

> Historical record. The hero and item rework (see [hero-item-rework-spec.md](hero-item-rework-spec.md)) replaced the rules tested here and removed the experiment script. Get it from the evaluated revision with Git.

**Base revision:** `c958010` (`master`, untouched; includes live Duelist adjustment)

**Scope:** Isolated Crownstone Pass engine prototype and test suite only. No production Lua, units, scenarios, or control variants were modified in `main`.

## Staged Mechanic

Patched only inside disposable `TemporaryDirectory` Wesnoth 1.18.8 profiles (`lua/hero_combat.lua`):

- **Arming:** On a landed initiating hit, once per Pyromancer turn, marks the struck hex (`cp_cinderfield_marker`, `scenery/fire4.png`, `visible_in_fog = false`, no halo). Preserves `2 / 4 / 6 / 8` raw fire damage across ranks 1–4 and defensive fire resistance (`resistance_against("fire", false)`).
- **Entry trigger removed:** `cp_consume_cinderfield` (`enter hex`) is a no-op with `allow_undo`; units may walk onto or vacate the hex without triggering damage.
- **Timing:** Stores `erupt_side = victim.side` and `erupt_turn = (victim.side > current_side) and current_turn or (current_turn + 1)`. Erupts at `side turn end` (`end_rework_control`) of the originally struck side's next actionable turn, handling opponents acting after Pyromancer in the same round as well as opponents acting before Pyromancer across round wrap.
- **Resolution & cleanup:** Removes due fields and markers before calling `harm(...)` so no double hit can occur. If an enemy mobile unit (not invulnerable) occupies the hex at eruption, applies one fire-resisted tick through live `harm(...)` (preserving fog-safe animations, `cp_took_damage`, scoreboard attribution, XP/gold, and respawn statues). Allies, structures, and empty hexes take no damage; the marker is removed in all cases.

## Reproducible Engine Results

All 69 assertions across 5 isolated Wesnoth runs passed (`0` errors).

### 1. Damage Ranks & Fire Resistance (`core`, identical to baseline math)

| Target Profile | Fire Res | Rank 1 (`2`) | Rank 2 (`4`) | Rank 3 (`6`) | Rank 4 (`8`) | Fog-Safe Marker |
| --- | --- | --- | --- | --- | --- | --- |
| `Frostcaller` | `-25%` | `3` | `5` | `8` | `10` | `visible_in_fog=false`, no halo |
| `Archer` | `0%` | `2` | `4` | `6` | `8` | `visible_in_fog=false`, no halo |
| `Pyromancer` | `+25%` | `2` | `3` | `5` | `6` | `visible_in_fog=false`, no halo |
| `Pyromancer + Spellshield 4` | `+45%` | `1` | `2` | `3` | `4` | `visible_in_fog=false`, no halo |

### 2. Arming, Entry Trigger, Lifecycle & Turn Order (`core` & `lifecycle`, Rank 4)

| Case | Baseline (Live Entry Trap) | `cinderfield_delayed` | Result |
| --- | --- | --- | --- |
| **No landed hit (all-miss)** | `0` fields, `0` markers | `0` fields, `0` markers | Does not arm |
| **Pyromancer retaliation hit** | `0` fields, `0` markers | `0` fields, `0` markers | Does not arm |
| **Once-per-caster-turn cap** | `1` field on first hex only | `1` field on first hex only; re-arms on T3 | Cap + next-turn re-arm verified |
| **Enemy `enter hex` on marked tile** | `8` dmg, consumed immediately | `0` dmg, `1` field / `1` marker remain | Entry trigger removed |
| **Stay (`S1 -> S2`, T2 S2 end)** | `0` dmg, marker still present | **`8` dmg**, `cp_took_damage=1`, marker cleared | Single tick at S2 turn end |
| **No double hit (T3 S2 & T4 S1)** | `0` extra dmg | `0` extra dmg | No repeat tick |
| **Vacate via synced move (`S1 -> S2`)** | `0` dmg, marker still present | **`0` dmg**, marker cleared | Occupant escapes cleanly |
| **Enemy replacement (A leaves, B `Frostcaller` enters)** | B takes `10` on entry, `0` at end | B takes `0` on entry, **`10` at T2 S2 end**; A `0`; marker cleared | Replacement unit hit on eruption |
| **Friendly occupant (`S1` ally on hex)** | `0` dmg | `0` dmg to ally and vacated enemy, marker cleared | No friendly fire |
| **Structure occupant (`S1 -> S8` Outer Tower)** | `0` dmg | `0` dmg at T2 S8 end, marker cleared | Structures unaffected |
| **Turn order: same round (`S2 Pyro -> S7` SW Creep)** | `0` dmg | Erupts **T2 S7 end** (`8` dmg), marker cleared | `erupt_side > caster_side` |
| **Turn order: round wrap (`S2 Pyro -> S1` Archer)** | `0` dmg | Survives T2; S1 gets T3 turn; erupts **T3 S1 end** (`8` dmg) | `erupt_side < caster_side` |
| **Turn order: 2v2 wrap (`S3 Pyro -> S2` Archer)** | `0` dmg | Survives T2 & T3 S1; S2 gets T3 turn; erupts **T3 S2 end** (`8` dmg) | Multi-side wrap verified |

### 3. Caster Death, Live Attribution & Respawn (`attribution`, Rank 4)

| Scenario | Engine Measurement |
| --- | --- |
| **Caster dies in arming combat (`S1` 1 HP Pyro vs `S2` Frostcaller)** | Pyro dies on retaliation; Cinderfield still arms (`erupt_side=2, erupt_turn=2`, fog-safe marker). |
| **Dead caster, non-lethal eruption (T2 S2 end)** | Frostcaller takes `10` fire dmg; `cp_took_damage=1`; Side 1 `hero_damage_dealt` `+10` via `absent_source_id`; marker cleared. |
| **Alive caster, lethal eruption (T3 S2 end, `S2` Archer at 5 HP)** | Archer dies; Side 1 gets `+8` kill XP, `+20` bounty gold, `+1` kill, `+5` hero damage; Side 2 gets `+1` death and `cp_respawn_2.turn = 4`; Archer respawns at full `36 HP` on T4 S2 refresh and statue clears. |
| **Dead caster, lethal eruption (T5 S2 end, `S3` Pyro dead, `S2` Frostcaller at 5 HP)** | Frostcaller dies; Side 3 gets `+5` hero damage, `+0` kill / `+0` bounty gold (live absent-caster rule); Side 2 gets `+1` death and `cp_respawn_2.turn = 6`; marker cleared. |

## Unclear Cases Reported (Not Expanded)

1. **Arming on structure hits:** Live `direct_rework_hit` arms Cinderfield when Pyromancer hits a tower or Crownstone (`side 7/8`). In this prototype the structure takes `0` eruption damage and the marker clears at army turn end; if the structure died on the hit and an enemy mobile unit later stands there at army turn end, it would take the tick. Decide before live rollout whether structure hits should arm Cinderfield at all.
2. **Cross-side enemy replacement:** Any enemy mobile unit standing on the hex at `erupt_side`'s turn end takes the tick, even if it belongs to a different enemy side (e.g., an enemy creep or allied enemy hero stepping onto a hex armed against Side 2).
3. **Duplicate-Pyromancer hex overlap:** One Pyromancer can only arm once per turn, so overlap on one hex only occurs if two allied players both draft Pyromancer and mark the same hex for the same `erupt_side`/`erupt_turn`. Currently each due field resolves independently; clarify if duplicate-caster overlap should instead resolve once (strongest).
4. **Dead-caster lethal attribution:** Follows live `harm()` / `scoreboard.death()` behavior (credits `hero_damage_dealt` and triggers victim respawn, without awarding kill credit, XP, or bounty gold to an off-map caster).

## Separate Human Control Checks Remaining

Existing isolated engine measurements for Slow and Pin live in [`scripts/run_combat_balance_experiments.py`](../scripts/run_combat_balance_experiments.py) and [`clanker/combat-balance-playtest.md`](combat-balance-playtest.md); **Daze (`Breaker Blade`) remains unchanged** and no control variants are implemented in public play. Separate human playtests on Crownstone Pass still need to evaluate:

- **Repeat Slow without target immunity (`Frostbite Bow`):** Engine fixtures showed 1v1 uptime rising from `3/5` to `5/5` consecutive turns (`-28.6%` sustained defender damage). Test in human 1v1 and 2v2/3v3 whether slower melee heroes without cleanse can disengage or if ranged kiters (`Archer`, `Javelineer`, `Frostcaller`) create an unbreakable lock.
- **Pin user-side 1-turn cooldown (`Snare Staff`):** Engine fixtures matched 1v1 (`3/5` turns), reduced solo target-switching (`5/5 -> 3/5`), and enabled two alternating allies (`112g` total) to chain Pin `5/5` consecutive turns. Test in human 2v2/3v3 whether coordinated double-Snare focus fire feels fair before replacing target immunity.
- **Playtest protocol:** Swap sides/players in matched Crownstone Pass games, change one rule at a time (keeping Daze untouched as control reference), and record consecutive turns under control, cleanse/disengage counterplay, and fight outcomes at equal rank vs. gold/rank lead.

## Limits & Reproduction

- **Limits:** Headless `--nogui` engine fixtures verify rules, timing, fog-safe item flags, and attribution, not human movement decisions, visual clarity of the marker under pressure, or multi-turn tactical tradeoffs (e.g., trading a hex vs. taking `2/4/6/8` fire damage, or Pin/Slow synergy with delayed Cinderfield).
- **Reproduce:**
  ```bash
  python3 scripts/run_cinderfield_delayed_experiment.py
  ```
- **Test-only files added:**
  - [`scripts/run_cinderfield_delayed_experiment.py`](../scripts/run_cinderfield_delayed_experiment.py)
  - [`tests/cinderfield_delayed_experiment.lua`](../tests/cinderfield_delayed_experiment.lua)
  - [`clanker/cinderfield-delayed-eruption.md`](cinderfield-delayed-eruption.md)
