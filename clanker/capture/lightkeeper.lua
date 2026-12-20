-- Only loaded by the temporary Lightkeeper capture scenario.
local actions, units, tag = wesnoth.wml_actions, wesnoth.units, wml.tag
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local case = wml.variables.cp_lightkeeper_capture
local blind = case == "blind4" or case == "blind5"
local rescue = case == "rescue0" or case == "rescue4"
local light, ally, enemy
local strikes = {}
local marked_hp
local done = false

local function eq(actual, expected, what)
    assert(actual == expected, string.format("%s: expected %s, got %s", what, tostring(expected), tostring(actual)))
end

local function log(fmt, ...)
    std_print("LIGHTKEEPER " .. case .. " " .. string.format(fmt, ...))
end

local function pass()
    assert(not done)
    done = true
    log("PASS")
end

local function hero(id, kind, side, x, y, facing, leader)
    local unit = units.create { type = "CP_Hero_" .. kind, id = id, name = kind, side = side, random_traits = false,
        facing = facing, canrecruit = leader, upkeep = "loyal" }
    unit.variables.cp_hero = true
    progression.initialize(unit, true)
    units.to_map(unit, x, y)
    return unit
end

local function buy(branch, rank)
    for _ = 1, rank do
        light.experience = progression.cost(progression.hero_rank(light))
        assert(progression.purchase(light, branch), "Cannot purchase " .. branch)
    end
    eq(progression.rank(light, branch), rank, branch)
    log("purchase %s R%d; hero rank %d", branch, rank, progression.hero_rank(light))
end

local function distance(a, b)
    return wesnoth.map.distance_between(a.x, a.y, b.x, b.y)
end

local function forecast(attacker, target)
    local _, _, weapon = wesnoth.simulate_combat(attacker, 1, target)
    return weapon
end

local function forecast_log(attacker, target, weapon)
    log("side %d turn %d: %s (%d,%d) vs %s (%d,%d): %d x %d at %d%%",
        wesnoth.current.side, wesnoth.current.turn, attacker.id, attacker.x, attacker.y,
        target.id, target.x, target.y, weapon.damage, weapon.num_blows, weapon.chance_to_hit)
end

local function center()
    wesnoth.interface.scroll_to_hex(16, 24, false, true)
end

function actions.cp_lightkeeper_board()
    for _, unit in ipairs(units.find_on_map {}) do unit:erase() end
    for x = 10, 22 do
        for y = 16, 31 do wesnoth.current.map[{ x, y }] = "Gg" end
    end
    if blind then
        light = hero("light", "Lightkeeper", 1, 14, 24, "ne", true)
        ally = hero("ally", "Vanguard", 1, 18, 25, "n")
        enemy = hero("enemy", "Archer", 2, 18, 24, "s", true)
        buy("radiant_mend", 4)
        buy("guiding_light", 2)
        buy("blinding_light", case == "blind5" and 5 or 4)
    elseif case == "beacon" then
        light = hero("light", "Lightkeeper", 1, 15, 24, "ne", true)
        ally = hero("ally", "Pyromancer", 1, 16, 24, "n")
        enemy = hero("enemy", "Frostcaller", 2, 16, 23, "s", true)
        buy("beacon", 4)
    elseif case == "guiding" then
        light = hero("light", "Lightkeeper", 1, 15, 24, "ne", true)
        ally = hero("ally", "Archer", 1, 16, 25, "n")
        enemy = hero("enemy", "Vanguard", 2, 16, 24, "s", true)
        buy("guiding_light", 4)
        -- Change only the allied archer's strike count. Keep both accuracy rolls native.
        ally:add_modification("object", { id = "cp_capture_one_strike", silent = true,
            tag.effect { apply_to = "attack", set_attacks = 1 },
        })
    elseif rescue then
        light = hero("light", "Lightkeeper", 1, 12, 21, "s", true)
        ally = hero("ally", "Vanguard", 3, 12, 22, "se", true)
        buy("radiant_mend", 4)
        if case == "rescue4" then buy("rescue_beacon", 4) end
        eq(distance(light, ally), 1, "Mend distance")
        eq(ally.max_hitpoints, 42, "recipient max HP")
        eq(ally.max_moves, 5, "recipient base moves")
    else
        error("Unknown Lightkeeper capture case: " .. tostring(case))
    end
    for _, unit in ipairs(units.find_on_map {}) do
        unit.resting = false
        log("board %s %s side %d at (%d,%d), %s facing, %d/%d HP; leader=%s", unit.id, unit.type, unit.side,
            unit.x, unit.y, unit.facing, unit.hitpoints, unit.max_hitpoints, tostring(unit.canrecruit))
    end
    assert(not enemy or distance(ally, enemy) == 1)
    center()
