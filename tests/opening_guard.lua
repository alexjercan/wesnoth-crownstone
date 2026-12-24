-- Opening Guard checks on a public map, from scripts/test_opening_guard.py. The
-- first tower of each lane takes 25% hero damage through turn 7.
local units, tag = wesnoth.units, wml.tag
local fixture = wesnoth.require("~add-ons/wesnoth-crownstone/tests/combat_fixture.lua")
local auras = wesnoth.require("~add-ons/wesnoth-crownstone/lua/combat_auras.lua")
local lake = wesnoth.scenario.id == "Crownstone_Pass_Lake"
local FIRST = lake and "inner_tower" or "outer_tower"
local LATER = lake and { "base_tower" } or { "inner_tower", "gate", "base_tower" }
local armies = { [7] = "sw", [8] = "ne" }
local STRIKES = 2
local checked = 0

local function free_hex(center, min, max)
    for _, loc in ipairs(wesnoth.map.find { x = center.x, y = center.y, radius = max }) do
        local x, y = loc.x or loc[1], loc.y or loc[2]
        if wesnoth.map.distance_between(x, y, center.x, center.y) >= min and not units.get(x, y) then
            return { x = x, y = y }
        end
    end
    error("No free hex near " .. center.id)
end

-- Weapon damage 8 with no terrain, resistance or time of day effect.
local function attacker(name, side, target, kind)
    local unit = fixture.spawn(name, side, free_hex(target, 1, 1), nil, kind)
    fixture.object(unit, "cp_test_attacker", {
        tag.effect { apply_to = "attack", set_damage = 8, set_attacks = STRIKES },
        tag.effect { apply_to = "alignment", set = "neutral" },
    })
    fixture.force(unit, true)
    return unit
end

local function expect(unit, target, damage, label)
    local _, _, strike = wesnoth.simulate_combat(unit, 1, target)
    assert(strike.damage == damage, string.format("%s: forecast %s, expected %d", label, tostring(strike.damage), damage))
    target.hitpoints = target.max_hitpoints
    fixture.expect_strikes(fixture.attack(unit, target).attacker, damage, STRIKES, label)
    assert(target.hitpoints == target.max_hitpoints - STRIKES * damage, label .. ": wrong HP loss")
    checked = checked + 1
end

-- The damage of a hero and a creep to one structure, exposed and guarded.
local function check(target, exposed, guarded, creep_damage)
    local label = string.format("turn %d side %d %s", wesnoth.current.turn, wesnoth.current.side, target.id)
    local foe = target.side == 7 and 2 or 1
    local hp, shield = target.hitpoints, target.status.invulnerable
    target.status.invulnerable = false
    local creep_type = foe == 1 and "CP_SW_Creep_0" or "CP_NE_Creep_0"
    local hero = attacker("Duelist", foe, target)
    expect(hero, target, exposed, label .. " exposed")
    local guard = fixture.spawn(foe == 1 and "CP_NE_Creep_0" or "CP_SW_Creep_0", target.side, free_hex(target, 2, 3), nil, "creep")
    expect(hero, target, guarded, label .. " guarded")
    guard:erase()
    hero:erase()
    expect(attacker(creep_type, foe + 6, target, "creep"), target, creep_damage, label .. " creep")
    fixture.clear()
    target.hitpoints, target.status.invulnerable = hp, shield
end

local function check_all()
    local opening = wesnoth.current.turn < 8
    -- Real heroes and creeps can guard a tower or stand in the way.
    local parked = {}
    for _, unit in ipairs(units.find_on_map {}) do
        if unit.variables.cp_hero or unit.variables.cp_lane then
            parked[#parked + 1] = { unit = unit, x = unit.x, y = unit.y }
            unit:extract()
        end
    end
    local first = 0
    for _, team in pairs(armies) do
        for _, lane in ipairs { "north", "south" } do
            local prefix = team .. "_" .. lane .. "_"
            local tower = assert(units.get(prefix .. FIRST))
            assert(not tower.status.invulnerable, tower.id .. " is protected")
            assert(auras.has_opening_guard(tower) == opening, tower.id .. " has the wrong Opening Guard state")
            check(tower, opening and 2 or 8, 2, 2)
            for _, name in ipairs(LATER) do
                local later = assert(units.get(prefix .. name))
                assert(later.status.invulnerable, later.id .. " is open")
                check(later, 8, 2, 2)
            end
            check(assert(units.get(prefix .. "barracks")), 8, 8, 8)
            first = first + 1
        end
        check(assert(units.get(team .. "_crownstone")), 8, 8, 8)
    end
    assert(first == 4 and #units.find_on_map { ability = "cp_opening_guard" } == (opening and 4 or 0), "Wrong towers have Opening Guard")
    for _, entry in ipairs(parked) do units.to_map(entry.unit, entry.x, entry.y) end
end

function wesnoth.wml_actions.cp_verify_opening()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    for _, unit in ipairs(units.find_on_map { side = side }) do unit.moves, unit.attacks_left = 0, 0 end
    if side ~= 1 and side ~= 8 then return end
    if turn == 1 or turn == 7 or turn == 8 then
        -- The end of the ability must keep the tower's HP.
        local tower = units.get("ne_south_" .. FIRST)
        if turn == 8 and side == 1 then
            assert(tower.hitpoints == 20, "The end of Opening Guard changed the tower HP to " .. tower.hitpoints)
        end
        fixture.start(1)
        check_all()
        fixture.finish()
        if turn == 7 and side == 8 then units.get("ne_south_" .. FIRST).hitpoints = 20 end
        if turn == 8 and side == 8 then
            wesnoth.log("warn", string.format("Opening Guard checks passed: %d fights", checked))
        end
    end
end
