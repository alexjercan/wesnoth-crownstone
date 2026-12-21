-- Headless engine verification for isolated Crownstone Pass economy playtest (todo #448).
-- Runs real Wesnoth combat, Burn/harm delayed attribution, scoreboard, and income paths.

local actions, tag, units = wesnoth.wml_actions, wml.tag, wesnoth.units
local scoreboard = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/scoreboard.lua")
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local shop = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop.lua")
local hero_combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
local economy_playtest = wesnoth.require("~add-ons/wesnoth-crownstone/dev/lua/economy_playtest.lua")

local done = false

local function log_pass(msg)
    wesnoth.log("warn", "CP_ECON_TEST|" .. tostring(wml.variables.cp_economy_playtest_variant or "public") .. "|" .. msg)
end

local function move_to_vacant(unit, x, y)
    local vx, vy = wesnoth.paths.find_vacant_hex(x, y, unit)
    assert(vx and vy, "No vacant hex near " .. x .. "," .. y)
    unit:extract()
    units.to_map(unit, vx, vy)
    return vx, vy
end

local function place_adjacent(unit, anchor)
    for x, y in wesnoth.map.iter_adjacent(wesnoth.current.map, anchor.x, anchor.y) do
        if not units.get(x, y) and unit:movement_on(wesnoth.current.map[{ x, y }]) <= unit.max_moves then
            unit:extract()
            units.to_map(unit, x, y)
            return x, y
        end
    end
    error("No adjacent vacant passable hex next to " .. anchor.id)
end

local function make_hero_lethal(hero)
    -- Give deterministic 100% hit chance / high melee damage for reliable native kills in test.
    hero:remove_modifications({ id = "cp_test_lethal" }, "object")
    hero:add_modification("object", {
        id = "cp_test_lethal",
        silent = true,
        tag.effect { apply_to = "attack", range = "melee", set_damage = 40, set_attacks = 1 },
        tag.effect {
            apply_to = "attack",
            range = "melee",
            tag.set_specials {
                mode = "replace",
                tag.chance_to_hit { id = "cp_test_sure", value = 100, cumulative = false },
            },
        },
    })
    hero.attacks_left = 1
    hero.moves = hero.max_moves
end

local function native_attack(attacker, defender)
    attacker.attacks_left = 1
    attacker.moves = attacker.max_moves
    local atk_range = attacker.attacks[1].range
    local def_weapon = -1
    for i, w in ipairs(defender.attacks) do
        if w.range == atk_range then
            def_weapon = i - 1
            break
        end
    end
    actions.do_command {
        tag.attack {
            weapon = 0,
            defender_weapon = def_weapon,
            tag.source { x = attacker.x, y = attacker.y },
            tag.destination { x = defender.x, y = defender.y },
        },
    }
end

local function spawn_test_creep(tier, hp, anchor)
    local creep = units.create {
        type = "CP_NE_Creep_" .. tier,
        side = 8,
        random_traits = false,
        upkeep = "loyal",
    }
    creep.variables.cp_lane = "north"
    assert(creep.level == 0, "Every creep tier must use combat level 0")
    creep.hitpoints = hp
    for x, y in wesnoth.map.iter_adjacent(wesnoth.current.map, anchor.x, anchor.y) do
        if not units.get(x, y) then
            units.to_map(creep, x, y)
            return units.get(x, y)
        end
    end
    error("No adjacent hex for creep")
end

local function total_hero_xp(hero)
    local r = progression.hero_rank(hero)
    return r * (9 + r) + hero.experience
end

local function respawn_immediately(side)
    local key = "cp_respawn_" .. side
    local cfg = wml.variables[key .. ".unit"]
    if cfg then
        local u = units.create(cfg)
        u.hitpoints = u.max_hitpoints
        u.moves = u.max_moves
        u.attacks_left = u.max_attacks
        local fx, fy = wesnoth.current.map.special_locations.ne_fountain[1],
            wesnoth.current.map.special_locations.ne_fountain[2]
        local vx, vy = wesnoth.paths.find_vacant_hex(fx, fy, u)
        units.to_map(u, vx, vy)
        wml.variables[key] = nil
        return units.get(vx, vy)
    end
    return units.find_on_map { side = side, canrecruit = true }[1]
end

local function check_duelist_and_shop(h1)
    -- Verify approved live Duelist adjustment at HEAD ebab9ed (base saber strikes = 3).
    local duelist = units.create { type = "CP_Hero_Duelist", side = 1, random_traits = false }
    local saber_strikes
    for _, atk in ipairs(duelist.attacks) do
        if atk.name == "saber" then saber_strikes = atk.number end
    end
    assert(saber_strikes == 3, "Expected live Duelist base saber strikes == 3, got " .. tostring(saber_strikes))

    -- Verify 3-slot shop rules preserved.
    local fx, fy = wesnoth.current.map.special_locations.sw_fountain[1],
        wesnoth.current.map.special_locations.sw_fountain[2]
    move_to_vacant(h1, fx, fy)
    local saved_gold = wesnoth.sides[1].gold
    wesnoth.sides[1].gold = 60
    assert(shop.capacity == 3, "Expected 3 shop slots")
    assert(shop.apply(h1.id, "cp254-iron-rivet"))
    assert(shop.apply(h1.id, "cp254-padded-vest"))
    assert(shop.apply(h1.id, "cp254-cloak"))
    local ok_full, err_full = shop.apply(h1.id, "cp254-field-dressing")
    assert(not ok_full and err_full == "inventory_full", "Expected 4th item rejected with inventory_full")
    h1.variables.cp_shop_inventory = {}
    wesnoth.sides[1].gold = saved_gold
    log_pass("duelist_and_shop_ok")
end

local function run_main_checks()
    local h1 = units.find_on_map { side = 1, canrecruit = true }[1]
    local h2 = units.find_on_map { side = 2, canrecruit = true }[1]
    local h3 = units.find_on_map { side = 3, canrecruit = true }[1]
    local h4 = units.find_on_map { side = 4, canrecruit = true }[1]
    local h5 = units.find_on_map { side = 5, canrecruit = true }[1]
    local h6 = units.find_on_map { side = 6, canrecruit = true }[1]
    assert(h1 and h2 and h3 and h4 and h5 and h6, "Expected all 6 heroes drafted in 3v3")
    assert(h1.variables.cp_hero_rework == true, "Expected cp_hero_rework enabled")
    check_duelist_and_shop(h1)

    -- Move h1 to an open central hex for controlled combat checks.
    move_to_vacant(h1, 20, 20)
    make_hero_lethal(h1)

    -- 1. Native combat creep kill XP across Tiers 2, 1, 0 starting from 0 XP.
    h1.variables.cp_hero_rank = 0
    h1.experience = 0
    h1.max_experience = 10
    local g_before = wesnoth.sides[1].gold
    local ge_before = scoreboard.player_row(1).gold_earned
    local lh_before = scoreboard.player_row(1).last_hits

    local c2 = spawn_test_creep(2, 1, h1)
    native_attack(h1, c2)
    h1 = units.get(h1.id)
    assert(h1.experience == 4 and progression.hero_rank(h1) == 0,
        "T2 native creep kill must grant exactly 4 XP without spurious rank-up; got xp=" .. h1.experience .. " rank=" .. progression.hero_rank(h1))
    assert(wesnoth.sides[1].gold - g_before == 1, "T2 creep gold must stay 1")
    assert(scoreboard.player_row(1).gold_earned - ge_before == 1, "T2 creep gold_earned must track +1")
    assert(scoreboard.player_row(1).last_hits - lh_before == 1, "T2 creep last_hits must track +1")

    local c1 = spawn_test_creep(1, 1, h1)
    native_attack(h1, c1)
    h1 = units.get(h1.id)
    assert(h1.experience == 8 and progression.hero_rank(h1) == 0,
        "T1 native creep kill must grant exactly 4 XP (total 8); got xp=" .. h1.experience)
    assert(wesnoth.sides[1].gold - g_before == 4, "T1 creep gold must stay 3 (cum 4)")

    local c0 = spawn_test_creep(0, 1, h1)
    native_attack(h1, c0)
    h1 = units.get(h1.id)
    -- 8 + 4 = 12 >= 10 -> advances to Rank 1 with 2 XP remaining.
    assert(progression.hero_rank(h1) == 1 and h1.experience == 2,
        "T0 native creep kill must grant 4 XP and advance cleanly to Rank 1 with 2 XP; got rank="
        .. progression.hero_rank(h1) .. " xp=" .. h1.experience)
    assert(wesnoth.sides[1].gold - g_before == 9, "T0 creep gold must stay 5 (cum 9)")
    assert(scoreboard.player_row(1).last_hits - lh_before == 3, "Expected 3 creep last_hits")
    log_pass("native_creep_tiers_ok")

    -- 2. Non-lethal combat against T1 and T2 creeps awards zero XP.
    h1.experience = 0
    h1.max_experience = 50
    local tough2 = spawn_test_creep(2, 200, h1)
    tough2.level = 2 -- Simulate a creep already on the map in an older save.
    native_attack(h1, tough2)
    h1 = units.get(h1.id)
    assert(tough2.level == 0, "Combat must restore the creep level in older saves")
    assert(h1.experience == 0, "Combat vs T2 creep must grant zero XP; got " .. h1.experience)
    tough2:erase()
    local tough1 = spawn_test_creep(1, 200, h1)
    native_attack(h1, tough1)
    h1 = units.get(h1.id)
    assert(h1.experience == 0, "Combat vs T1 creep must grant zero XP; got " .. h1.experience)
    tough1:erase()
    log_pass("zero_creep_combat_xp_ok")

    -- 3. Delayed effect (Burn -> harm()) creep kills across T0, T1, T2 grant exactly 4 XP each.
    local xp_burn_before = total_hero_xp(h1)
    local g_burn_before = wesnoth.sides[1].gold
    local lh_burn_before = scoreboard.player_row(1).last_hits
    for tier = 0, 2 do
        local bc = spawn_test_creep(tier, 1, h1)
        bc.variables.cp_burn_turns = 1
        bc.variables.cp_burn_damage = 4
        bc.variables.cp_burn_source = h1.id
    end
    hero_combat.burn_turn(8)
    h1 = units.get(h1.id)
    local burn_xp_gained = total_hero_xp(h1) - xp_burn_before
    assert(burn_xp_gained == 12, "Delayed Burn kills of T0+T1+T2 creeps must grant 4+4+4=12 XP; got " .. burn_xp_gained)
    assert(wesnoth.sides[1].gold - g_burn_before == 9, "Delayed Burn creep gold must stay 5+3+1=9")
    assert(scoreboard.player_row(1).last_hits - lh_burn_before == 3, "Delayed Burn creep last_hits must track +3")
    log_pass("delayed_creep_burn_ok")

    -- 4. Structure kill gold & XP unchanged, last_hits unchanged.
    local tower = units.get("ne_north_outer_tower")
    assert(tower, "Expected ne_north_outer_tower")
    tower.status.invulnerable = false
    tower.hitpoints = 1
    place_adjacent(h1, tower)
    local xp_tower_before = total_hero_xp(h1)
    local gt_before = wesnoth.sides[1].gold
    local lht_before = scoreboard.player_row(1).last_hits
    local tower_expected_xp = progression.kill_xp(tower.level)
    native_attack(h1, tower)
    h1 = units.get(h1.id)
    local tower_xp_gained = total_hero_xp(h1) - xp_tower_before
    assert(wesnoth.sides[1].gold - gt_before == 25, "Tower gold must stay 25")
    assert(tower_xp_gained == tower_expected_xp, "Tower kill XP must stay " .. tower_expected_xp .. ", got " .. tower_xp_gained)
    assert(scoreboard.player_row(1).last_hits == lht_before, "Tower kill must not increment last_hits")
    log_pass("structure_unchanged_ok")

    -- 5. Hero bounty split: 0 assists, 1 assist, 2 assists (including odd remainder cases).
    move_to_vacant(h1, 20, 20)
    local function run_bounty_case(label, victim_rank, assisters, exp_killer, exp_assist, exp_xp)
        h2 = respawn_immediately(2)
        h2.variables.cp_hero_rank = victim_rank
        h2.level = victim_rank
        h2.hitpoints = 10
        place_adjacent(h2, h1)
        wml.variables["cp_scoreboard.hits_2"] = nil
        for _, helper in ipairs(assisters) do
            scoreboard.damage(helper, h2, 5)
        end
        h2.hitpoints = 1
        local xp_before = total_hero_xp(h1)
        local g1, ge1, k1 = wesnoth.sides[1].gold, scoreboard.player_row(1).gold_earned, scoreboard.player_row(1).kills
        local g3, ge3, a3 = wesnoth.sides[3].gold, scoreboard.player_row(3).gold_earned, scoreboard.player_row(3).assists
        local g5, ge5, a5 = wesnoth.sides[5].gold, scoreboard.player_row(5).gold_earned, scoreboard.player_row(5).assists
        native_attack(h1, h2)
        h1 = units.get(h1.id)
        assert(wesnoth.sides[1].gold - g1 == exp_killer, label .. ": killer gold mismatch, got " .. (wesnoth.sides[1].gold - g1))
        assert(scoreboard.player_row(1).gold_earned - ge1 == exp_killer, label .. ": killer scoreboard gold mismatch")
        assert(scoreboard.player_row(1).kills - k1 == 1, label .. ": killer kills mismatch")
        if exp_xp then
            local gained = total_hero_xp(h1) - xp_before
            assert(gained == exp_xp, label .. ": hero kill XP must stay " .. exp_xp .. ", got " .. gained)
        end
        local s3_exp = (#assisters >= 1) and exp_assist or 0
        local s5_exp = (#assisters >= 2) and exp_assist or 0
        assert(wesnoth.sides[3].gold - g3 == s3_exp, label .. ": assist1 gold mismatch, got " .. (wesnoth.sides[3].gold - g3))
        assert(scoreboard.player_row(3).gold_earned - ge3 == s3_exp, label .. ": assist1 scoreboard gold mismatch")
        assert(scoreboard.player_row(3).assists - a3 == (#assisters >= 1 and 1 or 0), label .. ": assist1 count mismatch")
        assert(wesnoth.sides[5].gold - g5 == s5_exp, label .. ": assist2 gold mismatch, got " .. (wesnoth.sides[5].gold - g5))
        assert(scoreboard.player_row(5).gold_earned - ge5 == s5_exp, label .. ": assist2 scoreboard gold mismatch")
        assert(scoreboard.player_row(5).assists - a5 == (#assisters >= 2 and 1 or 0), label .. ": assist2 count mismatch")
        assert(exp_killer + s3_exp + s5_exp == 20 + 2 * victim_rank, label .. ": bounty conservation failed")
    end

    -- 0 assists, Rank 5 (30g), Lv1 -> killer 30g, +8 hero kill XP
    run_bounty_case("0_assists_r5", 5, {}, 30, 0, 8)
    -- 1 assist, Rank 5 (30g), Lv1 -> pool=9, killer 21g, assist 9g
    run_bounty_case("1_assist_r5", 5, { h3 }, 21, 9, 8)
    -- 2 assists, Rank 2 (24g), Lv1 -> pool=7, each assist=3, residue 1 -> killer 18g
    run_bounty_case("2_assists_r2_rem", 2, { h3, h5 }, 18, 3, 8)
    -- 2 assists, Rank 5 (30g), Lv1 -> pool=9, each assist=4, residue 1 -> killer 22g
    run_bounty_case("2_assists_r5_rem", 5, { h3, h5 }, 22, 4, 8)
    -- 2 assists, Rank 15 (50g), Lv2 -> pool=15, each assist=7, residue 1 -> killer 36g, +16 hero kill XP
    run_bounty_case("2_assists_r15_rem", 15, { h3, h5 }, 36, 7, 16)
    log_pass("hero_bounty_splits_ok")

    -- 6. Delayed attribution hero kill (living caster splits 70/30; dead/no player killer pays 0).
    h2 = respawn_immediately(2)
    h2.variables.cp_hero_rank = 5
    h2.hitpoints = 1
    wml.variables["cp_scoreboard.hits_2"] = nil
    scoreboard.damage(h3, h2, 5)
    h2.variables.cp_burn_turns = 1
    h2.variables.cp_burn_damage = 4
    h2.variables.cp_burn_source = h1.id
    local g1b, g3b = wesnoth.sides[1].gold, wesnoth.sides[3].gold
    hero_combat.burn_turn(2)
    assert(wesnoth.sides[1].gold - g1b == 21 and wesnoth.sides[3].gold - g3b == 9,
        "Living-caster delayed Burn hero kill must split 21/9")

    -- No player killer (dead/absent caster ID -> source nil) pays 0 to killer and 0 to assist.
    h2 = respawn_immediately(2)
    h2.variables.cp_hero_rank = 5
    h2.hitpoints = 1
    wml.variables["cp_scoreboard.hits_2"] = nil
    scoreboard.damage(h3, h2, 5)
    h2.variables.cp_burn_turns = 1
    h2.variables.cp_burn_damage = 4
    h2.variables.cp_burn_source = "nonexistent_dead_caster"
    local g1n, g3n, a3n = wesnoth.sides[1].gold, wesnoth.sides[3].gold, scoreboard.player_row(3).assists
    hero_combat.burn_turn(2)
    assert(wesnoth.sides[1].gold == g1n and wesnoth.sides[3].gold == g3n and scoreboard.player_row(3).assists == a3n,
        "No-player-killer death must pay 0 to killer and 0 to assists")
    log_pass("delayed_hero_attribution_ok")

    -- 7. Expired assist window (> 8 side-turns) gives full bounty to killer, 0 to expired assister.
    h2 = respawn_immediately(2)
    h2.variables.cp_hero_rank = 5
    h2.hitpoints = 1
    place_adjacent(h2, h1)
    wml.variables["cp_scoreboard.hits_2"] = nil
    wml.variables["cp_scoreboard.hits_2.slot_3"] = (wesnoth.current.turn * 8 + wesnoth.current.side) - 9
    local g1e, g3e, a3e = wesnoth.sides[1].gold, wesnoth.sides[3].gold, scoreboard.player_row(3).assists
    native_attack(h1, h2)
    h1 = units.get(h1.id)
    assert(wesnoth.sides[1].gold - g1e == 30 and wesnoth.sides[3].gold == g3e and scoreboard.player_row(3).assists == a3e,
        "Expired assist (>8 side-turns) must not receive split or assist credit")
    log_pass("expired_assist_ok")

    -- 8. Fog / hidden-position feedback check: floating_text must not leak hidden assistant to enemy viewer.
    local sw_fx, sw_fy = wesnoth.current.map.special_locations.sw_fountain[1],
        wesnoth.current.map.special_locations.sw_fountain[2]
    move_to_vacant(h3, sw_fx, sw_fy)
    local hidden_from_ne = not h3:matches { tag.filter_vision { side = 2, visible = true } }
    assert(hidden_from_ne, "Expected h3 at SW fountain to be hidden in fog from Side 2")

    h2 = respawn_immediately(2)
    h2.variables.cp_hero_rank = 5
    h2.hitpoints = 1
    place_adjacent(h2, h1)
    wml.variables["cp_scoreboard.hits_2"] = nil
    scoreboard.damage(h3, h2, 5)
    local orig_viewing = wesnoth.interface.get_viewing_side
    local orig_float = actions.floating_text
    local floated_coords = {}
    wesnoth.interface.get_viewing_side = function() return 2, false end
    actions.floating_text = function(cfg)
        floated_coords[#floated_coords + 1] = { x = cfg.x, y = cfg.y, text = tostring(cfg.text) }
    end
    native_attack(h1, h2)
    wesnoth.interface.get_viewing_side = orig_viewing
    actions.floating_text = orig_float
    for _, entry in ipairs(floated_coords) do
        assert(not (entry.x == h3.x and entry.y == h3.y),
            "Hidden assistant position leaked via floating_text to enemy viewer!")
    end
    log_pass("fog_feedback_ok")
end

local function run_control_checks()
    -- Baseline and income1 use 4 XP per creep kill and pay the full hero bounty to the killer.
    local h1 = units.find_on_map { side = 1, canrecruit = true }[1]
    local h2 = units.find_on_map { side = 2, canrecruit = true }[1]
    local h3 = units.find_on_map { side = 3, canrecruit = true }[1]
    assert(h1 and h2 and h3, "Expected heroes on sides 1, 2, 3")
    move_to_vacant(h1, 20, 20)
    make_hero_lethal(h1)

    -- Creep T2 native kill must give 4 XP.
    local xp_t2_before = total_hero_xp(h1)
    local c2 = spawn_test_creep(2, 1, h1)
    native_attack(h1, c2)
    h1 = units.get(h1.id)
    local t2_gained = total_hero_xp(h1) - xp_t2_before
    assert(t2_gained == 4, "Control variant T2 creep kill must grant 4 XP; got " .. t2_gained)

    -- Creep T1 delayed Burn kill must give 4 XP.
    local xp_t1_before = total_hero_xp(h1)
    local c1 = spawn_test_creep(1, 1, h1)
    c1.variables.cp_burn_turns = 1
    c1.variables.cp_burn_damage = 4
    c1.variables.cp_burn_source = h1.id
    hero_combat.burn_turn(8)
    h1 = units.get(h1.id)
    local t1_gained = total_hero_xp(h1) - xp_t1_before
    assert(t1_gained == 4, "Control variant T1 Burn creep kill must grant 4 XP; got " .. t1_gained)

    -- Hero bounty with 1 assist uses the live pool (killer 30g, assist 40% = 12g, assist count +1).
    h2.variables.cp_hero_rank = 5
    h2.hitpoints = 1
    place_adjacent(h2, h1)
    wml.variables["cp_scoreboard.hits_2"] = nil
    scoreboard.damage(h3, h2, 5)
    local g1, g3, a3 = wesnoth.sides[1].gold, wesnoth.sides[3].gold, scoreboard.player_row(3).assists
    native_attack(h1, h2)
    assert(wesnoth.sides[1].gold - g1 == 30, "Control variant killer bounty must stay 30g")
    assert(wesnoth.sides[3].gold - g3 == 12, "Control variant assist gold must be 12g; got " .. (wesnoth.sides[3].gold - g3))
    assert(scoreboard.player_row(3).assists - a3 == 1, "Control variant assist count must still increment")
    log_pass("control_isolation_ok")
end

function actions.cp_test_economy_playtest()
    local variant = wml.variables.cp_economy_playtest_variant or "public"
    local side, turn = wesnoth.current.side, wesnoth.current.turn

    -- Record Turn 1..3 passive income on Sides 1 and 2 before any test mutations on Turn 3.
    if (side == 1 or side == 2) and turn <= 3 then
        local row = scoreboard.player_row(side)
        -- Every variant pays the live 1 gold per turn from turn 2.
        local expected_earned = turn - 1
        local expected_gold = 30 + expected_earned
        assert(wesnoth.sides[side].gold == expected_gold,
            variant .. " T" .. turn .. " S" .. side .. " gold=" .. wesnoth.sides[side].gold .. " expected=" .. expected_gold)
        assert(row and row.gold_earned == expected_earned,
            variant .. " T" .. turn .. " S" .. side .. " gold_earned=" .. tostring(row and row.gold_earned) .. " expected=" .. expected_earned)
        log_pass("income_t" .. turn .. "_s" .. side .. "_ok")
    end

    if turn == 3 and side == 1 and not done then
        done = true
        if variant == "main" then
            run_main_checks()
        else
            run_control_checks()
        end
        log_pass("ALL_PASSED")
    end
end
