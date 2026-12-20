-- Crownstone Lake checks run only in the isolated test profile.
local actions, units = wesnoth.wml_actions, wesnoth.units
local state = wml.variables
local locations = wesnoth.current.map.special_locations
local lanes = { "north", "south" }
local armies = { [7] = "sw", [8] = "ne" }
local initial, assaults = {}, {}

local function structure(id, kind, protected)
    local unit = assert(units.get(id), "Missing structure " .. id)
    assert(unit.type == "CP_" .. kind and not not unit.status.invulnerable == protected, id)
    return unit
end

local function check_terrain_parity()
    local map, probes = wesnoth.current.map, {}
    for _, kind in ipairs { "CP_Hero_Vanguard", "CP_Hero_Rider", "CP_SW_Ranged_0", "CP_NE_Creep_0" } do
        probes[#probes + 1] = units.create { type = kind, random_traits = false }
    end
    local pairs_seen = {}
    for y = 1, 16 do
        for x = 1, 20 do
            local west, east = { x, y }, { 41 - x, 17 - y }
            local day, ash = wesnoth.schedule.get_time_of_day(west), wesnoth.schedule.get_time_of_day(east)
            assert(day.id == ash.id and day.lawful_bonus == ash.lawful_bonus, "East-bank lighting changed combat")
            assert(ash.red < day.red, "Light/dark boundary is not at the middle")
            local a, b = map[west], map[east]
            local key = a .. ":" .. b
            if not pairs_seen[key] then
                pairs_seen[key] = true
                for _, unit in ipairs(probes) do
                    assert(unit:movement_on(a) == unit:movement_on(b) and unit:defense_on(a) == unit:defense_on(b)
                        and unit:vision_on(a) == unit:vision_on(b), "Themed terrain changed gameplay: " .. key)
                    if a:find("^Xm", 1, true) then
                        assert(unit:movement_on(a) > unit.max_moves, "Base cliffs must be impassable")
                    elseif a:find("^Bw|", 1, true) then
                        assert(unit:movement_on(a) <= unit:movement_on("Gg"), "Bank bridge must offer dry passage")
                    end
                end
            end
        end
    end
end

local function stage_assault(side, turn)
    for _, unit in ipairs(units.find_on_map { side = side }) do
        if unit.variables.cp_lane and (not assaults[side] or unit.id ~= assaults[side].id) then unit:erase() end
    end
    if turn % 3 ~= 0 then return end
    local foe = armies[15 - side]
    local crown = units.get(foe .. "_crownstone")
    if turn == 6 then
        local north, south = foe .. "_north", foe .. "_south"
        structure(foe .. "_crownstone", "Crownstone", true)
        for _, lane in ipairs(lanes) do
            local prefix = foe .. "_" .. lane
            assert(not units.get(prefix .. "_outer_tower"), "Unexpected tier-1 tower")
            structure(prefix .. "_inner_tower", "Inner_Tower", false)
            structure(prefix .. "_barracks", "Barracks", true)
            structure(prefix .. "_base_tower", "Base_Tower", true)
        end
        actions.kill { id = north .. "_inner_tower", fire_event = true }
        structure(north .. "_barracks", "Barracks", false)
        structure(south .. "_barracks", "Barracks", true)
        structure(south .. "_inner_tower", "Inner_Tower", false)
        for _, lane in ipairs(lanes) do structure(foe .. "_" .. lane .. "_base_tower", "Base_Tower", false) end
        -- A creep can stop to attack an exposed barracks; isolate guard routing.
        units.get(north .. "_barracks"):erase()
        if side == 7 then
            -- Isolate structure routing from mobile-target pursuit.
            for _, unit in ipairs(units.find_on_map {}) do
                if unit.variables.cp_lane then
                    unit:erase()
                elseif unit.variables.cp_hero then
                    units.to_map(unit, 17 + unit.side, 3)
                end
            end
        end
        for _, lane in ipairs(lanes) do
            local guard = units.get(foe .. "_" .. lane .. "_base_tower")
            guard.max_hitpoints, guard.hitpoints = 1000, 1000
        end
    else
        local lane = turn == 9 and "north" or "south"
        actions.kill { id = foe .. "_" .. lane .. "_base_tower", fire_event = true }
    end
    assert(not not crown.status.invulnerable == (turn < 12))
    if assaults[side] then assaults[side]:erase() end
    local creep = units.create { type = side == 7 and "CP_SW_Ranged_0" or "CP_NE_Creep_0", side = side }
    creep.variables.cp_lane = "north"
    creep.max_hitpoints, creep.hitpoints = 1000, 1000
    creep.max_moves, creep.moves = 12, 12
    -- Start lakeward of the cliff rather than inside the base.
    units.to_map(creep, side == 7 and 30 or 11, side == 7 and 9 or 8)
    assaults[side] = creep
end

function actions.cp_lake_verify_refresh(cfg)
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side <= 6 then
        local hero = units.find_on_map { side = side, canrecruit = true }[1]
        assert(hero and hero.variables.cp_hero_rework, "Active slot did not draft")
        if turn == 1 then
            local marker = locations[tostring(side)]
            assert(hero.x == marker.x and hero.y == marker.y, "Wrong spawn location")
            wesnoth.require("~add-ons/wesnoth-crownstone/tests/first_turn_shop.lua")(hero)
        end
        hero.moves, hero.attacks_left = 0, 0
    elseif turn == 1 and side == 8 then
        check_terrain_parity()
        local enabled = tonumber(cfg.team_size) * 2
        for i = 1, 6 do
            local hero = units.find_on_map { side = i, canrecruit = true }[1]
            assert((hero ~= nil) == (i <= enabled), "Wrong active hero count")
        end
    elseif turn == 5 then
        assert(state.cp_no_outer_towers and state.cp_hero_rework)
        initial[side] = {}
        for _, lane in ipairs(lanes) do
            local creeps = units.find_on_map { side = side, wml.tag.filter_wml { wml.tag.variables { cp_lane = lane } } }
            assert(#creeps == 5, "Wrong wave size for " .. side .. ":" .. lane)
            local target = locations[armies[15 - side] .. "_" .. lane .. "_inner_tower"]
            local lane_record = { goal = target }
            for _, creep in ipairs(creeps) do lane_record[creep.id] = wesnoth.map.distance_between(creep.loc, target) end
            initial[side][lane] = lane_record
        end
    elseif turn >= 6 then
        stage_assault(side, turn)
    end
end

function actions.cp_lake_verify_end()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side < 7 or turn < 5 then return end
    if turn >= 6 then
        if turn % 3 ~= 2 then return end
        local foe = armies[15 - side]
        local goal = locations[foe .. ({ "_north_base_tower", "_south_base_tower", "_crownstone" })[(turn - 5) / 3]]
        local creep = assaults[side]
        assert(wesnoth.map.distance_between(creep.loc, goal) == 1,
            string.format("Side %d creep stopped at (%d,%d) on turn %d; target at (%d,%d)",
                side, creep.x, creep.y, turn, goal.x, goal.y))
        if side == 8 and turn == 14 then wesnoth.log("warn", "Crownstone Lake checks passed") end
        return
    end
    for lane, record in pairs(initial[side]) do
        local advanced = false
        for id, distance in pairs(record) do
            local creep = id ~= "goal" and units.get(id)
            if creep and wesnoth.map.distance_between(creep.loc, record.goal) < distance then advanced = true end
        end
        assert(advanced, "Wave did not advance toward tier-2 tower: " .. side .. ":" .. lane)
    end
end
