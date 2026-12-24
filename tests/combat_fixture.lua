-- Shared fixture for combat_forecast.lua and combat_rules.lua: units around a free
-- hex, and real fights through the synced attack command with a strike log.

local units, tag = wesnoth.units, wml.tag
local progression = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local traits = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
local auras = wesnoth.require("~add-ons/wesnoth-crownstone/lua/combat_auras.lua")
local shop_effects = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local damage_types = { "blade", "pierce", "impact", "fire", "cold", "arcane" }

local placed, center = {}, nil

-- No water or impassable terrain within 2 hexes of the center.
local function open_ground(x, y)
    for _, loc in ipairs(wesnoth.map.find { x = x, y = y, radius = 2 }) do
        local code = wesnoth.current.map[loc]
        if code:match("^[WXQ]") or code:match("%^X") or code:match("%^Qhux") then return false end
    end
    return true
end

local function free_center(radius)
    local map = wesnoth.current.map
    for x = radius + 2, map.playable_width - radius - 2 do
        for y = radius + 2, map.playable_height - radius - 2 do
            if not units.find_on_map { tag.filter_location { x = x, y = y, radius = radius } }[1]
                and open_ground(x, y) then
                return { x = x, y = y }
            end
        end
    end
    error("No free area for the combat forecast tests")
end

-- A hex reached from the test center through the given directions.
local function at(...)
    local hex = { x = center.x, y = center.y }
    for _, dir in ipairs { ... } do
        local next_hex = wesnoth.map.get_direction(hex.x, hex.y, dir)
        hex = { x = next_hex.x, y = next_hex.y }
    end
    return hex
end