end

-- Appended after the scenario's own turn refresh. Never call recovery directly.
function actions.cp_lightkeeper_check_turn()
    if done then return end
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    center()
    if side == 1 and turn == 2 then
        if case == "guiding" then
            local weapon = forecast(ally, enemy)
            eq(weapon.chance_to_hit, 60, "unmarked accuracy")
            eq(weapon.num_blows, 1, "ally strike count")
            forecast_log(ally, enemy, weapon)
        elseif rescue then
            -- The wound starts after the initial Lightkeeper refresh. Exclude both
            -- incidental recovery systems, not the normal turn refresh itself.
            ally.hitpoints, ally.resting, ally.variables.cp_took_damage = 12, false, true
            log("ally wounded to 12/42 before first recipient turn")
        end
        log("READY")
    elseif side == 1 and turn == 3 and (blind or case == "beacon") then
        log("MOVE OUT")
    elseif side == 2 and (blind or case == "beacon") then
        local first = turn == 2
        eq(turn, first and 2 or 3, "forecast turn")
        eq(enemy.x, blind and 18 or 16, "attack-from x")
        eq(enemy.y, blind and 24 or 23, "attack-from y")
        eq(ally.x, blind and 18 or 16, "defender x")
        eq(ally.y, blind and 25 or 24, "defender y")
        eq(wesnoth.current.map[enemy.loc], "Gg", "attack-from terrain")
        eq(wesnoth.current.map[ally.loc], "Gg", "defender terrain")
        eq(enemy.facing, "s", "unchanged attacker facing")
        eq(ally.facing, "n", "unchanged defender facing")
        eq(enemy.hitpoints, enemy.max_hitpoints, "unchanged attacker HP")
        eq(ally.hitpoints, ally.max_hitpoints, "unchanged defender HP")
        for _, unit in ipairs { enemy, ally, light } do
            local tod = wesnoth.schedule.get_illumination(unit.loc)
            eq(tod.id, "dusk", "time at " .. unit.id)
            eq(tod.lawful_bonus, 0, "illumination at " .. unit.id)
        end
        local weapon = forecast(enemy, ally)
        if blind then
            eq(distance(light, enemy), first and 3 or 4, "Blinding Light distance")
            eq(weapon.chance_to_hit, first and case == "blind5" and 30 or 60, "Blinding Light accuracy")
            eq(weapon.damage, 8, "unchanged bow damage")
        else
            eq(distance(light, ally), first and 1 or 2, "Beacon distance")
            eq(weapon.damage, first and 12 or 14, "Beacon cold damage")
            eq(weapon.chance_to_hit, 60, "unchanged cold accuracy")
        end
        log("Lightkeeper at (%d,%d); distance %d; all three hexes dusk (+0%%)",
            light.x, light.y, distance(light, blind and enemy or ally))
        forecast_log(enemy, ally, weapon)
        if first then log("INNER") else pass() end
    elseif rescue and side == 3 then
        local first = turn == 2
        local rank = case == "rescue4" and 4 or 0
        eq(turn, first and 2 or 3, "recipient turn")
        eq(ally.hitpoints, first and 12 or 20, "recipient HP")
        eq(ally.moves, first and 5 or 5 + rank, "recipient moves")
        eq(ally.attacks_left, 1, "recipient attacks")
        eq(ally.variables.cp_rescue_moves, nil, "pending moves cleared")
        log("side 3 turn %d: recipient %d/42 HP, moves %d/%d, attacks %d", turn,
            ally.hitpoints, ally.moves, ally.max_moves, ally.attacks_left)
        if first then
            ally.variables.cp_took_damage = true
            log("BEFORE HEAL")
        else
            log("AFTER HEAL")
        end
    elseif rescue and side == 1 and turn == 3 then
        eq(ally.hitpoints, 20, "Radiant Mend heal")
        eq(ally.variables.cp_rescue_moves, case == "rescue4" and 4 or nil, "pending rescue move grant")
        log("side 1 turn 3: ally 12 -> 20/42 HP; pending moves %d", ally.variables.cp_rescue_moves or 0)
        log("MEND")
    end
