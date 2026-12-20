-- Isolated balance experiment fixture for todo #441.
-- Loaded only by scripts/run_combat_balance_experiments.py in a temporary
-- Wesnoth profile; never referenced by public scenarios or live profiles.

local units, tag, actions = wesnoth.units, wml.tag, wesnoth.wml_actions
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local traits = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
local auras = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/combat_auras.lua")
local shop_effects = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
local stage_pick = wesnoth.require("~add-ons/wesnoth-crownstone/tests/stage_hero_pick.lua")

local mode, variant = "all", "baseline"

local function emit(section, key, fields)
    local parts = { "CP_EXP", variant, section, key }
    for _, item in ipairs(fields) do
        parts[#parts + 1] = tostring(item[1]) .. "=" .. tostring(item[2])
    end
    wesnoth.log("warn", table.concat(parts, "|"))
end

local placed, center = {}, nil
local map_backup = {}

local function free_center(radius)
    local map = wesnoth.current.map
    for x = radius + 2, map.playable_width - radius - 2 do
        for y = radius + 2, map.playable_height - radius - 2 do
            if not units.find_on_map { tag.filter_location { x = x, y = y, radius = radius } }[1] then
                return { x = x, y = y }
            end
        end
    end
    error("No free area for balance experiments")
end

local function at(...)
    local hex = { x = center.x, y = center.y }
    for _, dir in ipairs { ... } do
        local next_hex = wesnoth.map.get_direction(hex.x, hex.y, dir)
        hex = { x = next_hex.x, y = next_hex.y }
    end
    return hex
end

local function set_terrain(hex, terrain)
    local map = wesnoth.current.map
    local key = hex.x .. ":" .. hex.y
    if not map_backup[key] then map_backup[key] = { hex = hex, terrain = map[hex] } end
    map[hex] = terrain
end

local function restore_terrain()
    local map = wesnoth.current.map
    for _, entry in pairs(map_backup) do map[entry.hex] = entry.terrain end
    map_backup = {}
end

local function spawn(name, side, hex, kind)
    assert(not units.get(hex.x, hex.y), "Occupied experiment hex " .. hex.x .. "," .. hex.y)
    local unit = units.create {
        type = name:match("^CP_") and name or ("CP_Hero_" .. name),
        side = side,
        random_traits = false,
    }
    if kind == "creep" then
        unit.variables.cp_lane = "north"
        auras.attach(unit)
    elseif kind ~= "neutral" then
        unit.variables.cp_hero = true
        progression.initialize(unit, true)
    end
    units.to_map(unit, hex.x, hex.y)
    placed[#placed + 1] = unit
    return unit
end

local function clear()
    for _, unit in ipairs(placed) do
        if unit.valid then unit:erase() end
    end
    placed = {}
    restore_terrain()
end

local function buy(unit, id, ranks)
    unit.experience = 900
    for _ = 1, ranks do
        stage_pick(progression, unit, id)
        assert(progression.purchase(unit, id), "Cannot purchase " .. id .. " on " .. unit.type)
    end
    unit.experience = 0
end

local function equip(unit, ...)
    local slots = {}
    for i, id in ipairs { ... } do
        slots["slot" .. i] = "cp254-" .. id
    end
    unit.variables.cp_shop_inventory = slots
    shop_effects.refresh(unit)
end

local function object(unit, id, effects)
    local cfg = { id = id }
    for _, effect in ipairs(effects) do cfg[#cfg + 1] = effect end
    unit:add_modification("object", cfg)
end

local function force(unit, hit)
    local change = { id = "cp_exp_force" }
    change[hit and "add" or "sub"] = 100
    object(unit, "cp_exp_force", {
        tag.effect { apply_to = "attack", tag.set_specials { mode = "append", tag.chance_to_hit(change) } },
    })
end

local function unforce(unit)
    unit:remove_modifications { id = "cp_exp_force" }
end

local function forecast(a, d)
    local as, ds, aw, dw = wesnoth.simulate_combat(a, 1, d)
    local has_reply = dw and dw.num_blows and dw.num_blows > 0
    return {
        a_dmg = aw.damage,
        a_cth = aw.chance_to_hit,
        a_blows = aw.num_blows,
        a_slows = aw.slows and 1 or 0,
        d_dmg = has_reply and dw.damage or 0,
        d_cth = has_reply and dw.chance_to_hit or 0,
        d_blows = has_reply and dw.num_blows or 0,
        a_avg_hp = string.format("%.2f", as.average_hp),
        d_avg_hp = string.format("%.2f", ds.average_hp),
        a_die_pct = string.format("%.2f", (as.hp_chance[0] or 0) * 100),
        d_die_pct = string.format("%.2f", (ds.hp_chance[0] or 0) * 100),
    }
end

local strike_log
local function install_strike_logger()
    for index, name in ipairs { "attacker_hits", "defender_hits" } do
        wesnoth.game_events.add {
            id = "cp_exp_" .. name,
            name = name,
            first_time_only = false,
            action = function()
                if not strike_log then return end
                local list = index == 1 and strike_log.attacker or strike_log.defender
                list[#list + 1] = tonumber(wml.variables.damage_inflicted) or 0
            end,
        }
    end
end

local function do_attack(a, d, defender_weapon)
    strike_log = { attacker = {}, defender = {} }
    a.attacks_left = 1
    local def_w = defender_weapon
    if def_w == nil then
        if d.attacks[1] and a.attacks[1] and d.attacks[1].range == a.attacks[1].range then
            def_w = 0
        else
            def_w = -1
        end
    end
    wesnoth.sync.invoke_command("attack", {
        weapon = 0,
        defender_weapon = def_w,
        tag.source { x = a.x, y = a.y },
        tag.destination { x = d.x, y = d.y },
    })
    local result = strike_log
    strike_log = nil
    return result
end

local function sum_list(list)
    local total = 0
    for _, v in ipairs(list) do total = total + v end
    return total
end

local function join_list(list)
    local parts = {}
    for _, v in ipairs(list) do parts[#parts + 1] = tostring(v) end
    return table.concat(parts, ",")
end

-- Neutralize real scenario heroes/creeps so they do not interfere with fixtures.
local function freeze_map_units(except_ids)
    for _, u in ipairs(units.find_on_map {}) do
        if not except_ids[u.id] then
            u.moves = 0
            u.attacks_left = 0
        end
    end
end

-- ============================================================================
-- INVARIANTS: Javelin Fan on all offensive hits & Chain Arrow revisits
-- ============================================================================
local function run_invariants()
    -- 1) Javelin Fan on all offensive hits (Quiver 4 + Twinfang = 5 throws)
    local jav = spawn("Javelineer", 1, at())
    buy(jav, "javelin_quiver", 4)
    buy(jav, "javelin_fan", 4)
    equip(jav, "twinfang-blade")
    local front = spawn("Vanguard", 2, at("s"))
    local left_flank = spawn("Vanguard", 2, at("se"))
    local right_flank = spawn("Vanguard", 2, at("sw"))
    force(jav, true)
    force(front, false)
    jav.hitpoints, front.hitpoints, left_flank.hitpoints, right_flank.hitpoints = 400, 400, 400, 400
    local res = do_attack(jav, front)
    local left_dmg = 400 - left_flank.hitpoints
    local right_dmg = 400 - right_flank.hitpoints
    local primary_dmg = sum_list(res.attacker)
    assert(#res.attacker == 5, "Expected 5 javelin throws, got " .. #res.attacker)
    assert(left_dmg == primary_dmg and right_dmg == primary_dmg,
        string.format("Expected %d flank damage (5 throws), got L=%d R=%d", primary_dmg, left_dmg, right_dmg))
    emit("invariant", "javelin_fan_all_hits", {
        { "throws", #res.attacker },
        { "primary_dmg", sum_list(res.attacker) },
        { "left_flank_dmg", left_dmg },
        { "right_flank_dmg", right_dmg },
    })
    clear()

    -- 2) Chain Arrow revisits at Rank 2 and Rank 5 (Tenfold Volley)
    for _, ca_rank in ipairs { 2, 5 } do
        local archer = spawn("Archer", 1, at())
        buy(archer, "chain_arrow", ca_rank)
        local t1 = spawn("Vanguard", 2, at("s"))
        local t2 = spawn("Vanguard", 2, at("se"))
        force(archer, true)
        force(t1, false)
        archer.hitpoints, t1.hitpoints, t2.hitpoints = 400, 400, 400
        local r = do_attack(archer, t1)
        local t1_total = 400 - t1.hitpoints
        local t2_total = 400 - t2.hitpoints
        local primary = sum_list(r.attacker)
        local t1_revisit = t1_total - primary
        assert(t1_revisit > 0, "Chain Arrow rank " .. ca_rank .. " did not revisit primary target")
        emit("invariant", "chain_arrow_r" .. ca_rank, {
            { "strikes", #r.attacker },
            { "primary_direct", primary },
            { "t1_revisit_dmg", t1_revisit },
            { "t2_bounce_dmg", t2_total },
        })
        clear()
    end
end

-- ============================================================================
-- EXPERIMENT 2: Ember Brand (fire-resisted tick vs baseline)
-- ============================================================================
local function run_ember_brand()
    -- 2A) Exact burn tick damage across fire resistance profiles and ranks 1..4
    local profiles = {
        { label = "shieldbearer_m25", hero = "Shieldbearer" },
        { label = "frostcaller_m25", hero = "Frostcaller" },
        { label = "archer_0", hero = "Archer" },
        { label = "archer_spellguard_p15", hero = "Archer", item = "spellguard-shield" },
        { label = "archer_beacon4_p20", hero = "Archer", ally_beacon = true },
        { label = "pyromancer_p25", hero = "Pyromancer" },
        { label = "pyromancer_ss4_p45", hero = "Pyromancer", spellshield = 4 },
    }
    for _, prof in ipairs(profiles) do
        local pyro = spawn("Pyromancer", 1, at())
        local target = spawn(prof.hero, 2, at("s"))
        if prof.item then equip(target, prof.item) end
        if prof.spellshield then buy(target, "spellshield", prof.spellshield) end
        if prof.ally_beacon then
            local lk = spawn("Lightkeeper", 2, at("se"))
            buy(lk, "beacon", 4)
        end
        force(pyro, true)
        force(target, false)
        local fire_res_def = target:resistance_against("fire", false)
        local fire_res_att = target:resistance_against("fire", true)
        for rank = 1, 4 do
            buy(pyro, "ember_brand", 1)
            combat.clear_burn(target)
            pyro.hitpoints, target.hitpoints = 400, 400
            do_attack(pyro, target)
            local turns_set = target.variables.cp_burn_turns or 0
            local raw_dmg = target.variables.cp_burn_damage or 0
            local tick_list = {}
            for _ = 1, 2 do
                local before = target.hitpoints
                combat.burn_turn(target.side)
                tick_list[#tick_list + 1] = before - target.hitpoints
            end
            emit("ember_brand", prof.label .. "_r" .. rank, {
                { "fire_res_def", fire_res_def },
                { "fire_res_att", fire_res_att },
                { "brand_turns", turns_set },
                { "raw_tick", raw_dmg },
                { "tick1", tick_list[1] },
                { "tick2", tick_list[2] },
                { "total_burn", tick_list[1] + tick_list[2] },
            })
        end
        clear()
    end

    -- 2B) Typical ranged retaliation exchanges (Pyromancer R4 Ember Brand + R4 Backdraft)
    local attackers = {
        { label = "archer_base", hero = "Archer" },
        { label = "javelineer_base", hero = "Javelineer" },
        { label = "javelineer_q2", hero = "Javelineer", quiver = 2 },
        { label = "frostcaller_base", hero = "Frostcaller" },
        { label = "lightkeeper_base", hero = "Lightkeeper" },
        { label = "pyromancer_mirror", hero = "Pyromancer" },
        { label = "pyromancer_ss4", hero = "Pyromancer", spellshield = 4 },
    }
    local tod = wesnoth.schedule.get_time_of_day(center).id
    for _, spec in ipairs(attackers) do
        local a = spawn(spec.hero, 1, at())
        local pyro = spawn("Pyromancer", 2, at("s"))
        set_terrain(at(), "Gg")
        set_terrain(at("s"), "Gg")
        if spec.quiver then buy(a, "javelin_quiver", spec.quiver) end
        if spec.spellshield then buy(a, "spellshield", spec.spellshield) end
        buy(pyro, "ember_brand", 4)
        buy(pyro, "backdraft", 4)
        local fc = forecast(a, pyro)
        local a_max_hp = a.max_hitpoints
        local p_max_hp = pyro.max_hitpoints
        -- Forced-hit measurement of exact single-retaliation spike + full exchange
        force(a, true)
        force(pyro, true)
        a.hitpoints, pyro.hitpoints = 400, 400
        local r = do_attack(a, pyro)
        local immediate_retal_loss = 400 - a.hitpoints
        local native_retal = sum_list(r.defender)
        local backdraft_dmg = immediate_retal_loss - native_retal
        local b1_before = a.hitpoints
        combat.burn_turn(a.side)
        local burn1 = b1_before - a.hitpoints
        local b2_before = a.hitpoints
        combat.burn_turn(a.side)
        local burn2 = b2_before - a.hitpoints
        -- Also measure exact 1-hit retaliation (1 native hit + backdraft + 2 burn ticks)
        local one_hit_retal = (r.defender[1] or 0) + backdraft_dmg + burn1 + burn2
        emit("ember_retal", spec.label .. "_" .. tod, {
            { "tod", tod },
            { "a_hp", a_max_hp },
            { "p_hp", p_max_hp },
            { "a_fire_res", a:resistance_against("fire", true) },
            { "a_dmg", fc.a_dmg },
            { "a_blows", fc.a_blows },
            { "a_cth", fc.a_cth },
            { "p_retal_dmg", fc.d_dmg },
            { "p_retal_blows", fc.d_blows },
            { "p_retal_cth", fc.d_cth },
            { "backdraft", backdraft_dmg },
            { "burn1", burn1 },
            { "burn2", burn2 },
            { "one_hit_spike", one_hit_retal },
            { "full_retal_plus_burn", immediate_retal_loss + burn1 + burn2 },
        })
        clear()
    end
end

-- ============================================================================
-- EXPERIMENT 3: Heavy Footing (first-hit % vs flat -1/-2/-3/-4 per physical hit)
-- ============================================================================
local function run_heavy_footing()
    local cases = {
        { label = "rider_base_11x2", hero = "Rider" },
        { label = "rider_lance4_22x2", hero = "Rider", skill = { "lance_charge", 4 } },
        { label = "shieldbearer_10x2", hero = "Shieldbearer" },
        { label = "vanguard_8x3", hero = "Vanguard" },
        { label = "archer_8x3", hero = "Archer" },
        { label = "duelist_base_6x4", hero = "Duelist" },
        { label = "duelist_flurry4_8x6", hero = "Duelist", skill = { "flurry", 4 } },
        { label = "duelist_late_13x7", hero = "Duelist", skill = { "flurry", 4 }, items = { "twinfang-blade", "crownbreaker" } },
        { label = "creep_ne0_2x2", hero = "CP_NE_Creep_0", kind = "creep" },
        { label = "pyro_fire_8x3", hero = "Pyromancer" },
        { label = "frost_cold_11x2", hero = "Frostcaller" },
        { label = "light_arcane_7x3", hero = "Lightkeeper" },
    }
    for _, spec in ipairs(cases) do
        for hf_rank = 0, 4 do
            local a = spawn(spec.hero, 1, at(), spec.kind)
            local sb = spawn("Shieldbearer", 2, at("s"))
            set_terrain(at(), "Gg")
            set_terrain(at("s"), "Gg")
            if spec.skill then buy(a, spec.skill[1], spec.skill[2]) end
            if spec.items then equip(a, table.unpack(spec.items)) end
            if hf_rank > 0 then buy(sb, "heavy_footing", hf_rank) end
            local fc = forecast(a, sb)
            force(a, true)
            force(sb, true)
            a.hitpoints, sb.hitpoints = 400, 400
            local r = do_attack(a, sb)
            emit("heavy_footing", spec.label .. "_hf" .. hf_rank, {
                { "type", a.attacks[1].type },
                { "fc_a_dmg", fc.a_dmg },
                { "fc_a_blows", fc.a_blows },
                { "strikes", join_list(r.attacker) },
                { "total_dmg", sum_list(r.attacker) },
                { "sb_retal", join_list(r.defender) },
            })
            clear()
        end
    end

    -- Control check: Shieldbearer's own offense is not modified by its own Heavy Footing
    local sb_att = spawn("Shieldbearer", 1, at())
    local target = spawn("Vanguard", 2, at("s"))
    buy(sb_att, "heavy_footing", 4)
    local fc = forecast(sb_att, target)
    force(sb_att, true)
    force(target, false)
    sb_att.hitpoints, target.hitpoints = 400, 400
    local r = do_attack(sb_att, target)
    emit("heavy_footing", "sb_offense_control_hf4", {
        { "fc_a_dmg", fc.a_dmg },
        { "strikes", join_list(r.attacker) },
        { "total_dmg", sum_list(r.attacker) },
    })
    clear()
end

-- ============================================================================
-- EXPERIMENT 4: Duelist (Evasion 70% vs 80%, Base Saber 4 vs 3 vs 2 strikes)
-- ============================================================================
local function run_duelist()
    local function setup_unit(spec, side, hex)
        local u = spawn(spec.hero, side, hex)
        for _, sk in ipairs(spec.skills or {}) do buy(u, sk[1], sk[2]) end
        if spec.items then equip(u, table.unpack(spec.items)) end
        u.hitpoints = u.max_hitpoints
        return u
    end

    -- 4A) Early (Rank 0, no items and with Turn-1 Blade 24g) on flat Gg
    local early_opps = {
        { label = "vanguard_r0", hero = "Vanguard" },
        { label = "shieldbearer_r0", hero = "Shieldbearer" },
        { label = "archer_r0", hero = "Archer" },
        { label = "pyromancer_r0", hero = "Pyromancer" },
    }
    for _, duel_cfg in ipairs {
        { label = "r0_naked", hero = "Duelist" },
        { label = "r0_blade", hero = "Duelist", items = { "blade" } },
    } do
        for _, opp in ipairs(early_opps) do
            -- Duelist initiates
            local d = setup_unit(duel_cfg, 1, at())
            local o = setup_unit(opp, 2, at("s"))
            set_terrain(at(), "Gg")
            set_terrain(at("s"), "Gg")
            local fc_off = forecast(d, o)
            emit("duelist_early", duel_cfg.label .. "_att_" .. opp.label, {
                { "a_dmg", fc_off.a_dmg }, { "a_blows", fc_off.a_blows }, { "a_cth", fc_off.a_cth },
                { "d_dmg", fc_off.d_dmg }, { "d_blows", fc_off.d_blows }, { "d_cth", fc_off.d_cth },
                { "a_avg_hp", fc_off.a_avg_hp }, { "d_avg_hp", fc_off.d_avg_hp },
                { "d_die_pct", fc_off.d_die_pct }, { "a_die_pct", fc_off.a_die_pct },
            })
            clear()
            -- Opponent initiates
            o = setup_unit(opp, 1, at())
            d = setup_unit(duel_cfg, 2, at("s"))
            set_terrain(at(), "Gg")
            set_terrain(at("s"), "Gg")
            local fc_def = forecast(o, d)
            emit("duelist_early", opp.label .. "_att_" .. duel_cfg.label, {
                { "a_dmg", fc_def.a_dmg }, { "a_blows", fc_def.a_blows }, { "a_cth", fc_def.a_cth },
                { "d_dmg", fc_def.d_dmg }, { "d_blows", fc_def.d_blows }, { "d_cth", fc_def.d_cth },
                { "a_avg_hp", fc_def.a_avg_hp }, { "d_avg_hp", fc_def.d_avg_hp },
                { "d_die_pct", fc_def.d_die_pct }, { "a_die_pct", fc_def.a_die_pct },
            })
            clear()
        end
    end

    -- 4B) Evasion rank curve (R0..R4) on flat Gg and forest Gg^Fet against normal melee and Aimed Shot 4
    for ev_rank = 0, 4 do
        for _, terrain in ipairs { { "flat", "Gg" }, { "forest", "Gg^Fet" } } do
            local d = spawn("Duelist", 2, at("s"))
            if ev_rank > 0 then buy(d, "evasion", ev_rank) end
            set_terrain(at(), "Gg")
            set_terrain(at("s"), terrain[2])
            local van = spawn("Vanguard", 1, at())
            local fc_van = forecast(van, d)
            van:erase()
            local arc = spawn("Archer", 1, at())
            buy(arc, "aimed_shot", 4)
            local fc_arc = forecast(arc, d)
            emit("duelist_evasion_curve", terrain[1] .. "_ev" .. ev_rank, {
                { "van_cth", fc_van.a_cth },
                { "arc_aim4_cth", fc_arc.a_cth },
                { "duelist_def", 100 - d:defense_on(at("s")) },
            })
            clear()
        end
    end

    -- 4C) Mid (Rank 6) and Late (Rank 11+) matchups, offense and defense
    local duel_builds = {
        { label = "mid_ev4_fl2", hero = "Duelist", skills = { { "evasion", 4 }, { "flurry", 2 } }, items = { "blade" } },
        { label = "mid_fl4_ev2", hero = "Duelist", skills = { { "flurry", 4 }, { "evasion", 2 } }, items = { "blade" } },
        { label = "late_full", hero = "Duelist", skills = { { "flurry", 4 }, { "evasion", 4 }, { "critical_strike", 5 } }, items = { "twinfang-blade", "crownbreaker" } },
    }
    local late_opps = {
        { label = "vanguard_tank", hero = "Vanguard", skills = { { "anchor_stance", 4 }, { "hold_ground", 4 }, { "iron_constitution", 4 } }, items = { "bastion-shield" } },
        { label = "shieldbearer_tank", hero = "Shieldbearer", skills = { { "heavy_footing", 4 }, { "shield_lock", 4 } }, items = { "bastion-shield" } },
        { label = "archer_aim4", hero = "Archer", skills = { { "aimed_shot", 4 }, { "steady_aim", 4 } }, items = { "crownbreaker" } },
        { label = "rider_lance4", hero = "Rider", skills = { { "lance_charge", 4 } }, items = { "twinfang-blade", "crownbreaker" } },
    }
    for _, db in ipairs(duel_builds) do
        for _, opp in ipairs(late_opps) do
            -- Duelist initiates
            local d = setup_unit(db, 1, at())
            local o = setup_unit(opp, 2, at("s"))
            set_terrain(at(), "Gg")
            set_terrain(at("s"), "Gg")
            local fc_off = forecast(d, o)
            emit("duelist_matchup", db.label .. "_att_" .. opp.label, {
                { "a_hp", d.max_hitpoints }, { "d_hp", o.max_hitpoints },
                { "a_dmg", fc_off.a_dmg }, { "a_blows", fc_off.a_blows }, { "a_cth", fc_off.a_cth },
                { "d_dmg", fc_off.d_dmg }, { "d_blows", fc_off.d_blows }, { "d_cth", fc_off.d_cth },
                { "a_avg_hp", fc_off.a_avg_hp }, { "d_avg_hp", fc_off.d_avg_hp },
                { "d_die_pct", fc_off.d_die_pct }, { "a_die_pct", fc_off.a_die_pct },
                { "crit_off", combat.critical_chance(d, true) },
            })
            clear()
            -- Opponent initiates
            o = setup_unit(opp, 1, at())
            d = setup_unit(db, 2, at("s"))
            set_terrain(at(), "Gg")
            set_terrain(at("s"), "Gg")
            local fc_def = forecast(o, d)
            emit("duelist_matchup", opp.label .. "_att_" .. db.label, {
                { "a_hp", o.max_hitpoints }, { "d_hp", d.max_hitpoints },
                { "a_dmg", fc_def.a_dmg }, { "a_blows", fc_def.a_blows }, { "a_cth", fc_def.a_cth },
                { "d_dmg", fc_def.d_dmg }, { "d_blows", fc_def.d_blows }, { "d_cth", fc_def.d_cth },
                { "a_avg_hp", fc_def.a_avg_hp }, { "d_avg_hp", fc_def.d_avg_hp },
                { "d_die_pct", fc_def.d_die_pct }, { "a_die_pct", fc_def.a_die_pct },
                { "crit_def", combat.critical_chance(d, false) },
            })
            clear()
        end
    end
end

-- ============================================================================
-- EXPERIMENT 1: Multi-turn Control Paths (Slow, Pin, Daze) across Turns 2..6
-- ============================================================================
local ctrl_ids = {}

local function ctrl_u(id)
    return assert(units.get(id), "Missing control fixture unit: " .. id)
end

local function setup_control_fixtures()
    local function mk(id, hero, side, hex, item)
        local u = units.create { type = "CP_Hero_" .. hero, id = id, side = side, random_traits = false }
        u.variables.cp_hero = true
        progression.initialize(u, true)
        units.to_map(u, hex.x, hex.y)
        set_terrain(hex, "Gg")
        if item then equip(u, item) end
        force(u, true)
        u.hitpoints = 400
        ctrl_ids[#ctrl_ids + 1] = id
        return u
    end
    -- Slow 1v1: exp_slow_att (Vanguard + Frostbite) vs exp_slow_def (Vanguard)
    mk("exp_slow_att", "Vanguard", 1, at(), "frostbite-bow")
    mk("exp_slow_def", "Vanguard", 2, at("s"))
    set_terrain(at("s", "s"), "Gg")

    -- Pin 1v1: exp_pin_att (Vanguard + Snare Staff) vs exp_pin_def (Rider 8 MP)
    mk("exp_pin_att", "Vanguard", 1, at("ne", "ne"), "snare-staff")
    mk("exp_pin_def", "Rider", 2, at("ne", "ne", "s"))

    -- Pin target-switch: exp_pinsw_att vs target A (even turns) and target B (odd turns)
    mk("exp_pinsw_att", "Vanguard", 1, at("nw", "nw"), "snare-staff")
    mk("exp_pinsw_a", "Rider", 2, at("nw", "nw", "s"))
    mk("exp_pinsw_b", "Rider", 2, at("nw", "nw", "n"))

    -- Pin 2v2 focus-fire: exp_pin2_a (side 1) + exp_pin2_b (side 3) vs exp_pin2_t (side 2)
    mk("exp_pin2_a", "Vanguard", 1, at("se", "se", "se"), "snare-staff")
    mk("exp_pin2_b", "Vanguard", 3, at("se", "se", "se", "ne"), "snare-staff")
    mk("exp_pin2_t", "Rider", 2, at("se", "se", "se", "se"))

    -- Pin cleanse: exp_pinc_att vs exp_pinc_def adjacent to exp_pinc_healer (Frost Mend 4)
    mk("exp_pinc_att", "Vanguard", 1, at("sw", "sw", "sw"), "snare-staff")
    mk("exp_pinc_def", "Rider", 2, at("sw", "sw", "sw", "s"))
    local healer = mk("exp_pinc_healer", "Frostcaller", 2, at("sw", "sw", "sw", "s", "s"))
    buy(healer, "frost_mend", 4)

    -- Daze 1v1 (unchanged): exp_daze_att (Vanguard + Breaker Blade) vs exp_daze_def (Vanguard)
    mk("exp_daze_att", "Vanguard", 1, at("n", "n", "n"), "breaker-blade")
    mk("exp_daze_def", "Vanguard", 2, at("n", "n", "n", "s"))
end

local function control_turn_step(side, turn)
    if turn < 2 or turn > 6 then return end
    if side == 1 then
        if turn == 2 then setup_control_fixtures() end
        for _, id in ipairs(ctrl_ids) do
            local u = units.get(id)
            if u and u.valid then u.hitpoints = 400 end
        end

        -- 1A: Slow 1v1
        local sa, sd = ctrl_u("exp_slow_att"), ctrl_u("exp_slow_def")
        local fc_s = forecast(sa, sd)
        local r_s = do_attack(sa, sd)
        emit("ctrl_slow_1v1", "t" .. turn .. "_s1", {
            { "fc_slows", fc_s.a_slows },
            { "def_slowed", sd.status.slowed and 1 or 0 },
            { "def_slow_turn", sd.variables.cp_shop_slow_turn or 0 },
            { "def_slow_imm", sd.variables.cp_shop_slow_immune or 0 },
            { "att_dmg", sum_list(r_s.attacker) },
            { "retal_dmg", sum_list(r_s.defender) },
        })

        -- 1B-i: Pin 1v1
        local pa, pd = ctrl_u("exp_pin_att"), ctrl_u("exp_pin_def")
        do_attack(pa, pd)
        emit("ctrl_pin_1v1", "t" .. turn .. "_s1", {
            { "def_pin_turn", pd.variables.cp_shop_pin_turn or 0 },
            { "def_pin_imm", pd.variables.cp_shop_pin_immune or 0 },
            { "att_pin_cd", pa.variables.cp_shop_pin_cooldown or 0 },
        })

        -- 1B-ii: Pin target-switch (A on even turns, B on odd turns)
        local swa = ctrl_u("exp_pinsw_att")
        local swt = (turn % 2 == 0) and ctrl_u("exp_pinsw_a") or ctrl_u("exp_pinsw_b")
        local sw_label = (turn % 2 == 0) and "A" or "B"
        do_attack(swa, swt)
        emit("ctrl_pin_switch", "t" .. turn .. "_s1_" .. sw_label, {
            { "target", sw_label },
            { "def_pin_turn", swt.variables.cp_shop_pin_turn or 0 },
            { "att_pin_cd", swa.variables.cp_shop_pin_cooldown or 0 },
        })

        -- 1B-iii: Pin 2v2 focus-fire (Side 1 attacks on turn 2, 4, 6; Side 3 attacks on turn 3, 5)
        if turn % 2 == 0 then
            local p2a, p2t = ctrl_u("exp_pin2_a"), ctrl_u("exp_pin2_t")
            do_attack(p2a, p2t)
            emit("ctrl_pin_2v2", "t" .. turn .. "_s1", {
                { "attacker", "allyA" },
                { "def_pin_turn", p2t.variables.cp_shop_pin_turn or 0 },
                { "def_pin_imm", p2t.variables.cp_shop_pin_immune or 0 },
                { "att_pin_cd", p2a.variables.cp_shop_pin_cooldown or 0 },
            })
        end

        -- 1B-iv: Pin cleanse (Side 1 attacks every turn; healer cleanses on turn 2 refresh)
        local pca, pcd = ctrl_u("exp_pinc_att"), ctrl_u("exp_pinc_def")
        do_attack(pca, pcd)
        emit("ctrl_pin_cleanse", "t" .. turn .. "_s1", {
            { "def_pin_turn", pcd.variables.cp_shop_pin_turn or 0 },
            { "def_pin_imm", pcd.variables.cp_shop_pin_immune or 0 },
            { "att_pin_cd", pca.variables.cp_shop_pin_cooldown or 0 },
        })

        -- 1C: Daze 1v1 (unchanged)
        local da, dd = ctrl_u("exp_daze_att"), ctrl_u("exp_daze_def")
        local r_d = do_attack(da, dd)
        emit("ctrl_daze_1v1", "t" .. turn .. "_s1", {
            { "def_daze_turn", dd.variables.cp_shop_daze_turn or 0 },
            { "att_dmg", sum_list(r_d.attacker) },
            { "retal_dmg", sum_list(r_d.defender) },
        })

        freeze_map_units({})
    elseif side == 2 then
        -- Measure defender's state at start of Side 2's turn (after turn refresh!)
        local sa, sd = ctrl_u("exp_slow_att"), ctrl_u("exp_slow_def")
        local step_hex = wesnoth.map.get_direction(sd.x, sd.y, "s")
        local _, move_cost = wesnoth.paths.find_path(sd, step_hex, { ignore_units = true })
        local s2_off = do_attack(sd, sa)
        emit("ctrl_slow_1v1", "t" .. turn .. "_s2", {
            { "def_slowed", sd.status.slowed and 1 or 0 },
            { "flat_move_cost", move_cost },
            { "def_off_dmg", sum_list(s2_off.attacker) },
        })

        local pd = ctrl_u("exp_pin_def")
        emit("ctrl_pin_1v1", "t" .. turn .. "_s2", {
            { "moves", pd.moves },
            { "max_moves", pd.max_moves },
            { "pinned", pd.moves == 1 and 1 or 0 },
        })

        local swa_t, swb_t = ctrl_u("exp_pinsw_a"), ctrl_u("exp_pinsw_b")
        emit("ctrl_pin_switch", "t" .. turn .. "_s2", {
            { "a_moves", swa_t.moves },
            { "b_moves", swb_t.moves },
        })

        local p2t = ctrl_u("exp_pin2_t")
        emit("ctrl_pin_2v2", "t" .. turn .. "_s2", {
            { "moves", p2t.moves },
            { "pinned", p2t.moves == 1 and 1 or 0 },
        })

        local pcd = ctrl_u("exp_pinc_def")
        emit("ctrl_pin_cleanse", "t" .. turn .. "_s2", {
            { "moves", pcd.moves },
            { "pinned", pcd.moves == 1 and 1 or 0 },
            { "def_pin_imm", pcd.variables.cp_shop_pin_immune or 0 },
        })
        local healer = units.get("exp_pinc_healer")
        if turn == 2 and healer and healer.valid then healer:erase() end

        local dd = ctrl_u("exp_daze_def")
        emit("ctrl_daze_1v1", "t" .. turn .. "_s2", {
            { "attacks_left", dd.attacks_left },
            { "dazed", dd.attacks_left == 0 and 1 or 0 },
        })

        freeze_map_units({})
    elseif side == 3 then
        -- Side 3 acts AFTER Side 2 on the same turn. Attacking on turns 2 and 4
        -- hits Side 2 immediately after Side 2's Turn 2/4 Pin expires (while
        -- baseline target immunity is active for Turn 3/5).
        if turn == 2 or turn == 4 then
            for _, id in ipairs(ctrl_ids) do
                local u = units.get(id)
                if u and u.valid then u.hitpoints = 400 end
            end
            local p2b, p2t = ctrl_u("exp_pin2_b"), ctrl_u("exp_pin2_t")
            do_attack(p2b, p2t)
            emit("ctrl_pin_2v2", "t" .. turn .. "_s3", {
                { "attacker", "allyB" },
                { "def_pin_turn", p2t.variables.cp_shop_pin_turn or 0 },
                { "def_pin_imm", p2t.variables.cp_shop_pin_immune or 0 },
                { "att_pin_cd", p2b.variables.cp_shop_pin_cooldown or 0 },
            })
        end
        freeze_map_units({})
    end
end

-- ============================================================================
-- Ember Brand timing test across real turns (initiation vs retaliation)
-- ============================================================================
local timing_state = {}
local function ember_timing_step(side, turn)
    if mode ~= "ember" and mode ~= "all" then return end
    if side == 1 and turn == 2 then
        -- Pair A: Pyromancer (Side 1) initiates against Archer (Side 2)
        local p1 = units.create { type = "CP_Hero_Pyromancer", id = "exp_eb_p1", side = 1, random_traits = false }
        local a2 = units.create { type = "CP_Hero_Archer", id = "exp_eb_a2", side = 2, random_traits = false }
        -- Pair B: Archer (Side 1) initiates against Pyromancer (Side 2) -> retaliation brand
        local a1 = units.create { type = "CP_Hero_Archer", id = "exp_eb_a1", side = 1, random_traits = false }
        local p2 = units.create { type = "CP_Hero_Pyromancer", id = "exp_eb_p2", side = 2, random_traits = false }
        for _, u in ipairs { p1, a2, a1, p2 } do
            u.variables.cp_hero = true
            progression.initialize(u, true)
        end
        buy(p1, "ember_brand", 4)
        buy(p2, "ember_brand", 4)
        units.to_map(p1, at("n", "n").x, at("n", "n").y)
        units.to_map(a2, at("n", "n", "s").x, at("n", "n", "s").y)
        units.to_map(a1, at("nw", "nw").x, at("nw", "nw").y)
        units.to_map(p2, at("nw", "nw", "s").x, at("nw", "nw", "s").y)
        for _, u in ipairs { p1, a2, a1, p2 } do
            force(u, true)
            u.hitpoints = 400
        end
        do_attack(p1, a2)
        do_attack(a1, p2)
        timing_state = { a2_hp = a2.hitpoints, a1_hp = a1.hitpoints }
        emit("ember_timing", "t2_s1_after_combat", {
            { "init_target_burn_turns", a2.variables.cp_burn_turns or 0 },
            { "retal_target_burn_turns", a1.variables.cp_burn_turns or 0 },
        })
        freeze_map_units({})
    elseif turn >= 2 and turn <= 4 then
        local a2, a1 = units.get("exp_eb_a2"), units.get("exp_eb_a1")
        if side == 2 and a2 and a2.valid then
            local delta = timing_state.a2_hp - a2.hitpoints
            timing_state.a2_hp = a2.hitpoints
            emit("ember_timing", "t" .. turn .. "_s2_init_target", {
                { "hp_lost", delta },
                { "burn_turns_left", a2.variables.cp_burn_turns or 0 },
            })
        elseif side == 1 and turn >= 3 and a1 and a1.valid then
            local delta = timing_state.a1_hp - a1.hitpoints
            timing_state.a1_hp = a1.hitpoints
            emit("ember_timing", "t" .. turn .. "_s1_retal_target", {
                { "hp_lost", delta },
                { "burn_turns_left", a1.variables.cp_burn_turns or 0 },
            })
        end
        freeze_map_units({})
    end
end

local installed = false
function actions.cp_exp_refresh()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if not installed then
        installed = true
        mode = wml.variables.cp_exp_mode or "all"
        variant = wml.variables.cp_exp_variant or "baseline"
        install_strike_logger()
        center = free_center(6)
    end

    if mode == "control" or mode == "all" then
        control_turn_step(side, turn)
    end
    if mode == "ember" or mode == "all" then
        ember_timing_step(side, turn)
    end

    -- Turn 2 (Morning) and Turn 5 (First Watch) Frostcaller/Lightkeeper ToD checks for Ember Brand
    if side == 1 and (turn == 2 or turn == 5) and (mode == "ember" or mode == "all") then
        local tod = wesnoth.schedule.get_time_of_day(center).id
        for _, hero in ipairs { "Frostcaller", "Lightkeeper" } do
            local a = spawn(hero, 1, at("ne", "ne", "ne"))
            local pyro = spawn("Pyromancer", 2, at("ne", "ne", "ne", "s"))
            set_terrain(at("ne", "ne", "ne"), "Gg")
            set_terrain(at("ne", "ne", "ne", "s"), "Gg")
            buy(pyro, "ember_brand", 4)
            buy(pyro, "backdraft", 4)
            local fc = forecast(a, pyro)
            emit("ember_tod", hero .. "_" .. tod, {
                { "tod", tod },
                { "a_dmg", fc.a_dmg }, { "a_blows", fc.a_blows },
                { "p_retal_dmg", fc.d_dmg }, { "p_retal_blows", fc.d_blows },
            })
            clear()
        end
    end

    -- Turn 4 (Dusk = Neutral ToD, 0% alignment bonus) -> run all single-combat suites
    if side == 1 and turn == 4 then
        -- Temporarily clear control fixtures only if running single-combat in isolated mode
        if mode == "invariants" or mode == "all" then run_invariants() end
        if mode == "ember" then run_ember_brand() end
        if mode == "heavy_footing" then run_heavy_footing() end
        if mode == "duelist" then run_duelist() end
    end

    if side == 1 and turn == 7 then
        wesnoth.log("warn", "CP_EXP_DONE|" .. variant .. "|" .. mode)
    end
end