-- `ranks` sets upgrade variables directly. Aura code reads only these variables.
local function spawn(name, side, hex, ranks, kind)
    assert(not units.get(hex.x, hex.y), "Occupied combat forecast fixture")
    local unit = units.create { type = name:match("^CP_") and name or "CP_Hero_" .. name, side = side,
        random_traits = false }
    if kind == "creep" then
        unit.variables.cp_lane = "north"
        auras.attach(unit)
    elseif kind ~= "neutral" then
        unit.variables.cp_hero = true
        progression.initialize(unit)
    else
        unit.level = 1 -- A level-1 combat unit without the hero rules.
    end
    for id, rank in pairs(ranks or {}) do unit.variables["cp_upgrade_" .. id] = rank end
    units.to_map(unit, hex.x, hex.y)
    placed[#placed + 1] = unit
    return unit
end

local stage_pick = wesnoth.require("~add-ons/wesnoth-crownstone/tests/stage_hero_pick.lua")
local function buy(unit, id, ranks)
    unit.experience = 700
    for _ = 1, ranks do
        stage_pick(progression, unit, id)
        assert(progression.purchase(unit, id), "Cannot purchase " .. id)
    end
    unit.experience = 0
end

local function clear()
    for _, unit in ipairs(placed) do
        if unit.valid then unit:erase() end
    end
    placed = {}
end

local function object(unit, id, effects)
    local cfg = { id = id }
    for _, effect in ipairs(effects) do cfg[#cfg + 1] = effect end
    unit:add_modification("object", cfg)
end

local function specials(unit, id, list)
    object(unit, id, { tag.effect { apply_to = "attack", tag.set_specials { mode = "append", table.unpack(list) } } })
end

-- Make every strike of this unit hit, or miss. Add before setting test HP.
local function force(unit, hit)
    local change = { id = "cp_test_force" }
    change[hit and "add" or "sub"] = 100
    specials(unit, "cp_test_force", { tag.chance_to_hit(change) })
end

local function toughen(unit)
    unit.hitpoints = 400
end

local function forecast(a, d)
    local _, _, aw, dw = wesnoth.simulate_combat(a, 1, d, 1)
    return {
        a_dmg = aw.damage, a_cth = aw.chance_to_hit, a_blows = aw.num_blows,
        d_dmg = dw.damage, d_cth = dw.chance_to_hit, d_blows = dw.num_blows,
        a_res = a:resistance_against(d.attacks[1].type, true),
        d_res = d:resistance_against(a.attacks[1].type, false),
    }
end

local function describe(values)
    local parts = {}
    for _, key in ipairs { "a_dmg", "a_cth", "a_blows", "d_dmg", "d_cth", "d_blows", "a_res", "d_res" } do
        if values[key] then parts[#parts + 1] = key .. "=" .. tostring(values[key]) end
    end
    return table.concat(parts, " ")
end

local function expect_same(expected, actual, message)
    for key, value in pairs(expected) do
        assert(actual[key] == value, string.format("%s: %s differs\n  expected %s\n  actual   %s",
            message, key, describe(expected), describe(actual)))
    end
end

-- Stats that combat must not change.
local function fingerprint(unit)
    local parts = { unit.max_hitpoints, unit.max_moves, unit.vision, unit.level, unit.max_experience,
        tostring(unit.upkeep), unit.halo or "", unit.attacks[1].damage, unit.attacks[1].number }
    for _, damage_type in ipairs(damage_types) do
        parts[#parts + 1] = unit:resistance_against(damage_type, false) .. "/" .. unit:resistance_against(damage_type, true)
    end
    for item in wml.child_range(wml.get_child(unit.__cfg, "modifications") or {}, "object") do
        parts[#parts + 1] = item.id
    end
    local vars = unit.variables
    parts[#parts + 1] = tostring(vars.cp_combat_snapshot) .. tostring(vars.cp_steady_hits) .. tostring(vars.cp_intercept_base)
    return table.concat(parts, " ")
end

local function expect_clean(unit, message)
    local vars = unit.variables
    assert(not vars.cp_combat_snapshot and not vars.cp_steady_hits and not vars.cp_intercept_base,
        message .. ": combat state was not cleared")
    for _, name in ipairs(auras.FIELDS) do
        assert(vars["cp_snap_" .. name] == nil, message .. ": snapshot field remains: " .. name)
    end
end

-- Real combat through the synced attack command. The log keeps every strike
-- and the forecast that the engine rebuilt after the attack event.
local log
local EVENTS = { "cp_test_attack", "cp_test_attacker_hits", "cp_test_defender_hits" }

local function record_events()
    local function pair()
        local ctx = wesnoth.current.event_context
        return units.get(ctx.x1, ctx.y1), units.get(ctx.x2, ctx.y2)
    end
    wesnoth.game_events.add { id = EVENTS[1], name = "attack", first_time_only = false, action = function()
        if not log then return end
        local a, d = pair()
        if d.attacks[1] then log.during = forecast(a, d) end
    end }
    for index, name in ipairs { "attacker_hits", "defender_hits" } do
        wesnoth.game_events.add { id = EVENTS[index + 1], name = name, first_time_only = false, action = function()
            if not log then return end
            local strikes = index == 1 and log.attacker or log.defender
            strikes[#strikes + 1] = tonumber(wml.variables.damage_inflicted)
            if log.on_hit then log.on_hit(index == 1 and "attacker" or "defender", #strikes, pair()) end
        end }
    end
end

-- The defender replies with its first weapon of the same range, or not at all.
local function reply(a, d)
    for index, weapon in ipairs(d.attacks) do
        if weapon.range == a.attacks[1].range then return index - 1 end
    end
    return -1
end

local function attack(a, d, on_hit, defender_weapon)
    log = { attacker = {}, defender = {}, on_hit = on_hit }
    a.attacks_left = 1
    wesnoth.sync.invoke_command("attack", { weapon = 0, defender_weapon = defender_weapon or reply(a, d),
        tag.source { x = a.x, y = a.y }, tag.destination { x = d.x, y = d.y } })
    local result = log
    log = nil
    return result
end

local function expect_strikes(strikes, damage, count, message)
    assert(#strikes == count, string.format("%s: expected %d strikes, got %d", message, count, #strikes))
    for index, value in ipairs(strikes) do
        assert(value == damage, string.format("%s: strike %d dealt %s, forecast %d", message, index, value, damage))
    end
end

local function equip(unit, ...)
    local slots = {}
    for i, id in ipairs { ... } do slots["slot" .. i] = "cp254-" .. id end
    unit.variables.cp_shop_inventory = slots
    shop_effects.refresh(unit)
end

local fixture = { at = at, spawn = spawn, buy = buy, clear = clear, object = object, force = force, toughen = toughen, forecast = forecast, describe = describe, expect_same = expect_same, fingerprint = fingerprint, expect_clean = expect_clean, attack = attack, expect_strikes = expect_strikes, equip = equip }

-- Neutral camps fill the forest from match start. Take their creeps off the
-- map during the fixture, so a free test area exists, and put them back after.
local parked = {}

-- RADIUS is the size of the free test area around at().
function fixture.start(radius)
    for _, unit in ipairs(units.find_on_map { side = 9 }) do
        if unit.variables.cp_camp then
            parked[#parked + 1] = { unit = unit, x = unit.x, y = unit.y }
            unit:extract()
        end
    end
    center = free_center(radius or 6)
    record_events()
end

function fixture.finish()
    for _, id in ipairs(EVENTS) do wesnoth.game_events.remove(id) end
    for _, entry in ipairs(parked) do
        assert(not units.get(entry.x, entry.y), "A fixture unit stayed on a camp hex")
        units.to_map(entry.unit, entry.x, entry.y)
    end
    parked = {}
end

-- Run ACTION with a fixed result for each scripted percentage roll. Native hit
-- rolls do not use this function. force() controls them.
function fixture.with_roll(value, action)
    local random = mathx.random
    mathx.random = function(low, high)
        if low == 100 and not high then return value end
        return random(low, high)
    end
    local ok, err = pcall(action)
    mathx.random = random
    assert(ok, err)
end

return fixture
