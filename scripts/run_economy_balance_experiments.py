"""Reproducible Crownstone Pass economy and inventory balance analysis (todo #442).

Separates:
  1. Deterministic scenario models derived directly from live repository rules
     (lua/shop_catalog.lua, lua/shop.lua, lua/shop_effects.lua, lua/gameplay.lua,
     lua/hero_progression.lua, lua/scoreboard.lua, scenarios/Crownstone_Pass.cfg).
  2. Focused Wesnoth 1.18 (--nogui) engine verifications run in disposable
     TemporaryDirectory profiles without touching any existing repository file.

Usage:
    python3 scripts/run_economy_balance_experiments.py
    python3 scripts/run_economy_balance_experiments.py --skip-engine
    python3 scripts/run_economy_balance_experiments.py --json-out /tmp/econ.json
"""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
from itertools import combinations_with_replacement
import json
import math
from pathlib import Path
import re
import shutil
import subprocess
from tempfile import TemporaryDirectory
from typing import Any

from dev_1v1 import ROOT, profile_options

# ---------------------------------------------------------------------------
# Live rule constants (cross-checked against repository source and engine)
# ---------------------------------------------------------------------------

STARTING_GOLD = 30
WAVE_INTERVAL = 5
BONUS_WAVE_INTERVAL = 5  # every 5th wave (Turn 25, 50, ...)
MELEE_PER_WAVE = 3
RANGED_PER_WAVE = 2
CREEPS_PER_REGULAR_WAVE = MELEE_PER_WAVE + RANGED_PER_WAVE

CREEP_GOLD = {0: 5, 1: 3, 2: 1}
LIVE_CREEP_KILL_XP = {0: 4, 1: 8, 2: 16}  # Wesnoth kill_experience=8
FLAT_CREEP_KILL_XP = {0: 4, 1: 4, 2: 4}
COMBAT_XP_BY_LEVEL = {0: 0, 1: 1, 2: 2}  # Wesnoth combat_experience=1

STRUCTURE_GOLD = {
    "CP_Outer_Tower": 25,
    "CP_Inner_Tower": 25,
    "CP_Base_Tower": 25,
    "CP_Barracks": 35,
}
TOTAL_ENEMY_STRUCTURE_GOLD = 2 * (25 + 25 + 25 + 35)  # 6 towers + 2 barracks = 220g

RANK_LIMIT = 20
SIDES_PER_ROUND = 8  # Assist window in lua/scoreboard.lua
LIVE_SLOTS = 3


def hero_kill_bounty(victim_rank: int) -> int:
    assert 0 <= victim_rank <= RANK_LIMIT
    return 20 + 2 * victim_rank


def rank_xp_cost(rank: int) -> int:
    assert 0 <= rank < RANK_LIMIT
    return 10 + 2 * rank


def cumulative_xp_for_rank(target_rank: int) -> int:
    assert 0 <= target_rank <= RANK_LIMIT
    return sum(rank_xp_cost(r) for r in range(target_rank))


