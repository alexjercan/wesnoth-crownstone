local actions = wesnoth.wml_actions
local towers = wesnoth.require("~add-ons/wesnoth-crownstone/lua/towers.lua")
local test

local function evidence(format, ...)
    wesnoth.log("warn", "Wave spawn " .. string.format(format, ...))
end

local function snapshot(unit)
    return { id = unit.id, x = unit.x, y = unit.y, hp = unit.hitpoints }
end

local function check_occupant(expected)
    local unit = wesnoth.units.get(expected.x, expected.y)
    assert(unit and unit.id == expected.id,
        string.format("Expected %s at (%d,%d), found %s", expected.id, expected.x, expected.y,
            unit and unit.id or "no unit"))
    assert(unit.hitpoints == expected.hp, expected.id .. " changed HP before combat")
end

local function wave(side, lane)
    local units = {}
    for _, unit in ipairs(wesnoth.units.find_on_map { side = side }) do
        if unit.variables.cp_wave == 1 and unit.variables.cp_lane == lane then
            units[#units + 1] = unit
        end
    end
    return units
end

function actions.cp_wave_test_before(cfg)
    if wesnoth.current.turn ~= 5 or wesnoth.current.side ~= cfg.army then return end
    local team = cfg.army == 7 and "sw" or "ne"
    local map = wesnoth.current.map
    local x, y = table.unpack(map.special_locations[team .. "_north_wave"])
    local heroes = wesnoth.units.find_on_map { side = cfg.hero_side, canrecruit = true }
    assert(#heroes == 1 and heroes[1].variables.cp_hero, "Expected a normally drafted hero")
    local hero = heroes[1]
    assert(wesnoth.sides.is_enemy(cfg.army, hero.side), "Hero must oppose the spawning army")
    assert(not wesnoth.units.get(x, y), "Wave marker was occupied before the test setup")
    hero:to_map(x, y)
    hero.hitpoints = hero.max_hitpoints
    test = { army = cfg.army, team = team, crowded = cfg.crowded, hero = snapshot(hero), blockers = {} }
    assert(#wave(test.army, "north") == 0 and #wave(test.army, "south") == 0,
        "The first wave must not exist before the scheduled refresh")

    for bx, by in wesnoth.map.iter_adjacent(map, x, y) do
        if test.crowded then
            local blocker = wesnoth.units.get(bx, by)
            if not blocker then
                blocker = wesnoth.units.create {
                    type = "Peasant", side = test.army, random_traits = false, moves = 0, attacks_left = 0,
                }
                blocker.status.invulnerable = true
                blocker:to_map(bx, by)
            end
            test.blockers[#test.blockers + 1] = snapshot(blocker)
        end
    end
    assert(#test.blockers == (test.crowded and 6 or 0))
end

function actions.cp_wave_test_snapshot()
    if not test or wesnoth.current.side ~= test.army then return end
    local expected = test.hero
    local hero = wesnoth.units.get(expected.x, expected.y)
    assert(hero and hero.id == expected.id, "Hero must survive refresh work before the wave")
    -- The army's towers in range pulse at the hero before the wave spawns.
    local pulse = 0
    for _, tower in ipairs(wesnoth.units.find_on_map { side = test.army }) do
        pulse = pulse + towers.share(tower, { hero }, hero.id)
    end
    assert(pulse > 0, "The wave marker must be in tower range for this test")
    assert(hero.hitpoints == expected.hp - pulse, string.format("Expected the %d tower pulse before spawning, got %d",
        pulse, expected.hp - hero.hitpoints))
    evidence("before call: army=%d hero=%s HP=%d -> %d from the tower pulse",
        test.army, hero.id, expected.hp, hero.hitpoints)
    test.hero = snapshot(hero)
end

function actions.cp_wave_test_after()
    if not test or wesnoth.current.side ~= test.army then return end
    check_occupant(test.hero)
    for _, blocker in ipairs(test.blockers) do check_occupant(blocker) end
    local north, south = wave(test.army, "north"), wave(test.army, "south")
    assert(#north == 5 and #south == 5, "Expected five new creeps per lane")
    local nearest = math.huge
    for _, unit in ipairs(north) do
        nearest = math.min(nearest, wesnoth.map.distance_between(unit.x, unit.y, test.hero.x, test.hero.y))
    end
    assert(test.crowded and nearest > 1 or not test.crowded and nearest == 1,
        "Wave did not use the expected vacant space around the marker")
    test.spawn_checked = true
    evidence("pre-AI: turn=5 army=%d marker=%s_north_wave hero=%s at (%d,%d) "
        .. "HP=%d unchanged; north=%d south=%d blockers=%d nearest=%d", test.army, test.team,
        test.hero.id, test.hero.x, test.hero.y, test.hero.hp, #north, #south, #test.blockers, nearest)
end

function actions.cp_wave_test_pre_attack()
    if not test or test.combat_started or wesnoth.current.side ~= test.army then return end
    local ctx = wesnoth.current.event_context
    local target = wesnoth.units.get(ctx.x2, ctx.y2)
    if not target or target.id ~= test.hero.id then return end
    assert(test.spawn_checked, "Combat began before the spawn assertion")
    local attacker = wesnoth.units.get(ctx.x1, ctx.y1)
    assert(attacker and attacker.side == test.army and attacker.variables.cp_wave == 1,
        "Expected a new creep to initiate combat against the hero")
    check_occupant(test.hero)
    test.combat_started = true
end

function actions.cp_wave_test_attack_end()
    if not test or not test.combat_started or test.combat_finished then return end
    local hero = wesnoth.units.get(test.hero.id)
    test.combat_finished = true
    evidence("later combat: army=%d hero=%s HP=%d -> %s", test.army,
        test.hero.id, test.hero.hp, hero and tostring(hero.hitpoints) or "removed")
end

function actions.cp_wave_test_finish()
    if not test or wesnoth.current.side ~= test.army then return end
    assert(test.spawn_checked, "Missed the scheduled spawn")
    assert(test.crowded or test.combat_finished, "Expected later AI combat at the open marker")
    evidence("passed: army=%d blockers=%d", test.army, #test.blockers)
end
