# Isolated Crownstone Pass Economy Playtest (Todo #448)

This setup provides a reproducible, isolated local playtest of the proposed Crownstone Pass economy changes without modifying any public scenario, era, unit, or gameplay file.

- **Base revision:** `ebab9ed` (includes the approved live Duelist adjustment)
- **Launcher:** [`scripts/dev_economy_playtest.py`](../scripts/dev_economy_playtest.py)
- **Isolated engine hooks:** [`dev/lua/economy_playtest.lua`](../dev/lua/economy_playtest.lua)
- **Isolated scenarios:**
  - [`dev/scenarios/Crownstone_Pass_Economy_Baseline.cfg`](../dev/scenarios/Crownstone_Pass_Economy_Baseline.cfg)
  - [`dev/scenarios/Crownstone_Pass_Economy_Main.cfg`](../dev/scenarios/Crownstone_Pass_Economy_Main.cfg)
  - [`dev/scenarios/Crownstone_Pass_Economy_Income1.cfg`](../dev/scenarios/Crownstone_Pass_Economy_Income1.cfg)
- **Headless verification:** [`scripts/test_economy_playtest.py`](../scripts/test_economy_playtest.py) and [`tests/economy_playtest.lua`](../tests/economy_playtest.lua)

All variants preserve hero draft, 3-slot shop rules, 1v1–3v3 side support (sides 1–6 hero slots, sides 7–8 lane armies), and current race/rework rules. None of the playtest scenarios are loaded by public `_main.cfg`.

---

## Variants

**Status:** The live game now pays `+1g/turn` from Turn 2, so every variant pays it. `income1` now equals `baseline`. The `0g/turn` values below describe the original playtest.

| Variant | Scenario ID | Label in Wesnoth | Ruleset |
| --- | --- | --- | --- |
| `baseline` | `Crownstone_Pass_Economy_Baseline` | `Crownstone Pass (Economy Playtest: Baseline)` | Control matching live Crownstone Pass: `0g/turn` passive income (`income=-2`), live `4/8/16` creep kill XP, live `100/0` hero bounty. |
| `main` | `Crownstone_Pass_Economy_Main` | `Crownstone Pass (Economy Playtest: Main Trial)` | Flat `4` creep kill XP across Tiers 0/1/2 (combat XP, hero/structure kill XP, and `5/3/1g` creep gold unchanged) + `70/30` hero bounty split across killer and eligible assists (each assist gets `floor(floor(bounty * 30 / 100) / assistant_count)`, residue to killer; `0` assists pays `100%` to killer; no player killer pays `0`; `0g/turn` passive income). |
| `income1` | `Crownstone_Pass_Economy_Income1` | `Crownstone Pass (Economy Playtest: +1 Passive Income)` | Separate variant: `+1g/hero turn` starting Turn 2 (`income=-1`) against live baseline, with **no** creep XP or hero bounty changes. (`+2g/turn` is intentionally not included.) |

---

## Local Playtest Commands

Run inside `nix develop` (or with Wesnoth 1.18 on `PATH`):

### Pass Baseline (Control)
```bash
python3 scripts/dev_economy_playtest.py --variant baseline
```

### Main Trial (Flat-4 Creep Kill XP + 70/30 Hero Bounty Split)
```bash
python3 scripts/dev_economy_playtest.py --variant main
```

### Separate +1 Passive Income Variant (vs. Baseline)
```bash
python3 scripts/dev_economy_playtest.py --variant income1
```

### Format, AI Sides, and Lobby Options
- **2v2 or 3v3 local hotseat:** add `--format 2v2` or `--format 3v3` (default is `1v1`, which sets unused hero slots 3–6 to `null`).
- **Solo playtest vs. AI:** add `--ai-sides` for active hero slots, e.g.:
  ```bash
  python3 scripts/dev_economy_playtest.py --variant main --format 3v3 --ai-sides 2,4,6
  ```
- **Interactive local lobby:** add `--lobby` to open Wesnoth's main menu in the isolated profile so you can pick any of the three clearly labeled playtest scenarios and configure slots/controllers in the UI:
  ```bash
  python3 scripts/dev_economy_playtest.py --lobby
  ```
