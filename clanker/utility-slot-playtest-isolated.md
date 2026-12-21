# Isolated Crownstone Pass Utility Slot Playtest (Todo #449)

> The live game now pays each player 1 gold per turn from turn 2. This document was written when passive income was 0.

This setup provides a reproducible, isolated local playtest for **3 general inventory slots + 1 clearly labeled Utility slot** on baseline Crownstone Pass economy (`0g/turn` passive income, `4` creep kill XP, `100/0` hero bounty, `30g` starting gold), without modifying any public scenario, era, unit, catalog price, or gameplay file.

- **Base revision:** `d8c4aca`
- **Launcher:** [`scripts/dev_economy_playtest.py`](../scripts/dev_economy_playtest.py) (`--variant utility`)
- **Isolated scenario:** [`dev/scenarios/Crownstone_Pass_Utility_Slot.cfg`](../dev/scenarios/Crownstone_Pass_Utility_Slot.cfg) (`Crownstone_Pass_Utility_Slot`)
- **Isolated logic & dialog:**
  - [`dev/lua/utility_slot_playtest.lua`](../dev/lua/utility_slot_playtest.lua)
  - [`dev/gui/fountain_shop_utility.cfg`](../dev/gui/fountain_shop_utility.cfg)
- **Verification suite:** [`scripts/test_utility_slot_playtest.py`](../scripts/test_utility_slot_playtest.py) and [`tests/utility_slot_playtest.lua`](../tests/utility_slot_playtest.lua)

All hooks are gated on `cp_utility_slot_playtest == true` inside the disposable temporary profile. Public `Crownstone_Pass`, old saves, existing economy playtest variants (`baseline`, `main`, `income1`), and all 28 catalog prices stay unchanged.

---

## Slot & Eligibility Rules

- **Slots 1–3 (`General 1`–`General 3`):** General inventory; accept any catalog item, including Utility-eligible items.
- **Slot 4 (`Utility Slot`):** Restricted to explicitly tagged Utility-eligible items (`item.utility_slot = true`, 9 items total):
  - `Marching Boots`, `Wayfinder Boots`, `Ironclad Greaves`
  - `Field Dressing`, `Oak Staff`, `Siphon Vial`
  - `Banner Buckler`, `Mender's Staff` (existing Burn cleanse unchanged), `Hunter's Bow`
- **Explicit exclusions:** `Bastion Shield` and every item with direct hero weapon damage, extra strikes, critical hit chance, offensive accuracy, or offensive hit control cannot enter slot 4.
- **Destination & crafting:**
  - Utility-eligible items prefer slot 4 when free (including when crafting frees slot 4); otherwise they fall back to a freed or empty general slot (`1..3`).
  - General-only items can only land in general slots (`1..3`), replacing valid consumed general components even when full; crafts that free only slot 4 are rejected (`General slots full (Utility slot only)`).
  - Duplicate copies of non-stacking items are rejected (`Already owned (does not stack)`). Stacking items (`Field Dressing`, `Iron Rivet`, `Padded Vest`, `Ward Bead`, `Keen Fang`) remain stackable.
  - All 4 slots apply effects, map/sidebar badges, resale (`full_price // 2`) with stale-ID guards, Inspect Unit labels, save/reload, respawn, and replay.

---

## Local Playtest Commands

Run inside `nix develop` (or with Wesnoth 1.18 on `PATH`):

```bash
# 1v1 hotseat
python3 scripts/dev_economy_playtest.py --variant utility

# 3v3 vs. AI
python3 scripts/dev_economy_playtest.py --variant utility --format 3v3 --ai-sides 2,4,6

# Interactive local lobby (shows all isolated playtest variants)
python3 scripts/dev_economy_playtest.py --lobby

# Dry-run command inspection
python3 scripts/dev_economy_playtest.py --variant utility --print-command
```

---

## Verification

Run the automated checks:

```bash
# Isolated Utility slot suite: CLI, public exclusion, headless engine, --unit replay, 800x600 GUI
python3 scripts/test_utility_slot_playtest.py

# Existing isolated economy playtest suite (proves baseline/main/income1/public unchanged)
python3 scripts/test_economy_playtest.py

# Live smoke & replay suites
python3 scripts/smoke_test.py
python3 scripts/smoke_test.py --hero-rework
python3 scripts/smoke_test.py --compact-rework
python3 scripts/test_scoreboard.py
```

### Limits / Untested Areas
- **Local disposable profile only:** Replays and saves in the temporary profile are removed when Wesnoth exits unless copied out.
- **Networked multiplayer:** Not verified for this isolated temporary-profile launcher; local hotseat, local AI, headless engine, `--unit` replay, and 800x600 Xvfb GUI were verified.