end

function actions.cp_lightkeeper_move()
    if rescue and not done and wesnoth.current.side == 3 and wesnoth.current.turn == 3 then
        local reach = case == "rescue4" and 9 or 5
        eq(ally.x, 12 + reach, "flat route endpoint x")
        eq(ally.y, 22 + reach // 2, "flat route endpoint y")
        eq(ally.moves, 0, "route used all movement")
        eq(ally.attacks_left, 1, "route did not add or consume an attack")
        log("native flat route (12,22) -> (%d,%d); 0 moves, 1 attack", ally.x, ally.y)
        pass()
    end
end

function actions.cp_lightkeeper_strike(cfg)
    if case ~= "guiding" or done then return end
    local ctx = wesnoth.current.event_context
    local attacker, target = units.get(ctx.x1, ctx.y1), units.get(ctx.x2, ctx.y2)
    eq(target.id, enemy.id, "struck target")
    strikes[#strikes + 1] = cfg.hit and "hit" or "miss"
    if attacker.id == ally.id then
        eq(target.variables.cp_guiding_side, nil, "mark consumed by strike event")
        eq(target.variables.cp_guiding_source, nil, "mark source cleared")
        eq(target.variables.cp_guiding_bonus, nil, "mark bonus cleared")
    end
end

function actions.cp_lightkeeper_attack_end()
    if case ~= "guiding" or done then return end
    local ctx = wesnoth.current.event_context
    local attacker = units.get(ctx.x1, ctx.y1)
    eq(wesnoth.current.side, 1, "active combat side")
    if attacker.id == light.id then
        eq(table.concat(strikes, ","), "hit,miss,miss", "seeded Lightkeeper strikes")
        eq(enemy.hitpoints, 35, "marked target HP")
        marked_hp = enemy.hitpoints
        eq(enemy.variables.cp_guiding_source, light.id, "mark source")
        eq(enemy.variables.cp_guiding_side, 1, "mark side")
        eq(enemy.variables.cp_guiding_bonus, 20, "mark bonus")
        local weapon = forecast(ally, enemy)
        eq(weapon.chance_to_hit, 80, "marked accuracy")
        forecast_log(ally, enemy, weapon)
        log("Lightkeeper beam: %s, target 42 -> %d HP", table.concat(strikes, ","), marked_hp)
        strikes = {}
        log("MARKED")
    elseif attacker.id == ally.id then
        eq(table.concat(strikes, ","), "miss", "seeded allied strike")
        eq(enemy.hitpoints, marked_hp, "miss left target HP unchanged")
        eq(ally.attacks_left, 0, "ally action consumed")
        log("ally fired one unforced miss; target remains at %d HP; mark cleared", enemy.hitpoints)
        -- Restore only the attack action for the post-strike dialog at the same hex.
        ally.attacks_left = 1
        local weapon = forecast(ally, enemy)
        eq(weapon.chance_to_hit, 60, "post-miss accuracy")
        forecast_log(ally, enemy, weapon)
        pass()
    end
end
