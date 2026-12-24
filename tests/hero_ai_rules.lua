-- Decisions of the hero AI (lua/hero_ai.lua) in fixed situations. Run once from
-- scenario_smoke.lua. The tests only read the decisions. No action is taken.
local units = wesnoth.units
local root = "~add-ons/wesnoth-crownstone/lua/"
local ai = wesnoth.require(root .. "hero_ai.lua").test
local plan = wesnoth.require(root .. "hero_ai_plan.lua")
local auras = wesnoth.require(root .. "combat_auras.lua")
local fixture = wesnoth.require("~add-ons/wesnoth-crownstone/tests/combat_fixture.lua")
local at, spawn, clear, force = fixture.at, fixture.spawn, fixture.clear, fixture.force
local CREEP, ALLY = "CP_NE_Creep_0", "CP_SW_Creep_0"

local function hero(name, side, hex, hp)
    local unit = spawn(name, side, hex)
    if side == 1 then plan.choose_guide(1, unit) end
    unit.moves, unit.attacks_left, unit.hitpoints = unit.max_moves, 1, hp or unit.max_hitpoints
    return unit
end

local function creep(hex, side, hp)
    local unit = spawn(side == 7 and ALLY or CREEP, side, hex, nil, "creep")
    if hp then unit.hitpoints = hp end
    return unit
end

local function decide(unit)
    local x, y, moves = unit.x, unit.y, unit.moves
    local action, goals = ai.decide(ai.context(unit.side, unit))
    assert(unit.x == x and unit.y == y and unit.moves == moves, "A decision moved the hero")
    return action, goals
end

local function text(action)
    return string.format("%s %d,%d %s goal %s score %.1f dead %.2f", action.mode, action.x, action.y,
        action.target and action.target.type or "", action.goal, action.score, action.dead)
end

local function expect_attack(action, target, message)
    assert(action.mode == "attack" and action.target.id == target.id, message .. ": " .. text(action))
end

local function goal(goals, kind)
    for _, entry in ipairs(goals) do
        if entry.kind == kind then return entry end
    end
end

-- A forecast from another hex must equal the forecast after a real move there.
local function check_forecast()
    local from, to = at("s", "s"), at("s")
    for _, name in ipairs { "Vanguard", "Rider", "Archer", "Pyromancer" } do
        local unit = hero(name, 1, from)
        for _, target in ipairs { spawn("CP_Outer_Tower", 8, at(), nil, "neutral") } do
            local ctx = ai.context(1, unit)
            for weapon = 1, #unit.attacks do
                local early = ai.placed_at(unit, to, function() return ai.forecast(ctx, target, weapon) end)
                assert(unit.x == from.x and unit.y == from.y, "The forecast did not put the hero back")
                unit.loc = to
                local real = ai.forecast(ctx, target, weapon)
                unit.loc = from
                for _, field in ipairs { "kill", "death", "dealt", "hp_after" } do
                    assert(math.abs(early[field] - real[field]) < 0.001, string.format("%s weapon %d %s: %.2f early, %.2f real",
                        name, weapon, field, early[field], real[field]))
                end
            end
        end
        local ok = pcall(ai.placed_at, unit, to, function() error("stop") end)
        assert(not ok and unit.x == from.x and unit.y == from.y, "A failed forecast did not put the hero back")
        clear()
    end
end

-- With the same kill chance, a hero finish is worth more than a creep.
local function check_finish()
    local archer = hero("Archer", 1, at())
    creep(at("n"), 8, 1)
    local prey = hero("Pyromancer", 2, at("s"), 1)
    expect_attack(decide(archer), prey, "A creep came before a 1 HP hero")
    clear()
end

-- A hero that wants to go home still takes a strong chance on its way.
local function check_interrupt()
    local gold = wesnoth.sides[1].gold
    wesnoth.sides[1].gold = 500
    local archer = hero("Archer", 1, at(), 14)
    local action = decide(archer)
    assert(action.goal == "home" and action.mode == "move", "A hurt hero with gold did not go home: " .. text(action))
    local prey = hero("Pyromancer", 2, at("s"), 1)
    expect_attack(decide(archer), prey, "The trip home suppressed a hero finish")
    wesnoth.sides[1].gold = gold
    clear()
end

-- The same last hit is deadly alone and safe when creeps share the tower pulse.
local function check_shared_tower()
    spawn("CP_Outer_Tower", 8, at(), nil, "neutral")
    local archer = hero("Archer", 1, at("s", "s", "s", "s"), 8)
    local prey = creep(at("s", "s"), 8, 1)
    force(archer, true)
    local action = decide(archer)
    assert(action.mode ~= "attack", "The hero attacked into a deadly tower pulse: " .. text(action))
    for _, hex in ipairs { at("n"), at("ne"), at("nw"), at("se") } do creep(hex, 7) end
    expect_attack(decide(archer), prey, "The hero ignored a safe last hit")
    clear()
