-- Crownstone Lake checks run only in the isolated test profile.
local actions, units = wesnoth.wml_actions, wesnoth.units
local state = wml.variables
local locations = wesnoth.current.map.special_locations
local lanes = { "north", "south" }
local armies = { [7] = "sw", [8] = "ne" }
local initial = {}

local function structure(id, kind, protected)
    local unit = assert(units.get(id), "Missing structure " .. id)
    assert(unit.type == "CP_" .. kind and not not unit.status.invulnerable == protected, id)
    return unit
end

local function check_progression()
    for side = 7, 8 do
        local team = armies[side]
        local north, south = team .. "_north", team .. "_south"
        local crown = structure(team .. "_crownstone", "Crownstone", true)
        local tower = structure(north .. "_inner_tower", "Inner_Tower", false)
        structure(south .. "_inner_tower", "Inner_Tower", false)
        for _, lane in ipairs(lanes) do
            local prefix = team .. "_" .. lane
            assert(not units.get(prefix .. "_outer_tower"), "Unexpected tier-1 tower")
            structure(prefix .. "_barracks", "Barracks", true)
            structure(prefix .. "_base_tower", "Base_Tower", true)
        end
        actions.kill { id = tower.id, fire_event = true }
        structure(north .. "_barracks", "Barracks", false)
        structure(south .. "_barracks", "Barracks", true)
        structure(south .. "_inner_tower", "Inner_Tower", false)
        local guard = structure(north .. "_base_tower", "Base_Tower", false)
        structure(south .. "_base_tower", "Base_Tower", false)
        assert(crown.status.invulnerable)
        actions.kill { id = guard.id, fire_event = true }
        assert(crown.status.invulnerable, "One guard exposed the Crownstone")
        actions.kill { id = south .. "_base_tower", fire_event = true }
        assert(not crown.status.invulnerable, "Both guards fell but the Crownstone stayed protected")
    end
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

function actions.cp_lake_verify_refresh(cfg)
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side <= 6 then
        local hero = units.find_on_map { side = side, canrecruit = true }[1]
        assert(hero and hero.variables.cp_hero_rework, "Active slot did not draft")
        if turn == 1 then
            local marker = locations[tostring(side)]
            assert(hero.x == marker.x and hero.y == marker.y, "Wrong spawn location")
            wesnoth.require("~add-ons/wesnoth_moba/tests/first_turn_shop.lua")(hero)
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
    end
end

function actions.cp_lake_verify_end()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side < 7 or turn ~= 5 then return end
    for lane, record in pairs(initial[side]) do
        local advanced = false
        for id, distance in pairs(record) do
            local creep = id ~= "goal" and units.get(id)
            if creep and wesnoth.map.distance_between(creep.loc, record.goal) < distance then advanced = true end
        end
        assert(advanced, "Wave did not advance toward tier-2 tower: " .. side .. ":" .. lane)
    end
    if side == 8 then
        check_progression()
        wesnoth.log("warn", "Crownstone Lake checks passed")
    end
end