- **Dry-run command inspection:** add `--print-command` to print the Wesnoth invocation without opening a window.

---

## Local / GUI Limits

- **Disposable local profile only:** Each launch creates a fresh `TemporaryDirectory` profile (`--nocache`, `--userdata-dir`, `--userconfig-dir`, `--usercache-dir`) that is removed when Wesnoth exits. Replays or saves created inside the temporary profile are not persisted unless copied out before closing Wesnoth.
- **No networked multiplayer promised:** This launcher is for local hotseat and local-AI playtesting. Networked multiplayer has **not** been independently verified for this isolated profile setup.
- **GUI session required for interactive play:** Launching without `--print-command` requires a local display server for Wesnoth's GUI; headless environments can run the automated verification suites below.

---

## Headless Verification Report

All checks were run against Wesnoth 1.18.8 with zero modifications to public add-on files:

1. **Isolated economy playtest suite (`python3 scripts/test_economy_playtest.py`):**
   - **Public-match exclusion:** Normal Wesnoth profile pointing directly at the repository cannot find `Crownstone_Pass_Economy_Baseline`, `Crownstone_Pass_Economy_Main`, or `Crownstone_Pass_Economy_Income1`.
   - **Launcher CLI:** Verified `1v1`/`2v2`/`3v3` controller flags, `--ai-sides`, `--lobby`, and absence of any `+2` variant.
   - **Main trial (`Crownstone_Pass_Economy_Main`, 3v3 all 6 slots drafted):**
     - Preserves 3-slot shop (`inventory_full` on 4th item), `cp_hero_rework`, and live Duelist adjustment (base saber strikes = `3`).
     - **Creep kill XP (native combat & delayed Burn/`harm()`):** Tier 0, Tier 1, and Tier 2 creeps each grant exactly `+4 XP` (including starting from `0 XP` on Tier 2 without spurious rank-up), while creep gold (`5/3/1g`) and `last_hits` stay unchanged.
     - **Non-lethal combat XP:** Unchanged (`+1 XP` vs. Tier 1 creep, `+2 XP` vs. Tier 2 creep).
     - **Hero & structure kill XP/gold:** Lv1 hero kill (`+8 XP`), Lv2 hero kill (`+16 XP`), and outer tower (`+25g`, native XP, no `last_hits` increment) unchanged.
     - **Hero bounty 70/30 split & integer remainders:** Verified `0` assists (`30g` -> `30`), `1` assist (`30g` -> `21 + [9]`), and `2` assists with odd remainders at Rank 2 (`24g` -> `18 + [3, 3]`), Rank 5 (`30g` -> `22 + [4, 4]`), and Rank 15 (`50g` -> `36 + [7, 7]`), with `scoreboard.player_row(side).gold_earned`, `kills`, and `assists` updated for every recipient.
     - **Delayed hero attribution & no player killer:** Living-caster Burn kill splits `70/30`; off-map/dead caster (no player killer) pays `0g` to killer and assists; expired assist (`> 8` side-turns) receives `0g` and no assist credit.
     - **Hidden-position feedback gating:** Floating gold text is suppressed at a fog-hidden assistant's hex when viewed by an enemy side.
   - **Control & income isolation (`baseline`, `income1`, and `public_in_profile`):**
     - `baseline` and `public_in_profile` keep `0g/turn` passive income (`30g`, `gold_earned=0` on Turns 1–3), live `4/8/16` creep kill XP, and live `100/0` hero bounty.
     - `income1` starts at `30g` (`gold_earned=0`) on Turn 1, pays `+1g/turn` starting Turn 2 (`31g`/`1` on Turn 2, `32g`/`2` on Turn 3), and keeps live `4/8/16` creep kill XP and live `100/0` hero bounty unchanged.
2. **Existing live smoke and replay suites:**
   - `python3 scripts/smoke_test.py`
   - `python3 scripts/smoke_test.py --hero-rework`
   - `python3 scripts/smoke_test.py --compact-rework`
   - `python3 scripts/test_scoreboard.py` (engine + Wesnoth replay validation)
