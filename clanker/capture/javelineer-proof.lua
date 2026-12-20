-- Only loaded by the temporary Javelineer proof profile.
local actions, units, tag = wesnoth.wml_actions, wesnoth.units, wml.tag
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local jav, target, spare, attacker, defender
local proof, control, rank, start, firing, aim, retreat
local hits, damage, forecast_checked, ready, passed = {}, {}, false, false, false

local function log(message)
    std_print("JAVELINEER " .. message)
end

local function pass()
    assert(not passed)
    passed = true
    log("PASS")
end

local function xy(unit)
    return unit.x .. "," .. unit.y
end

local function spawn(id, kind, side, hex, facing)
    local unit = units.create { id = id, type = kind, side = side, random_traits = false,
        facing = facing, upkeep = "loyal" }
    if kind:find("CP_Hero_", 1, true) then
        unit.variables.cp_hero = true
        progression.initialize(unit, true)
    end
    units.to_map(unit, hex.x, hex.y)
    unit.resting = false
    return unit
end

local function check_forecast()
    assert(not forecast_checked and xy(attacker) == xy(firing) and xy(defender) == xy(aim))
    assert(not attacker.variables.cp_capture_forced and not defender.variables.cp_capture_forced)
    local _, _, a, d = wesnoth.simulate_combat(attacker, 1, defender, 1)
    local chance = proof == "pinpoint-throw" and (control and 50 or 70) or 60
    local blows = proof == "set-javelin" and 3 or (proof == "javelin-quiver" and not control and 4 or 2)
    local dmg = proof == "set-javelin" and (control and 7 or 6)
        or (proof == "javelin-quiver" and not control and 12 or 10)
    local reply_damage = proof == "set-javelin" and 10 or 7
    local reply_blows = proof == "set-javelin" and 2 or 3
    assert(a.damage == dmg and a.num_blows == blows and a.chance_to_hit == chance
        and d.damage == reply_damage and d.num_blows == reply_blows and d.chance_to_hit == 60,
        string.format("Unexpected native forecast %d-%d %d%% / %d-%d %d%%", a.damage, a.num_blows,
            a.chance_to_hit, d.damage, d.num_blows, d.chance_to_hit))
    local from_terrain = wesnoth.current.map[firing]
    local aim_terrain = wesnoth.current.map[aim]
    assert(from_terrain == "Gg" and aim_terrain == (proof == "pinpoint-throw" and "Gg^Fds" or "Gg"))
    log(string.format("FORECAST turn=%d from=%s/%s target=%s/%s attack=%d-%d %d%% reply=%d-%d %d%%",
        wesnoth.current.turn, xy(attacker), from_terrain, xy(defender), aim_terrain,
        dmg, blows, chance, reply_damage, reply_blows, 60))
    forecast_checked = true
end

function actions.cp_javelineer_stage(cfg)
    assert(wml.variables.cp_hero_rework == true)
    proof, control = cfg.proof, cfg.take == "control"
    rank = (control and proof ~= "pinpoint-throw") and 0 or 4
    for _, unit in ipairs(units.find_on_map {}) do unit:erase() end
    for _, side in ipairs(wesnoth.sides) do side.fog, side.shroud = false, false end
    for _, hex in ipairs(wesnoth.map.find { x = 16, y = 23, radius = 11 }) do
        wesnoth.interface.remove_item(hex.x, hex.y)
    end
    actions.terrain { x = 16, y = 23, radius = 11, terrain = "Gg" }
    actions.time_area { id = "cp_undead_bank", remove = true }
    actions.time_area { id = "cp_undead_ridges", remove = true }

    firing, aim = { x = 16, y = 24 }, { x = 16, y = 25 }
    start = firing
    if proof == "kite" then
        start, retreat = { x = 16, y = 19 }, { x = 16, y = 20 }
    elseif proof == "pinpoint-throw" then
        start = { x = 16, y = 23 }
        actions.terrain { x = aim.x, y = aim.y, terrain = "Gg^Fds" }
    end
    local incoming = proof == "set-javelin"
    jav = spawn("CP_JavProof", "CP_Hero_Javelineer", incoming and 2 or 1, incoming and aim or start,
        incoming and "n" or "s")
    target = spawn("CP_JavWitness", proof == "kite" and "CP_NE_Creep_2" or "CP_Hero_Archer", incoming and 1 or 2,
        incoming and firing or aim, incoming and "s" or "n")
    attacker, defender = incoming and target or jav, incoming and jav or target
    if proof == "pinpoint-throw" and control then
        local hex = wesnoth.map.get_direction(start.x, start.y, "nw")
        spare = spawn("CP_JavSpare", "CP_NE_Creep_2", 2, hex, "se")
        assert(wesnoth.map.distance_between(start.x, start.y, spare.x, spare.y) == 1)
        assert(wesnoth.map.distance_between(firing.x, firing.y, spare.x, spare.y) > 1)
    end
    local branch = proof:gsub("-", "_")
    for _ = 1, rank do
        jav.experience = progression.cost(progression.hero_rank(jav))
        assert(progression.purchase(jav, branch))
    end
    assert(jav.hitpoints == 39 and target.hitpoints == 36 and wesnoth.sides.is_enemy(jav.side, target.side))
    assert(progression.rank(jav, branch) == rank and progression.rank(jav, "javelin_fan") == 0)
    log(string.format("BOARD %s %s R%d Fan=0 jav=%s HP=%d witness=%s HP=%d spare=%s",
        proof, cfg.take, rank, xy(jav), jav.hitpoints, xy(target), target.hitpoints, spare and xy(spare) or "none"))