def respawn_delay(rank: int) -> int:
    return 1 + (rank // 4)


# ---------------------------------------------------------------------------
# Direct parser for lua/shop_catalog.lua (zero drift from live catalog)
# ---------------------------------------------------------------------------

_TOKEN_RE = re.compile(
    r"""
    \s*(?:
        --[^\n]*                  # comment
      | (?P<string>"(?:[^"\\]|\\.)*")
      | (?P<concat>\.\.)
      | (?P<number>-?\d+)
      | (?P<ident>[A-Za-z_][A-Za-z0-9_]*)
      | (?P<punct>[{}=,\[\]])
    )
    """,
    re.VERBOSE,
)


def _tokenize_lua_table(text: str) -> list[tuple[str, str]]:
    text = text.strip()
    tokens: list[tuple[str, str]] = []
    pos = 0
    while pos < len(text):
        m = _TOKEN_RE.match(text, pos)
        if not m:
            raise ValueError(f"Unexpected character in shop_catalog.lua at {pos}: {text[pos:pos+40]!r}")
        pos = m.end()
        kind = m.lastgroup
        if kind:
            tokens.append((kind, m.group(kind)))
    return tokens


class _LuaParser:
    def __init__(self, tokens: list[tuple[str, str]]) -> None:
        self.tokens = tokens
        self.i = 0

    def peek(self) -> tuple[str, str] | None:
        return self.tokens[self.i] if self.i < len(self.tokens) else None

    def pop(self) -> tuple[str, str]:
        tok = self.tokens[self.i]
        self.i += 1
        return tok

    def parse_value(self) -> Any:
        tok = self.peek()
        assert tok is not None
        kind, val = tok
        if kind == "punct" and val == "{":
            return self.parse_table()
        if kind == "string":
            self.pop()
            s = json.loads(val)
            while self.peek() == ("concat", ".."):
                self.pop()
                nxt_kind, nxt_val = self.pop()
                assert nxt_kind == "string"
                s += json.loads(nxt_val)
            return s
        if kind == "number":
            self.pop()
            return int(val)
        if kind == "ident":
            self.pop()
            if val == "true":
                return True
            if val == "false":
                return False
            if val == "nil":
                return None
            raise ValueError(f"Unexpected identifier {val!r}")
        raise ValueError(f"Unexpected token {tok!r}")

    def parse_table(self) -> Any:
        assert self.pop() == ("punct", "{")
        array_items: list[Any] = []
        dict_items: dict[str, Any] = {}
        while True:
            tok = self.peek()
            assert tok is not None
            if tok == ("punct", "}"):
                self.pop()
                break
            if tok[0] == "ident" and self.i + 1 < len(self.tokens) and self.tokens[self.i + 1] == ("punct", "="):
                key = self.pop()[1]
                self.pop()  # '='
                dict_items[key] = self.parse_value()
            else:
                array_items.append(self.parse_value())
            if self.peek() == ("punct", ","):
                self.pop()
        if dict_items and array_items:
            raise ValueError("Mixed array/dict table not expected in shop_catalog.lua")
        return dict_items if dict_items else array_items


def load_live_catalog() -> tuple[list[dict[str, Any]], dict[str, dict[str, Any]]]:
    src = (ROOT / "lua/shop_catalog.lua").read_text(encoding="utf-8")
    start = src.index("local items = {") + len("local items = ")
    end = src.index("\nlocal by_id = {}")
    tokens = _tokenize_lua_table(src[start:end])
    items: list[dict[str, Any]] = _LuaParser(tokens).parse_value()
    by_id: dict[str, dict[str, Any]] = {}
    for item in items:
        price = item.get("purchase_gold") or item["recipe"]["total_gold"]
        item["full_price"] = price
        item["sale_value"] = price // 2
        item["is_recipe"] = "recipe" in item
        item["stack_duplicates"] = bool(item.get("stack_duplicates", False))
        by_id[item["id"]] = item
    return items, by_id


# ---------------------------------------------------------------------------
# Effect-based Utility slot classification
# ---------------------------------------------------------------------------

def classify_utility_eligibility(item: dict[str, Any]) -> tuple[bool, bool, str]:
    """Return (broad_eligible, strict_no_heavy_defense_eligible, reason).

    Broad effect whitelist for the 3+1 Utility slot:
      Include items with mobility (Boots), vision, sustain/recovery/ally-healing,
      or cleanse/counter-control effects, PROVIDED they grant NO direct hero
      weapon damage, NO extra strikes, NO crit chance, NO offensive accuracy,
      and NO offensive hit-control (Slow/Pin/Daze).

    Strict subset additionally excludes high physical defense (>10% phys res,
    i.e. Bastion Shield at +16% phys res) to measure the defensive ceiling
    sensitivity.
    """
    eff = item["effects"]
    disqualifiers: list[str] = []
    if eff.get("weapon_damage_per_strike", 0) > 0:
        disqualifiers.append("weapon_damage")
    if eff.get("strikes_per_combat", 0) > 0:
        disqualifiers.append("extra_strikes")
    if eff.get("critical_hit_chance_pp", 0) > 0:
        disqualifiers.append("crit")
    if eff.get("initiated_hit_chance"):
        disqualifiers.append("accuracy")
    if eff.get("initiated_hit_control"):
        disqualifiers.append(f"offensive_control:{eff['initiated_hit_control']}")

    if disqualifiers:
        return False, False, "excluded (" + ", ".join(disqualifiers) + ")"

    qualifiers: list[str] = []
    if eff.get("movement_points", 0) > 0:
        qualifiers.append("boots/mobility")
    if eff.get("vision_hexes", 0) > 0:
        qualifiers.append("vision")
    if eff.get("safe_recovery_hp_per_turn", 0) > 0:
        qualifiers.append("safe_recovery")
    if eff.get("outside_fountain_hp_per_turn", 0) > 0:
        qualifiers.append("outside_recovery")
    if eff.get("adjacent_ally_healing"):
        if eff["adjacent_ally_healing"].get("cleanse_burn"):
            qualifiers.append("ally_heal+cleanse")
        else:
            qualifiers.append("ally_heal")
    if eff.get("vampirism_pct", 0) > 0:
        qualifiers.append("vampirism_sustain")

    if not qualifiers:
        return False, False, "excluded (pure combat/stat component)"

    phys_res = eff.get("resistance_pp", {}).get("blade", 0)
    strict_ok = phys_res <= 10
    reason = "eligible (" + ", ".join(qualifiers) + ")"
    if not strict_ok:
        reason += " [heavy phys res +16%]"
    return True, strict_ok, reason


# ---------------------------------------------------------------------------
# Model 1: Starting 30g & passive income (0, +1, +2 gold per hero turn)
# ---------------------------------------------------------------------------

def passive_gold_by_turn(turn: int, income_per_turn: int) -> int:
    """Wesnoth pays side income at turn refresh starting Turn 2 (verified in-engine).

    Turn 1 has starting gold only (30g); Turn T >= 2 has received (T - 1) ticks
    of passive income.
    """
    assert turn >= 1
    return max(0, turn - 1) * income_per_turn


def simulate_income_scenario(
    name: str,
    income_per_turn: int,
    lh_per_wave: float,
    barracks_fall_turns: tuple[int | None, int | None] = (None, None),
    bonus_lh_fraction: float = 0.0,
    events_gold: dict[int, int] | None = None,
    max_turn: int = 50,
    shop_lag_turns: int = 3,
) -> dict[str, Any]:
    """Deterministic gold trajectory on Crownstone Pass.

    Wave w spawns at turn 5*w (army side turn). A hero farming that wave realizes
    last-hit gold by turn 5*w + shop_lag_turns (default +3 turns for wave walk,
    clearing, and fountain access; Turn 1 is immediate 30g opening).
    """
    events_gold = events_gold or {}
    t1_fall, t2_fall = barracks_fall_turns
    gold_by_turn: dict[int, int] = {}
    cum_creep_gold = 0.0
    cum_event_gold = 0

    for turn in range(1, max_turn + 1):
        # Check if a wave's gold is realized on this turn
        wave_spawn_turn = turn - shop_lag_turns
        if wave_spawn_turn >= WAVE_INTERVAL and wave_spawn_turn % WAVE_INTERVAL == 0:
            wave_num = wave_spawn_turn // WAVE_INTERVAL
            if t2_fall is not None and wave_spawn_turn >= t2_fall:
                tier = 2
            elif t1_fall is not None and wave_spawn_turn >= t1_fall:
                tier = 1
            else:
                tier = 0
            cum_creep_gold += lh_per_wave * CREEP_GOLD[tier]
            if wave_num % BONUS_WAVE_INTERVAL == 0 and bonus_lh_fraction > 0:
                bonus_tier = min(2, tier + 1)
                cum_creep_gold += bonus_lh_fraction * CREEP_GOLD[bonus_tier]
        if turn in events_gold:
            cum_event_gold += events_gold[turn]
        total = STARTING_GOLD + passive_gold_by_turn(turn, income_per_turn) + int(cum_creep_gold) + cum_event_gold
        gold_by_turn[turn] = total

    milestones = {
        "bulwark_42": 42,
        "wayfinder_46": 46,
        "menders_50": 50,
        "duelists_66": 66,
        "twinfang_72": 72,
        "support_2item_96": 96,
        "standard_3item_168": 168,
        "carry_peak_258": 258,
    }
    reached: dict[str, int | None] = {}
    for label, cost in milestones.items():
        reached[label] = next((t for t in range(1, max_turn + 1) if gold_by_turn[t] >= cost), None)

    return {
        "scenario": name,
        "income_per_turn": income_per_turn,
        "snapshots": {t: gold_by_turn[t] for t in (1, 10, 15, 20, 30, 40, 50)},
        "milestones": reached,
    }


def run_income_models() -> list[dict[str, Any]]:
    scenarios = [
        ("zoned_support_0lh", 0.0, (None, None), 0.0, {}),
        ("low_access_support_1lh", 1.0, (None, None), 0.0, {}),
        ("contested_lane_2lh", 2.0, (None, None), 0.5, {}),
        ("steady_solo_3lh_1k1t", 3.0, (30, None), 0.5, {18: 26, 26: 25}),
        ("free_farm_carry_5lh_snowball", 5.0, (30, 40), 1.0, {12: 24, 20: 25, 24: 30, 30: 35, 34: 36, 40: 35}),
    ]
    results = []
    for name, lh, falls, bonus_frac, ev in scenarios:
        for inc in (0, 1, 2):
            results.append(simulate_income_scenario(name, inc, lh, falls, bonus_frac, ev))
    return results


# ---------------------------------------------------------------------------
# Model 2: Creep kill XP (live 4/8/16 vs flat 4) separately from combat XP
# ---------------------------------------------------------------------------

def wave_yield(tier: int, is_bonus: bool, xp_table: dict[int, int]) -> dict[str, int]:
    gold = CREEPS_PER_REGULAR_WAVE * CREEP_GOLD[tier]
    kill_xp = CREEPS_PER_REGULAR_WAVE * xp_table[tier]
    combat_xp_1_trade_each = CREEPS_PER_REGULAR_WAVE * COMBAT_XP_BY_LEVEL[tier]
    if is_bonus:
        bonus_tier = min(2, tier + 1)
        gold += CREEP_GOLD[bonus_tier]
        kill_xp += xp_table[bonus_tier]
        combat_xp_1_trade_each += COMBAT_XP_BY_LEVEL[bonus_tier]
    return {
        "tier": tier,
        "bonus": is_bonus,
        "creeps": CREEPS_PER_REGULAR_WAVE + (1 if is_bonus else 0),
        "gold": gold,
        "kill_xp": kill_xp,
        "combat_xp_if_1_nonlethal_each": combat_xp_1_trade_each,
    }


def simulate_rank_timing(
    scenario_name: str,
    xp_mode: str,
    lh_per_wave: int,
    barracks_fall_waves: tuple[int | None, int | None],
    take_bonus_creep: bool = True,
    max_waves: int = 20,
) -> dict[str, Any]:
    """Compute wave/turn when hero hits key ranks from creep kill XP ONLY."""
    xp_table = LIVE_CREEP_KILL_XP if xp_mode == "live_4_8_16" else FLAT_CREEP_KILL_XP
    w1, w2 = barracks_fall_waves
    targets = (4, 5, 6, 10, 11, 15, 20)
    target_xp = {r: cumulative_xp_for_rank(r) for r in targets}
    reached_wave: dict[int, int | None] = {r: None for r in targets}
    total_xp = 0
    xp_at_wave: dict[int, int] = {}

    for w in range(1, max_waves + 1):
        if w2 is not None and w >= w2:
            tier = 2
        elif w1 is not None and w >= w1:
            tier = 1
        else:
            tier = 0
        total_xp += lh_per_wave * xp_table[tier]
        if w % BONUS_WAVE_INTERVAL == 0 and take_bonus_creep:
            total_xp += xp_table[min(2, tier + 1)]
        xp_at_wave[w] = total_xp
        for r in targets:
            if reached_wave[r] is None and total_xp >= target_xp[r]:
                reached_wave[r] = w

    return {
        "scenario": scenario_name,
        "xp_mode": xp_mode,
        "lh_per_wave": lh_per_wave,
        "xp_at_waves": {w: xp_at_wave[w] for w in (4, 6, 8, 10, 12, 16)},
        "rank_waves": reached_wave,
        "rank_spawn_turns": {r: (w * WAVE_INTERVAL if w is not None else None) for r, w in reached_wave.items()},
    }


def run_xp_models() -> dict[str, Any]:
    wave_table = []
    for tier in (0, 1, 2):
        for is_bonus in (False, True):
            live = wave_yield(tier, is_bonus, LIVE_CREEP_KILL_XP)
            flat = wave_yield(tier, is_bonus, FLAT_CREEP_KILL_XP)
            wave_table.append({
                "tier": tier,
                "bonus": is_bonus,
                "creeps": live["creeps"],
                "gold": live["gold"],
                "live_kill_xp": live["kill_xp"],
                "flat_kill_xp": flat["kill_xp"],
                "combat_xp_1_nonlethal_each": live["combat_xp_if_1_nonlethal_each"],
            })

    rank_scenarios = [
        ("intact_barracks_3lh", 3, (None, None)),
        ("intact_barracks_5lh", 5, (None, None)),
        ("one_barracks_down_w5_3lh", 3, (5, None)),
        ("one_barracks_down_w5_5lh", 5, (5, None)),
        ("two_barracks_down_w5_w7_3lh", 3, (5, 7)),
        ("two_barracks_down_w5_w7_5lh", 5, (5, 7)),
    ]
    timings = []
    for name, lh, falls in rank_scenarios:
        for mode in ("live_4_8_16", "flat_4"):
            timings.append(simulate_rank_timing(name, mode, lh, falls))

    return {
        "wave_table": wave_table,
        "rank_breakpoints": {r: cumulative_xp_for_rank(r) for r in (1, 4, 5, 6, 10, 11, 15, 20)},
        "timings": timings,
    }


# ---------------------------------------------------------------------------
# Model 3: Deterministic integer hero bounty splits (conserving live total)
# ---------------------------------------------------------------------------

def split_hero_bounty(
    total: int,
    assist_count: int,
    assist_num: int,
    assist_den: int,
    remainder_rule: str = "killer",
) -> tuple[int, list[int]]:
    """Deterministically split integer hero bounty `total` between killer and `assist_count` assists.

    - Live total is always conserved: killer + sum(assists) == total.
    - If assist_count == 0: killer gets `total`, assists = [].
    - Nominal assist pool = (total * assist_num) // assist_den.
    - remainder_rule == "killer":
        each assist gets `pool // assist_count`, and `pool % assist_count` returns
        to the killer (symmetric across assists, zero slot-order bias).
    - remainder_rule == "slot_order":
        first `pool % assist_count` assists (in side-number order) get +1g.
    """
    assert total >= 0 and assist_count >= 0
    if assist_count == 0 or assist_num == 0:
        return total, [0] * assist_count

    pool = (total * assist_num) // assist_den
    base_assist = pool // assist_count
    rem = pool % assist_count

    if remainder_rule == "killer":
        assists = [base_assist] * assist_count
        killer = total - sum(assists)
    elif remainder_rule == "slot_order":
        assists = [base_assist + (1 if idx < rem else 0) for idx in range(assist_count)]
        killer = total - sum(assists)
    else:
        raise ValueError(f"Unknown remainder rule: {remainder_rule}")

    assert killer + sum(assists) == total
    assert killer >= 0 and all(a >= 0 for a in assists)
    return killer, assists


def run_bounty_models() -> dict[str, Any]:
    schemes = [
        ("live_100_0", 0, 1, "killer"),
        ("split_70_30_rem_killer", 3, 10, "killer"),
        ("split_60_40_rem_killer", 4, 10, "killer"),
        ("split_70_30_rem_slot", 3, 10, "slot_order"),
        ("split_60_40_rem_slot", 4, 10, "slot_order"),
    ]
    # Assert conservation across ALL ranks 0..20 and assist counts 0..3
    for rank in range(RANK_LIMIT + 1):
        b = hero_kill_bounty(rank)
        for name, num, den, rem_rule in schemes:
            for k in (0, 1, 2, 3):
                killer, assists = split_hero_bounty(b, k, num, den, rem_rule)
                assert killer + sum(assists) == b, f"Conservation failed for {name} r={rank} k={k}"
                if k == 0:
                    assert killer == b and assists == []
                if rem_rule == "killer" and k > 0:
                    assert len(set(assists)) == 1, f"Non-symmetric assist payout for {name}"

    sample_ranks = (0, 1, 2, 5, 10, 15, 20)
    table = []
    for rank in sample_ranks:
        b = hero_kill_bounty(rank)
        row: dict[str, Any] = {"rank": rank, "bounty": b, "splits": {}}
        for name, num, den, rem_rule in schemes:
            row["splits"][name] = {
                k: {"killer": split_hero_bounty(b, k, num, den, rem_rule)[0],
                    "assists": split_hero_bounty(b, k, num, den, rem_rule)[1]}
                for k in (0, 1, 2)
            }
        table.append(row)

    # 3v3 team-fight budget illustration: 6 team hero kills at ranks [1, 3, 5, 8, 10, 12]
    # Carry gets 4 kills + 1 assist (k=1 or 2); Support gets 0 kills + 5 assists (3 with k=1, 2 with k=2)
    kill_log = [
        (1, "carry", ["support"]),
        (3, "carry", ["support", "bruiser"]),
        (5, "bruiser", ["support", "carry"]),
        (8, "carry", ["support"]),
        (10, "carry", ["support", "bruiser"]),
        (12, "bruiser", []),
    ]
    team_totals: dict[str, dict[str, int]] = {}
    for name, num, den, rem_rule in schemes[:3]:
        earned = {"carry": 0, "bruiser": 0, "support": 0}
        total_paid = 0
        for rank, killer_role, assist_roles in kill_log:
            b = hero_kill_bounty(rank)
            total_paid += b
            kp, aps = split_hero_bounty(b, len(assist_roles), num, den, rem_rule)
            earned[killer_role] += kp
            for role, ap in zip(assist_roles, aps):
                earned[role] += ap
        assert sum(earned.values()) == total_paid
        team_totals[name] = {**earned, "team_total": total_paid}

    return {"sample_table": table, "team_3v3_example": team_totals}


# ---------------------------------------------------------------------------
# Model 4: Inventory slots (3 general vs 3 general + 1 Utility slot)
# ---------------------------------------------------------------------------

def evaluate_build(items_in_build: tuple[dict[str, Any], ...]) -> dict[str, Any]:
    """Compute exact live effective stats per lua/shop_effects.lua."""
    seen: set[str] = set()
    active: list[dict[str, Any]] = []
    for it in items_in_build:
        if it["stack_duplicates"] or it["id"] not in seen:
            seen.add(it["id"])
            active.append(it)

    spend = sum(it["full_price"] for it in items_in_build)
    dmg = sum(it["effects"].get("weapon_damage_per_strike", 0) for it in active)
    hero_init_dmg = sum(
        it["effects"].get("initiated_combat_damage_per_strike", {}).get("enemy_hero", 0)
        for it in active
    )
    strikes = sum(it["effects"].get("strikes_per_combat", 0) for it in active)
    crit = sum(it["effects"].get("critical_hit_chance_pp", 0) for it in active)
    max_hp = sum(it["effects"].get("max_hp", 0) for it in active)
    phys_res = sum(it["effects"].get("resistance_pp", {}).get("blade", 0) for it in active)
    mag_res = sum(it["effects"].get("resistance_pp", {}).get("fire", 0) for it in active)
    boots_mp = max((it["effects"].get("movement_points", 0) for it in active), default=0)
    vision = sum(it["effects"].get("vision_hexes", 0) for it in active)
    safe_rec = sum(it["effects"].get("safe_recovery_hp_per_turn", 0) for it in active)
    out_rec = sum(it["effects"].get("outside_fountain_hp_per_turn", 0) for it in active)
    ally_heal = sum(
        it["effects"].get("adjacent_ally_healing", {}).get("hp", 0) for it in active
    )
    vamp = max((it["effects"].get("vampirism_pct", 0) for it in active), default=0)
    return {
        "spend": spend,
        "dmg": dmg,
        "dmg_vs_hero_init": dmg + hero_init_dmg,
        "strikes": strikes,
        "crit": crit,
        "max_hp": max_hp,
        "phys_res": phys_res,
        "mag_res": mag_res,
        "boots_mp": boots_mp,
        "vision": vision,
        "safe_rec": safe_rec,
        "out_rec": out_rec,
        "ally_heal": ally_heal,
        "vamp": vamp,
        "names": [it["name"] for it in items_in_build],
    }


def is_effective_legal(build: tuple[dict[str, Any], ...]) -> bool:
    """No wasted non-stacking duplicates."""
    seen: set[str] = set()
    for it in build:
        if not it["stack_duplicates"] and it["id"] in seen:
            return False
        seen.add(it["id"])
    return True


def summarize_slot_ceilings(
    all_items: list[dict[str, Any]],
    utility_pool: list[dict[str, Any]] | None,
) -> dict[str, Any]:
    """Enumerate all effective-legal 3-slot (or 3+1) builds and compute ceilings."""
    metrics = (
        "spend", "dmg", "dmg_vs_hero_init", "strikes", "crit", "max_hp",
        "phys_res", "mag_res", "boots_mp", "vision", "safe_rec", "out_rec", "ally_heal", "vamp",
    )
    best: dict[str, tuple[int, list[str]]] = {m: (-1, []) for m in metrics}
    legal_count = 0

    base_triples = [
        combo for combo in combinations_with_replacement(all_items, LIVE_SLOTS)
        if is_effective_legal(combo)
    ]

    if utility_pool is None:
        for combo in base_triples:
            legal_count += 1
            stats = evaluate_build(combo)
            for m in metrics:
                if stats[m] > best[m][0]:
                    best[m] = (stats[m], stats["names"])
    else:
        for combo in base_triples:
            for util in utility_pool:
                full = combo + (util,)
                if not is_effective_legal(full):
                    continue
                legal_count += 1
                stats = evaluate_build(full)
                for m in metrics:
                    if stats[m] > best[m][0]:
                        best[m] = (stats[m], stats["names"])

    return {
        "effective_legal_full_builds": legal_count,
        "ceilings": {m: {"value": v, "example": names} for m, (v, names) in best.items()},
    }


def run_inventory_models(items: list[dict[str, Any]]) -> dict[str, Any]:
    classifications = []
    broad_pool = []
    strict_pool = []
    for it in items:
        broad, strict, reason = classify_utility_eligibility(it)
        classifications.append({
            "id": it["id"],
            "name": it["name"],
            "live_category": it["category"],
            "full_price": it["full_price"],
            "stack_duplicates": it["stack_duplicates"],
            "broad_utility": broad,
            "strict_utility": strict,
            "reason": reason,
        })
        if broad:
            broad_pool.append(it)
        if strict:
            strict_pool.append(it)

    live_3 = summarize_slot_ceilings(items, None)
    plus1_broad = summarize_slot_ceilings(items, broad_pool)
    plus1_strict = summarize_slot_ceilings(items, strict_pool)

    # Turn-1 30g legal openings (1 to 3 items <= 30g, basics only)
    basics = [it for it in items if not it["is_recipe"]]
    t1_openings_count = 0
    for k in (1, 2, 3):
        for combo in combinations_with_replacement(basics, k):
            if is_effective_legal(combo) and sum(it["full_price"] for it in combo) <= STARTING_GOLD:
                t1_openings_count += 1

    return {
        "classifications": classifications,
        "broad_utility_count": len(broad_pool),
        "strict_utility_count": len(strict_pool),
        "turn1_30g_legal_openings": t1_openings_count,
        "live_3_slots": live_3,
        "slots_3_plus_1_broad": plus1_broad,
        "slots_3_plus_1_strict": plus1_strict,
    }


# ---------------------------------------------------------------------------
# Model 5: Late 1000g surplus vs price-only scaling
# ---------------------------------------------------------------------------

def run_price_surplus_models(by_id: dict[str, dict[str, Any]]) -> dict[str, Any]:
    kits = {
        "support_3slot": ["cp254-wayfinder-boots", "cp254-menders-staff", "cp254-banner-buckler"],
        "standard_3slot": ["cp254-wayfinder-boots", "cp254-bastion-shield", "cp254-duelists-edge"],
        "carry_max_3slot": ["cp254-crownbreaker", "cp254-twinfang-blade", "cp254-duelists-edge"],
        "carry_max_3plus1_broad": [
            "cp254-crownbreaker", "cp254-twinfang-blade", "cp254-duelists-edge", "cp254-bastion-shield"
        ],
    }

    def scaled_item_price(item: dict[str, Any], mode: str, mult: float) -> int:
        if mode == "blanket":
            return round(item["full_price"] * mult)
        if mode == "fees_only":
            if not item["is_recipe"]:
                return item["full_price"]
            ing_sum = sum(
                scaled_item_price(by_id[ing["id"]], "fees_only", mult) * ing["count"]
                for ing in item["recipe"]["ingredients"]
            )
            return ing_sum + round(item["recipe"]["fee_gold"] * mult)
        raise ValueError(mode)

    def turns_for_cost(cost: int, gold_per_wave: int) -> int:
        if cost <= STARTING_GOLD:
            return 1
        waves = math.ceil((cost - STARTING_GOLD) / gold_per_wave)
        return waves * WAVE_INTERVAL + 3  # +3 turn lane/shop lag

    rows = []
    for mode, mult in (
        ("blanket", 1.0),
        ("fees_only", 1.25),
        ("fees_only", 1.50),
        ("fees_only", 2.00),
        ("blanket", 1.25),
        ("blanket", 1.50),
        ("blanket", 2.00),
        ("blanket", 3.00),
    ):
        kit_costs = {
            k: sum(scaled_item_price(by_id[iid], mode, mult) for iid in ids)
            for k, ids in kits.items()
        }
        first_recipe_wayfinder = scaled_item_price(by_id["cp254-wayfinder-boots"], mode, mult)
        first_recipe_duelist = scaled_item_price(by_id["cp254-duelists-edge"], mode, mult)
        rows.append({
            "mode": mode,
            "multiplier": mult,
            "kit_costs": kit_costs,
            "surplus_from_1000g_standard_3slot": 1000 - kit_costs["standard_3slot"],
            "surplus_from_1000g_carry_max_3slot": 1000 - kit_costs["carry_max_3slot"],
            "surplus_from_1000g_carry_max_3plus1": 1000 - kit_costs["carry_max_3plus1_broad"],
            "wayfinder_turn_10g_wave": turns_for_cost(first_recipe_wayfinder, 10),
            "duelist_turn_15g_wave": turns_for_cost(first_recipe_duelist, 15),
        })

    return {"price_scaling_table": rows}


# ---------------------------------------------------------------------------
# Simple accounting / cost / rank / catalog assertions
# ---------------------------------------------------------------------------

def run_assertions(items: list[dict[str, Any]], by_id: dict[str, dict[str, Any]]) -> None:
    assert len(items) == 28, f"Expected 28 live items, got {len(items)}"
    basics = [it for it in items if not it["is_recipe"]]
    recipes = [it for it in items if it["is_recipe"]]
    assert len(basics) == 11 and len(recipes) == 17

    for it in items:
        assert it["sale_value"] == it["full_price"] // 2
        if it["is_recipe"]:
            ing_sum = sum(by_id[ing["id"]]["full_price"] * ing["count"] for ing in it["recipe"]["ingredients"])
            assert ing_sum + it["recipe"]["fee_gold"] == it["full_price"], f"Recipe sum mismatch: {it['id']}"

    stackable_ids = sorted(it["id"] for it in items if it["stack_duplicates"])
    assert stackable_ids == [
        "cp254-field-dressing",
        "cp254-iron-rivet",
        "cp254-keen-fang",
        "cp254-padded-vest",
        "cp254-ward-bead",
    ]

    # Closed-form rank XP check: sum_{r=0}^{R-1} (10 + 2r) == R * (9 + R)
    for r in range(RANK_LIMIT + 1):
        assert cumulative_xp_for_rank(r) == r * (9 + r)
    assert cumulative_xp_for_rank(5) == 70
    assert cumulative_xp_for_rank(10) == 190
    assert cumulative_xp_for_rank(11) == 220
    assert cumulative_xp_for_rank(20) == 580

    # Wave yields
    assert wave_yield(0, False, LIVE_CREEP_KILL_XP)["gold"] == 25
    assert wave_yield(1, False, LIVE_CREEP_KILL_XP)["gold"] == 15
    assert wave_yield(2, False, LIVE_CREEP_KILL_XP)["gold"] == 5
    assert wave_yield(0, True, LIVE_CREEP_KILL_XP)["gold"] == 28
    assert wave_yield(0, False, LIVE_CREEP_KILL_XP)["kill_xp"] == 20
    assert wave_yield(1, False, LIVE_CREEP_KILL_XP)["kill_xp"] == 40
    assert wave_yield(2, False, LIVE_CREEP_KILL_XP)["kill_xp"] == 80
    assert wave_yield(2, True, LIVE_CREEP_KILL_XP)["kill_xp"] == 96
    assert wave_yield(2, False, FLAT_CREEP_KILL_XP)["kill_xp"] == 20
    assert wave_yield(2, True, FLAT_CREEP_KILL_XP)["kill_xp"] == 24
    assert TOTAL_ENEMY_STRUCTURE_GOLD == 220


# ---------------------------------------------------------------------------
# Focused Wesnoth 1.18 engine verification in disposable TemporaryDirectory
# ---------------------------------------------------------------------------

ECON_VERIFY_LUA = r"""
local actions, tag, units = wesnoth.wml_actions, wml.tag, wesnoth.units
local shop = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop.lua")
local shop_effects = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local scoreboard = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/scoreboard.lua")

local variant = "income_0"
local ran_mechanics = false

local function emit(section, key, fields)
    local parts = { "CP_ECON", variant, section, key }
    for _, item in ipairs(fields) do
        parts[#parts + 1] = tostring(item[1]) .. "=" .. tostring(item[2])
    end
    wesnoth.log("warn", table.concat(parts, "|"))
end

local function verify_mechanics_on_turn2()
    local h1 = units.find_on_map { side = 1, canrecruit = true }[1]
    local h2 = units.find_on_map { side = 2, canrecruit = true }[1]
    local h3 = units.find_on_map { side = 3, canrecruit = true }[1]
    assert(h1 and h2 and h3, "Expected heroes on sides 1, 2, 3")

    -- 1. Shop Turn-1 30g opening, full-slot rejection, credit upgrade, resale
    local fx, fy = wesnoth.current.map.special_locations.sw_fountain[1], wesnoth.current.map.special_locations.sw_fountain[2]
    local sx, sy = wesnoth.paths.find_vacant_hex(fx, fy, h1)
    h1:extract()
    units.to_map(h1, sx, sy)
    local g0 = wesnoth.sides[1].gold
    local ok1, err1 = shop.apply(h1.id, "cp254-wooden-shield")
    local ok2, err2 = shop.apply(h1.id, "cp254-iron-rivet")
    local g_after_30 = wesnoth.sides[1].gold
    wesnoth.sides[1].gold = wesnoth.sides[1].gold + 32 -- grant 32g to test slot 3 + upgrade
    local ok3, err3 = shop.apply(h1.id, "cp254-marching-boots") -- fills slot 3, leaves 12g
    local ok_full, err_full = shop.apply(h1.id, "cp254-ward-bead") -- must fail inventory_full
    local ok_upg, err_upg = shop.apply(h1.id, "cp254-bulwark-shield") -- consumes shield+rivet (30g credit), costs 12g net
    local g_after_upg = wesnoth.sides[1].gold
    local inv_after_upg = shop.inventory(h1)
    local filled_after_upg = 0
    for s = 1, shop.capacity do if inv_after_upg[s] then filled_after_upg = filled_after_upg + 1 end end
    local bulwark_slot
    for s = 1, shop.capacity do if inv_after_upg[s] == "cp254-bulwark-shield" then bulwark_slot = s end end
    local ok_sell, err_sell = shop.sell(h1.id, bulwark_slot, "cp254-bulwark-shield")
    local g_after_sell = wesnoth.sides[1].gold
    emit("shop", "credit_and_sale", {
        { "start_gold", g0 },
        { "open_ok", tostring(ok1 and ok2) },
        { "after_30g_open", g_after_30 },
        { "fill3_ok", tostring(ok3) },
        { "full_blocked", tostring((not ok_full) and err_full == "inventory_full") },
        { "upgrade_ok", tostring(ok_upg) },
        { "after_upg_gold", g_after_upg },
        { "slots_after_upg", filled_after_upg },
        { "sell_ok", tostring(ok_sell) },
        { "sell_refund", g_after_sell - g_after_upg },
    })

    -- Reset Side 1 gold and inventory cleanly before creep/hero bounty tests
    wesnoth.sides[1].gold = 0
    h1.variables.cp_shop_inventory = {}
    shop_effects.refresh(h1)

    -- 2. Creep kill XP & gold for T0, T1, T2
    for tier = 0, 2 do
        local cx, cy = wesnoth.paths.find_vacant_hex(h1.x + 1, h1.y, h1)
        local creep = units.create { type = "CP_NE_Creep_" .. tier, side = 8, random_traits = false, upkeep = "loyal" }
        creep.variables.cp_lane = "north"
        creep.hitpoints = 1
        units.to_map(creep, cx, cy)
        local g_before = wesnoth.sides[1].gold
        local level = creep.level
        local kill_xp = progression.kill_xp(level)
        h1.experience = h1.experience + kill_xp
        actions.kill { id = creep.id, fire_event = true, tag.secondary_unit { id = h1.id } }
        emit("creep", "tier_" .. tier, {
            { "level", level },
            { "gold_delta", wesnoth.sides[1].gold - g_before },
            { "kill_xp", kill_xp },
            { "xp_total", h1.experience },
            { "rank_after", progression.hero_rank(h1) },
        })
    end

    -- 3. Hero bounty & live assist window (Side 3 damages Side 2 on T6 -> eligible)
    h2.variables.cp_hero_rank = 5
    local g1_before = wesnoth.sides[1].gold
    local g3_before = wesnoth.sides[3].gold
    scoreboard.damage(h3, h2, 5)
    local a3_before = scoreboard.player_row(3).assists
    actions.kill { id = h2.id, fire_event = true, tag.secondary_unit { id = h1.id } }
    local a3_after = scoreboard.player_row(3).assists
    emit("hero_bounty", "rank5_with_assist", {
        { "killer_gold_delta", wesnoth.sides[1].gold - g1_before },
        { "assist_gold_delta", wesnoth.sides[3].gold - g3_before },
        { "assist_count_delta", a3_after - a3_before },
        { "killer_rank", progression.hero_rank(h1) },
    })
end

function actions.cp_econ_probe()
    variant = wml.variables.cp_econ_variant or "income_0"
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side == 1 or side == 2 then
        local row = scoreboard.player_row(side)
        emit("income", "t" .. turn .. "_s" .. side, {
            { "turn", turn },
            { "side", side },
            { "gold", wesnoth.sides[side].gold },
            { "gold_earned", row and row.gold_earned or -1 },
        })
    end
    if variant == "income_0" and side == 1 and turn == 6 and not ran_mechanics then
        ran_mechanics = true
        verify_mechanics_on_turn2()
    end
    if side == 1 and turn == 6 then
        wesnoth.log("warn", "CP_ECON_DONE|" .. variant)
    end
end
"""

ECON_EVENTS_WML = """
    [event]
        name=prestart
        [set_variable]
            name=cp_econ_variant
            value={variant}
        [/set_variable]
        [set_variable]
            name=cp_hero_ai_off
            value=yes
        [/set_variable]
    [/event]
    [lua]
        code=<<wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/economy_verify.lua")>>
    [/lua]
    [event]
        name=turn refresh
        first_time_only=no
        [cp_econ_probe]
        [/cp_econ_probe]
    [/event]
"""


def run_engine_variant(variant: str, income_setting: int) -> list[dict[str, Any]]:
    with TemporaryDirectory(prefix=f"crownstone-econ-{variant}-") as temp_dir:
        profile = Path(temp_dir) / "match"
        addon = profile / "userdata/data/add-ons/wesnoth-crownstone"
        (addon / "scenarios").mkdir(parents=True)
        for name in ("_main.cfg", "eras", "gui", "images", "maps", "units"):
            (addon / name).symlink_to(ROOT / name)
        shutil.copytree(ROOT / "lua", addon / "lua")
        (addon / "lua/economy_verify.lua").write_text(ECON_VERIFY_LUA, encoding="utf-8")

        scenario_path = Path("scenarios/Crownstone_Pass.cfg")
        scenario = (ROOT / scenario_path).read_text(encoding="utf-8")
        scenario = scenario.replace("    theme=CP_Equipment\n", "")
        if income_setting != -2:
            old = "        gold=30\n        income=-2"
            new = f"        gold=30\n        income={income_setting}"
            assert scenario.count(old) == 1
            scenario = scenario.replace(old, new, 1)
        assert scenario.count("[/multiplayer]") == 1
        events = ECON_EVENTS_WML.format(variant=variant)
        (addon / scenario_path).write_text(
            scenario.replace("[/multiplayer]", events + "[/multiplayer]"),
            encoding="utf-8",
        )

        result = subprocess.run(
            [
                "wesnoth", "--nogui", *profile_options(profile),
                "--multiplayer", "--scenario", "Crownstone_Pass",
                "--era", "Crownstone_Pass_Era", "--turns", "6",
                "--controller", "1:ai", "--controller", "2:ai",
                "--controller", "3:ai", "--controller", "4:null",
                "--controller", "5:null", "--controller", "6:null",
            ],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=90,
        )
        done_marker = f"CP_ECON_DONE|{variant}"
        if result.returncode or done_marker not in result.stdout or " error " in result.stdout:
            raise RuntimeError(f"Engine verification {variant} failed:\n{result.stdout}")

        rows: list[dict[str, Any]] = []
        for line in result.stdout.splitlines():
            idx = line.find("CP_ECON|")
            if idx == -1:
                continue
            parts = line[idx:].split("|")
            rec: dict[str, Any] = {"variant": parts[1], "section": parts[2], "key": parts[3]}
            for item in parts[4:]:
                k, v = item.split("=", 1)
                rec[k] = v
            rows.append(rec)
        return rows


def run_engine_verifications(workers: int = 3) -> dict[str, Any]:
    variants = [
        ("income_0", -2),
        ("income_1", -1),
        ("income_2", 0),
    ]
    all_rows: list[dict[str, Any]] = []
    with ThreadPoolExecutor(max_workers=max(1, workers)) as pool:
        futs = [(v, inc, pool.submit(run_engine_variant, v, inc)) for v, inc in variants]
        for v, inc, fut in futs:
            rows = fut.result()
            all_rows.extend(rows)

    # Assert engine outputs match expected Wesnoth 1.18 rules
    by_key = {(r["variant"], r["section"], r["key"]): r for r in all_rows}
    for variant, inc_per_turn in (("income_0", 0), ("income_1", 1), ("income_2", 2)):
        for turn in range(1, 7):
            for side in (1, 2):
                r = by_key[(variant, "income", f"t{turn}_s{side}")]
                expected_gold = STARTING_GOLD + (turn - 1) * inc_per_turn
                expected_earned = (turn - 1) * inc_per_turn
                assert int(r["gold"]) == expected_gold, f"{variant} t{turn} s{side}: {r}"
                assert int(r["gold_earned"]) == expected_earned, f"{variant} t{turn} s{side}: {r}"

    shop_row = by_key[("income_0", "shop", "credit_and_sale")]
    assert int(shop_row["start_gold"]) == 30
    assert shop_row["open_ok"] == "true" and int(shop_row["after_30g_open"]) == 0
    assert shop_row["fill3_ok"] == "true" and shop_row["full_blocked"] == "true"
    assert shop_row["upgrade_ok"] == "true" and int(shop_row["after_upg_gold"]) == 0
    assert int(shop_row["slots_after_upg"]) == 2
    assert shop_row["sell_ok"] == "true" and int(shop_row["sell_refund"]) == 21

    for tier, exp_gold in enumerate((5, 3, 1)):
        cr = by_key[("income_0", "creep", f"tier_{tier}")]
        assert int(cr["gold_delta"]) == exp_gold, f"Creep T{tier} gold: {cr}"
        assert int(cr["kill_xp"]) == 4, f"Creep T{tier} xp: {cr}"

    hb = by_key[("income_0", "hero_bounty", "rank5_with_assist")]
    assert int(hb["killer_gold_delta"]) == 30
    assert int(hb["assist_gold_delta"]) == 0
    assert int(hb["assist_count_delta"]) == 1

    return {"records": all_rows, "verified_assertions": True}


# ---------------------------------------------------------------------------
# Pretty stdout report
# ---------------------------------------------------------------------------

def print_summary(results: dict[str, Any]) -> None:
    print("=== Crownstone Pass Economy & Inventory Analysis (todo #442) ===")
    print(f"Catalog verified: {len(results['inventory']['classifications'])} items "
          f"(Broad Utility: {results['inventory']['broad_utility_count']}, "
          f"Strict Utility: {results['inventory']['strict_utility_count']})")

    print("\n--- 1. Passive Income Scenarios (Gold at T10/T20/T30/T40/T50 | Wayfinder 46g / Standard 168g) ---")
    for row in results["income"]:
        s = row["snapshots"]
        m = row["milestones"]
        print(
            f"  {row['scenario']:30s} +{row['income_per_turn']}g/t | "
            f"T10={s[10]:3d} T20={s[20]:3d} T30={s[30]:3d} T40={s[40]:3d} T50={s[50]:3d} | "
            f"Wayf={str(m['wayfinder_46']):>4s} 2-Item={str(m['support_2item_96']):>4s} 3-Item={str(m['standard_3item_168']):>4s}"
        )

    print("\n--- 2. Creep Kill XP: Live 4/8/16 vs Flat 4 (Rank 5 / 10 / 11 / 20 Spawn Turn) ---")
    for row in results["xp"]["timings"]:
        rt = row["rank_spawn_turns"]
        print(
            f"  {row['scenario']:28s} {row['xp_mode']:11s} | "
            f"R5={str(rt[5]):>4s} R10={str(rt[10]):>4s} R11={str(rt[11]):>4s} R20={str(rt[20]):>4s}"
        )

    print("\n--- 3. Hero Bounty Splits (3v3 6-Kill Team Example, Total=198g) ---")
    for scheme, totals in results["bounty"]["team_3v3_example"].items():
        print(
            f"  {scheme:24s} | carry={totals['carry']:3d}g bruiser={totals['bruiser']:3d}g "
            f"support={totals['support']:3d}g (sum={totals['team_total']}g)"
        )

    print("\n--- 4. Inventory Ceilings (3 General vs 3+1 Broad vs 3+1 Strict) ---")
    for label, key in (("Live 3 slots", "live_3_slots"),
                       ("3+1 Broad Utility", "slots_3_plus_1_broad"),
                       ("3+1 Strict Utility", "slots_3_plus_1_strict")):
        c = results["inventory"][key]["ceilings"]
        print(
            f"  {label:18s} | builds={results['inventory'][key]['effective_legal_full_builds']:5d} "
            f"max_spend={c['spend']['value']:3d}g dmg={c['dmg']['value']} crit={c['crit']['value']}% "
            f"phys={c['phys_res']['value']}% mag={c['mag_res']['value']}% hp=+{c['max_hp']['value']} "
            f"vis=+{c['vision']['value']} heal=+{c['ally_heal']['value']}"
        )

    print("\n--- 5. Price Scaling vs 1000g Late Surplus ---")
    for row in results["price_surplus"]["price_scaling_table"]:
        kc = row["kit_costs"]
        print(
            f"  {row['mode']:9s} x{row['multiplier']:<4.2f} | std3={kc['standard_3slot']:3d}g "
            f"(rem {row['surplus_from_1000g_standard_3slot']:4d}g) max3={kc['carry_max_3slot']:3d}g "
            f"(rem {row['surplus_from_1000g_carry_max_3slot']:4d}g) | "
            f"Wayf@10g/w=T{row['wayfinder_turn_10g_wave']} Duel@15g/w=T{row['duelist_turn_15g_wave']}"
        )

    if "engine" in results:
        print(f"\n--- 6. Engine Verification (Wesnoth 1.18.8 disposable profile) ---")
        print(f"  PASSED ({len(results['engine']['records'])} engine log records verified)")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--skip-engine", action="store_true", help="skip disposable Wesnoth engine verification")
    parser.add_argument("--json-out", type=Path, help="optional path to write structured JSON results")
    parser.add_argument("--workers", type=int, default=3, help="parallel Wesnoth processes (default: 3)")
    args = parser.parse_args()

    items, by_id = load_live_catalog()
    run_assertions(items, by_id)

    results: dict[str, Any] = {
        "income": run_income_models(),
        "xp": run_xp_models(),
        "bounty": run_bounty_models(),
        "inventory": run_inventory_models(items),
        "price_surplus": run_price_surplus_models(by_id),
    }
    if not args.skip_engine:
        results["engine"] = run_engine_verifications(workers=args.workers)

    print_summary(results)

    if args.json_out:
        args.json_out.parent.mkdir(parents=True, exist_ok=True)
        args.json_out.write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")
        print(f"\nWrote JSON results to {args.json_out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
