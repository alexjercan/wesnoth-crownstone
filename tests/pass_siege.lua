-- Crownstone Pass siege checks. They run only in the isolated test profile
-- from scripts/test_pass_map.py. Both armies push the same lane, so one run
-- checks one approach in each base.
local actions, units = wesnoth.wml_actions, wesnoth.units
local state = wml.variables
local locations = wesnoth.current.map.special_locations
local lanes = { "north", "south" }
local armies = { [7] = "sw", [8] = "ne" }
local SIZE = 5
local probes, assaults, reached = {}, {}, {}

local function distance(a, b)
    return wesnoth.map.distance_between(a.x, a.y, b.x, b.y)
end

local function structure(id, type_id, protected)
    local unit = assert(units.get(id), "Missing structure " .. id)
    assert(unit.type == type_id, id .. " is " .. unit.type)
    assert(not not unit.status.invulnerable == protected,
        id .. (protected and " must be protected" or " must be exposed"))
    return unit
end

local function kill(id)
    assert(units.get(id), "Missing structure " .. id)
    actions.kill { id = id, fire_event = true }
    assert(not units.get(id), "Structure survived: " .. id)
end

local function check_start(gates)
    assert(not not state.cp_barracks_gates == gates, "Wrong siege mode")
    assert(#units.find_on_map { type = "CP_Barracks_Gate" } == (gates and 4 or 0), "Wrong barracks gate count")
    for _, team in pairs(armies) do
        structure(team .. "_crownstone", "CP_Crownstone", true)
        for _, lane in ipairs(lanes) do
            local prefix = team .. "_" .. lane
            structure(prefix .. "_outer_tower", "CP_Outer_Tower", false)
            structure(prefix .. "_inner_tower", "CP_Inner_Tower", true)
            if gates then
                local gate = structure(prefix .. "_gate", "CP_Barracks_Gate", true)
                assert(gate.x == locations[prefix .. "_gate"].x and gate.y == locations[prefix .. "_gate"].y)
            end
            structure(prefix .. "_barracks", "CP_Barracks", true)
            structure(prefix .. "_base_tower", "CP_Base_Tower", true)
        end
    end
end

-- A free hex 2 hexes from the gate and out of range of every other tower.
local function probe_hex(gate)
    local towers = units.find_on_map { ability = "cp_tower_aura" }
    for _, loc in ipairs(wesnoth.map.find { x = gate.x, y = gate.y, radius = 2 }) do
        local hex = { x = loc.x, y = loc.y }
        if distance(hex, gate) == 2 and not units.get(hex.x, hex.y) then
            local clear = true
            for _, tower in ipairs(towers) do
                if tower.id ~= gate.id and distance(hex, tower) <= 3 then clear = false end
            end
            if clear then return hex end
        end
    end
    error("No probe hex near " .. gate.id)
end

-- Place an enemy creep near a protected gate. It must take the full pulse.
local function place_probe(side, lane)
    local foe = armies[15 - side]
    local gate = structure(foe .. "_" .. lane .. "_gate", "CP_Barracks_Gate", true)
    local hex = probe_hex(gate)
    local creep = units.create { type = side == 7 and "CP_SW_Creep_0" or "CP_NE_Creep_0", side = side,
        random_traits = false }
    creep.variables.cp_lane = lane
    creep.variables.cp_test = true
    creep.max_hitpoints, creep.hitpoints = 100, 100
    creep.moves, creep.attacks_left = 0, 0
    units.to_map(creep, hex.x, hex.y)
    probes[side] = creep.id
end

-- Breach LANE of the enemy base and check every unlock on the way.
local function breach(side, lane)
    local foe = armies[15 - side]
    local other = lane == "north" and "south" or "north"
    local prefix, rest = foe .. "_" .. lane, foe .. "_" .. other
    kill(prefix .. "_outer_tower")
    structure(prefix .. "_inner_tower", "CP_Inner_Tower", false)
    structure(prefix .. "_gate", "CP_Barracks_Gate", true)
    kill(prefix .. "_inner_tower")
    structure(prefix .. "_gate", "CP_Barracks_Gate", false)
    structure(prefix .. "_barracks", "CP_Barracks", true)
    kill(prefix .. "_gate")
    structure(prefix .. "_barracks", "CP_Barracks", false)
    for _, guard_lane in ipairs(lanes) do
        structure(foe .. "_" .. guard_lane .. "_base_tower", "CP_Base_Tower", true)
    end
    kill(prefix .. "_barracks")
    for _, guard_lane in ipairs(lanes) do
        local guard = structure(foe .. "_" .. guard_lane .. "_base_tower", "CP_Base_Tower", false)
        -- Keep the guards up until the creeps reach them.
        guard.max_hitpoints, guard.hitpoints = 1000, 1000
    end
    structure(foe .. "_crownstone", "CP_Crownstone", true)
    structure(rest .. "_gate", "CP_Barracks_Gate", true)
    structure(rest .. "_barracks", "CP_Barracks", true)
end

-- A full wave of tough creeps at the dead inner tower of the breached lane.
local function launch(side, lane)
    local foe = armies[15 - side]
    local start = locations[foe .. "_" .. lane .. "_inner_tower"]
    local team = armies[side]:upper()
    assaults[side] = {}
    for i = 1, SIZE do
        local role = i > 3 and "Ranged" or "Creep"
        local creep = units.create { type = "CP_" .. team .. "_" .. role .. "_0", side = side, random_traits = false }
        creep.variables.cp_lane = lane
        creep.variables.cp_test = true
        creep.max_hitpoints, creep.hitpoints = 1000, 1000
        local x, y = wesnoth.paths.find_vacant_hex(start.x, start.y, creep)
        units.to_map(creep, x, y)
        assaults[side][#assaults[side] + 1] = creep.id
    end
end

local function adjacent_count(side, goal)
    local count = 0
    for _, id in ipairs(assaults[side]) do
        local creep = units.get(id)
        if creep and distance(creep, goal) == 1 then count = count + 1 end
    end
    return count
end

local function siege_refresh(side, turn, lane)
    -- Remove the regular waves. Only the test creeps march.
    for _, unit in ipairs(units.find_on_map { side = side }) do
        if unit.variables.cp_lane and not unit.variables.cp_test then unit:erase() end
    end
    if turn == 2 then
        place_probe(side, lane)
    elseif turn == 3 then
        -- Keep the probe in range of the gate.
        local probe = assert(units.get(probes[side]), "Gate probe died")
        probe.moves, probe.attacks_left = 0, 0
    elseif turn == 4 then
        local probe = assert(units.get(probes[side]), "Gate probe died")
        assert(probe.hitpoints == 100 - 16 * 2,
            "A protected barracks gate must pulse 16 per turn: " .. probe.hitpoints)
        probe:erase()
        breach(side, lane)
        launch(side, lane)
        reached[side] = { stage = 1 }
    end
end

-- Stage 1: the creeps reach the guard of their own lane. Stage 2: after that
-- guard falls, they cross the court to the other guard.
local function siege_end(side, turn, lane)
    local record = reached[side]
    if not record or record.stage > 2 then return end
    local foe = armies[15 - side]
    local other = lane == "north" and "south" or "north"
    local id = foe .. "_" .. (record.stage == 1 and lane or other) .. "_base_tower"
    local guard = units.get(id)
    local count = adjacent_count(side, guard)
    if count >= 3 then
        wesnoth.log("warn", string.format("Pass siege %s %s: %d creeps reached %s on turn %d",
            armies[side], lane, count, id, turn))
        kill(id)
        record.stage = record.stage + 1
        if record.stage == 3 then
            structure(foe .. "_crownstone", "CP_Crownstone", false)
            -- Stop here, so this side does not end the match.
            for _, creep_id in ipairs(assaults[side]) do
                local creep = units.get(creep_id)
                if creep then creep:erase() end
            end
            if reached[15 - side] and reached[15 - side].stage == 3 then
                wesnoth.log("warn", "Crownstone Pass siege checks passed")
            end
        end
    else
        local limit = record.stage == 1 and 10 or 14
        local spots = {}
        for _, creep_id in ipairs(assaults[side]) do
            local creep = units.get(creep_id)
            if creep then spots[#spots + 1] = creep.x .. "," .. creep.y end
        end
        assert(turn < limit, string.format("Side %d creeps did not reach %s by turn %d: %s",
            side, id, turn, table.concat(spots, " ")))
    end
end

local function no_gate_checks(side, turn)
    if side ~= 7 or turn ~= 2 then return end
    local prefix = "ne_north"
    kill(prefix .. "_outer_tower")
    structure(prefix .. "_inner_tower", "CP_Inner_Tower", false)
    structure(prefix .. "_barracks", "CP_Barracks", true)
    kill(prefix .. "_inner_tower")
    structure(prefix .. "_barracks", "CP_Barracks", false)
    for _, lane in ipairs(lanes) do structure("ne_" .. lane .. "_base_tower", "CP_Base_Tower", false) end
    structure("ne_south_barracks", "CP_Barracks", true)
    structure("ne_crownstone", "CP_Crownstone", true)
    kill("ne_north_base_tower")
    kill("ne_south_base_tower")
    structure("ne_crownstone", "CP_Crownstone", false)
    wesnoth.log("warn", "Crownstone Pass no-gate checks passed")
end

function actions.cp_pass_verify_refresh(cfg)
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    local no_gates = cfg.lane == "no_gates"
    -- Side 9 owns the neutral camps. These checks are for the heroes and armies.
    if side > 8 then return end
    if side <= 6 then
        local hero = units.find_on_map { side = side, canrecruit = true }[1]
        assert(hero, "Active slot did not draft")
        if turn == 1 then
            wesnoth.require("~add-ons/wesnoth-crownstone/tests/first_turn_shop.lua")(hero)
        else
            -- Park the heroes away from both lanes so creeps do not chase them.
            hero.status.invulnerable = true
            if hero.x ~= 19 + side then units.to_map(hero, 19 + side, 21) end
        end
        hero.moves, hero.attacks_left = 0, 0
    elseif turn == 1 then
        if side == 7 then check_start(not no_gates) end
    elseif no_gates then
        no_gate_checks(side, turn)
    else
        siege_refresh(side, turn, cfg.lane)
    end
end

function actions.cp_pass_verify_end(cfg)
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side >= 7 and side <= 8 and cfg.lane ~= "no_gates" then siege_end(side, turn, cfg.lane) end
end