end

function actions.cp_javelineer_refresh()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    -- Keep the staged heroes out of the turn-one draft, then mark leaders as
    -- soon as that side's normal refresh is past it.
    if side <= 2 then log(string.format("SIDE side=%d turn=%d", side, turn)) end
    if turn == 1 then
        for _, unit in ipairs { jav, target } do
            if unit.side == side and unit.variables.cp_hero then unit.canrecruit = true end
        end
    end
    if proof == "pinpoint-throw" and side == 1 and turn == 1 then
        wesnoth.interface.zoom(1.25, false)
        wesnoth.interface.scroll_to_hex(16, 24, false, true)
        actions.redraw {}
    end
    if side ~= 1 or ready or turn ~= (proof == "pinpoint-throw" and 2 or 1) then return end
    if proof == "pinpoint-throw" then
        assert(xy(jav) == xy(start) and (not spare or xy(spare) == "15,23"))
        assert(jav.moves == 5 and jav.attacks_left == 1 and not not jav.variables.cp_pinpoint_ready == not control)
        log(string.format("REFRESH turn=2 jav=%s moves=5 attacks=1 ready=%s spare=%s", xy(jav),
            tostring(not not jav.variables.cp_pinpoint_ready), spare and xy(spare) or "none"))
    elseif proof ~= "kite" then
        check_forecast()
    end
    local center_y = proof == "kite" and 22 or 24
    wesnoth.interface.zoom(1.25, false)
    wesnoth.interface.scroll_to_hex(16, center_y, false, true)
    actions.redraw {}
    ready = true
    log("READY")
end

function actions.cp_javelineer_move()
    if not ready or wesnoth.current.event_context.x1 ~= jav.x or wesnoth.current.event_context.y1 ~= jav.y then return end
    if proof == "pinpoint-throw" then
        assert(xy(jav) == xy(firing) and jav.attacks_left == 1 and (not spare or xy(spare) == "15,23"))
        assert(not not jav.variables.cp_pinpoint_ready == not control)
        check_forecast()
    elseif proof == "kite" and #hits == 0 then
        assert(xy(jav) == xy(firing) and jav.moves == 0 and jav.attacks_left == 1)
        log("APPROACH five grass hexes to " .. xy(jav) .. " moves=0 attacks=1")
    elseif proof == "kite" then
        assert(not control and xy(jav) == xy(retreat) and jav.moves == 0 and jav.attacks_left == 0)
        log("RETREAT four grass hexes to " .. xy(jav) .. " moves=0 attacks=0")
        pass()
    end
end

function actions.cp_javelineer_pre_attack()
    assert(proof == "kite" or proof == "set-javelin")
    local ctx = wesnoth.current.event_context
    assert(units.get(ctx.x1, ctx.y1).id == attacker.id and units.get(ctx.x2, ctx.y2).id == defender.id)
    if proof == "kite" then
        assert(jav.variables.cp_before_attack_moves == 0 and xy(jav) == xy(firing))
        assert(target.attacks[1].range == "melee")
    else
        assert(forecast_checked and attacker.attacks[1].type == "pierce" and attacker.attacks[1].range == "ranged")
    end
    -- The attack dialog is already closed. Only set hit chance, not strike
    -- count, weapon stats, resistance, order, or health.
    for _, unit in ipairs { attacker, defender } do
        unit.variables.cp_capture_forced = true
        unit:add_modification("object", { id = "cp_capture_guarantee", silent = true,
            tag.effect { apply_to = "attack", range = "ranged",
                tag.set_specials { mode = "append", tag.chance_to_hit { add = 100 } },
            },
        })
    end
    log("COMBAT stock GUI accepted; force ranged hits only")
end

function actions.cp_javelineer_hit(cfg)
    hits[#hits + 1] = cfg.role
    damage[#damage + 1] = wml.variables.damage_inflicted
    log(string.format("HIT %s damage=%d javHP=%d witnessHP=%d", hits[#hits], damage[#damage],
        jav.hitpoints, target.hitpoints))
end

function actions.cp_javelineer_end_attack()
    assert(jav.hitpoints > 0 and target.hitpoints > 0 and attacker.attacks_left == 0)
    if proof == "kite" then
        assert(table.concat(hits) == "AA" and table.concat(damage, ",") == "10,10")
        assert(target.hitpoints == 16 and jav.hitpoints == 39 and jav.moves == (control and 0 or 4))
        log(string.format("AFTER nonlethal javHP=39 witnessHP=16 moves=%d attacks=0 at=%s", jav.moves, xy(jav)))
    else
        assert(table.concat(hits) == (control and "ADADA" or "DADAA"))
        assert(table.concat(damage, ",") == (control and "7,10,7,10,7" or "10,6,10,6,6"))
        assert(target.hitpoints == 16 and jav.hitpoints == (control and 18 or 21))
        log(string.format("AFTER order=%s javHP=%d witnessHP=16 attackerAttacks=0", table.concat(hits), jav.hitpoints))
        pass()
    end
end

function actions.cp_javelineer_end_turn()
    if not ready or passed or wesnoth.current.side ~= 1 then return end
    if proof == "pinpoint-throw" or proof == "javelin-quiver" then
        assert(forecast_checked and #hits == 0 and attacker.attacks_left == 1)
        assert(xy(attacker) == xy(firing) and xy(defender) == xy(aim))
        pass()
    elseif proof == "kite" and control then
        assert(xy(jav) == xy(firing) and jav.moves == 0 and jav.attacks_left == 0)
        log("NO RETREAT still at 16,24 moves=0 attacks=0")
        pass()
    end
end