end

-- Heroes in the fog stay a threat.
local function check_memory()
    local archer = hero("Archer", 1, at())
    local rival = hero("Vanguard", 4, at("s", "s"))
    local seen = ai.exposure(ai.context(1, archer), archer.x, archer.y).mean
    assert(seen > 0, "A near enemy hero is no threat")
    rival:erase()
    local hidden = ai.exposure(ai.context(1, archer), archer.x, archer.y).mean
    assert(hidden > 0, "The AI forgot a hero that went into the fog")
    clear()
end

-- A healthy hero without gold has work: lanes, open towers and, on Pass, camps.
local function check_objectives()
    local gold = wesnoth.sides[1].gold
    wesnoth.sides[1].gold = 0
    local archer = hero("Archer", 1, at())
    local action, goals = decide(archer)
    assert(action.mode == "move" and action.goal ~= "home", "An idle hero: " .. text(action))
    assert(goal(goals, "lane"), "No lane goal")
    -- The tests run on turn 1. Opening Guard makes the only open towers a bad goal for one hero.
    assert(not goal(goals, "push"), "A lone hero wants to push a tower with Opening Guard")
    for _, tower in ipairs(units.find_on_map { ability = "cp_opening_guard", side = 8 }) do
        tower:remove_modifications({ id = "cp_opening_guard" }, "object")
        tower.variables.cp_test_reopen = true
    end
    _, goals = decide(archer)
    assert(goal(goals, "push"), "No push goal without Opening Guard")
    for _, tower in ipairs(units.find_on_map { side = 8 }) do
        if tower.variables.cp_test_reopen then
            tower.variables.cp_test_reopen = nil
            auras.add_opening_guard(tower)
        end
    end
    assert((goal(goals, "camp") ~= nil) == (wesnoth.sides[9] ~= nil), "Wrong camp goals for this map")
    wesnoth.sides[1].gold = gold
    clear()
end

-- Enemies at the own base call the heroes back.
local function check_defense()
    local tower = wesnoth.units.find_on_map { side = 7, type = "CP_Outer_Tower" }[1]
    local archer = hero("Archer", 1, at())
    local before = goal(select(2, decide(archer)), "defend")
    local placed = 0
    for _, loc in ipairs(wesnoth.map.find { x = tower.x, y = tower.y, radius = 2 }) do
        if placed < 4 and not units.get(loc[1], loc[2]) and archer:movement_on(wesnoth.current.map[loc]) < 3 then
            creep({ x = loc[1], y = loc[2] }, 8)
            placed = placed + 1
        end
    end
    local after = goal(select(2, decide(archer)), "defend")
    assert(not before and after and after.rate > 0, "No defense goal for an attacked tower")
    clear()
end

-- An open tower in the fog is still a goal. Allies near it make the push better,
-- and the hero attacks a tower without defenders.
local function check_push()
    local gold = wesnoth.sides[1].gold
    wesnoth.sides[1].gold = 0
    local tower = spawn("CP_Outer_Tower", 8, at(), nil, "neutral")
    local archer = hero("Archer", 1, at("s", "s", "s", "s", "s"))
    local function push()
        local _, goals = decide(archer)
        for _, entry in ipairs(goals) do
            local hex = entry.goals[1]
            if entry.kind == "push" and wesnoth.map.distance_between(hex[1], hex[2], tower.x, tower.y) == 1 then return entry.rate end
        end
        return 0
    end
    local alone = push()
    assert(alone > 0, "An open tower is no goal")
    -- Opening Guard makes the tower a slow target, and the forecast counts it.
    auras.add_opening_guard(tower)
    assert(push() < alone / 2, "Opening Guard did not make the push worse")
    local ctx = ai.context(1, archer)
    local function dealt() return ai.placed_at(archer, at("s"), function() return ai.forecast(ctx, tower, 1).dealt end) end
    local slow = dealt()
    tower:remove_modifications({ id = "cp_opening_guard" }, "object")
    assert(slow < dealt() / 2, "The forecast ignored Opening Guard")
    hero("Vanguard", 3, at("s", "s", "s", "s"))
    creep(at("s", "s", "s"), 7)
    assert(push() > alone, "Allies did not make the push better")
    for _, dir in ipairs { "ne", "nw" } do creep(at(dir), 7) end
    expect_attack(decide(archer), tower, "The hero did not join the push")
    wesnoth.sides[1].gold = gold
    clear()
end

return function()
    fixture.start()
    for _, check in ipairs { check_forecast, check_finish, check_interrupt, check_shared_tower, check_memory,
        check_objectives, check_defense, check_push } do
        local ok, err = xpcall(check, debug and debug.traceback or function(e) return e end)
        if not ok then wesnoth.log("error", tostring(err)); clear() end
    end
    fixture.finish()
    wesnoth.log("warn", "Crownstone hero AI rules passed")
end
