-- Checks that six AI-controlled heroes play a 3v3 match: shop, upgrade, farm and leave the fountain.
local shop = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop.lua")
local plan = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_ai_plan.lua")
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local CHECK_TURN = 45 -- Match HERO_AI_TURNS in scripts/smoke_test.py.
local SIDES = { 1, 2, 3, 4, 5, 6 }

local function hero_of(side)
    local hero = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
    if hero then return hero end
    -- A dead hero waits for respawn as a stored unit.
    local stored = wml.variables["cp_respawn_" .. side .. ".unit"]
    return stored and wesnoth.units.create(stored)
end

-- The hero took its picks in build order. A branch rank can lag behind the
-- order only when a later pick was not yet legal.
local function check_build(hero)
    local order = assert(plan.upgrades[hero.type], "No AI build order for " .. hero.type)
    local rank, counts = progression.hero_rank(hero), {}
    for i = 1, rank do counts[order[i]] = (counts[order[i]] or 0) + 1 end
    for branch, count in pairs(counts) do
        assert(progression.rank(hero, branch) == count,
            string.format("%s did not follow its build order: %s rank %d, expected %d", hero.type, branch,
                progression.rank(hero, branch), count))
    end
end

-- Every build order names real branches, takes 20 picks, and stays within
-- each branch's ranks. Every shopping list names real items.
local function check_plans()
    for id, order in pairs(plan.upgrades) do
        local hero = assert(progression.catalog[id], "Unknown hero in AI builds: " .. id)
        local limits, counts = {}, {}
        for _, branch in ipairs(hero.branches) do limits[branch.id] = #branch.ranks end
        assert(#order == 20, id .. " build order must have 20 picks")
        for _, branch in ipairs(order) do
            counts[branch] = (counts[branch] or 0) + 1
            assert(limits[branch] and counts[branch] <= limits[branch], id .. " has an invalid pick: " .. branch)
        end
        for _, item in ipairs(assert(plan.items[id], "No AI shopping list for " .. id)) do
            assert(shop.catalog.by_id[item], id .. " lists an unknown item: " .. item)
        end
    end
end

-- Walk each shopping list with unlimited gold. A recipe uses held ingredients
-- and takes the slot of the first one. Every purchase must find a slot, and no
-- component may stay in the final three slots.
local function check_plan_slots()
    for id, list in pairs(plan.items) do
        local slots = {}
        for _, item_id in ipairs(list) do
            local item, needed = shop.catalog.by_id[item_id], {}
            for _, ingredient in ipairs(item.recipe and item.recipe.ingredients or {}) do
                needed[ingredient.id] = (needed[ingredient.id] or 0) + ingredient.count
            end
            local destination
            for i = 1, 3 do
                local held = slots[i]
                if held and (needed[held] or 0) > 0 then
                    needed[held] = needed[held] - 1
                    slots[i] = nil
                    destination = destination or i
                end
            end
            for i = 1, 3 do destination = destination or (not slots[i] and i or nil) end
            assert(destination, id .. " has no free slot for " .. item_id)
            slots[destination] = item_id
        end
        for i = 1, 3 do
            local held = assert(slots[i], id .. " ends with an empty slot")
            assert(shop.catalog.by_id[held].recipe, id .. " ends with a component: " .. held)
        end
    end
end

local function check_full_inventory_quote()
    local hero = wesnoth.units.create { type = "CP_Hero_Javelineer", side = 1, random_traits = false }
    hero.variables.cp_shop_inventory = {
        slot1 = "cp254-blade", slot2 = "cp254-wooden-shield", slot3 = "cp254-wooden-shield",
    }
    assert(plan.next_price(hero) == nil, "AI planned a shop trip for a purchase with no free slot")

    hero.variables.cp_ai_shop_step = 2
    assert(plan.next_price(hero) == 44, "AI did not quote Breaker Blade with credit for the held Blade")
end

local function sorted_roles(roles)
    local copy = {}
    for _, role in ipairs(roles) do copy[#copy + 1] = role end
    table.sort(copy)
    return table.concat(copy, "+")
end

local function composition_names(team_size)
    local names = {}
    for _, comp in ipairs(plan.compositions[team_size]) do names[sorted_roles(comp)] = comp.weight end
    return names
end

-- Draft many simulated teams. Each team must match a listed composition, and
-- the heaviest composition must be the most common one.
local function check_draft()
    local roster = {}
    for id in pairs(plan.roles) do roster[#roster + 1] = id end
    table.sort(roster)
    for team_size = 1, 3 do
        local names, counts = composition_names(team_size), {}
        for _ = 1, 300 do
            local available, roles, comp = {}, {}, nil
            for _, id in ipairs(roster) do available[#available + 1] = id end
            for _ = 1, team_size do
                comp = plan.composition(team_size, roles, comp)
                local id = plan.pick(comp, roles, available)
                roles[#roles + 1] = plan.roles[id]
                for i, other in ipairs(available) do
                    if other == id then table.remove(available, i); break end
                end
            end
            local name = sorted_roles(roles)
            assert(names[name], "AI drafted a team outside the compositions: " .. name)
            counts[name] = (counts[name] or 0) + 1
        end
        local best, best_weight, most = nil, -1, nil
        for name, weight in pairs(names) do
            if weight > best_weight then best, best_weight = name, weight end
        end
        for name, count in pairs(counts) do
            if not most or count > counts[most] then most = name end
        end
        wesnoth.log("warn", string.format("Hero AI draft %dv%d: most common %s (%d of 300)",
            team_size, team_size, most, counts[most]))
        assert(most == best, "AI draft favors " .. most .. " over " .. best)
    end
    local function lanes(types)
        local slots, result = {}, {}
        for i, type in ipairs(types) do slots[i] = { side = 2 * i - 1, type = type } end
        for i, slot in ipairs(slots) do result[i] = plan.lane_in(slots, slot.side) end
        return table.concat(result, ",")
    end
    local cases = {
        { { "CP_Hero_Vanguard", "CP_Hero_Archer", "CP_Hero_General" }, "south,north,north" },
        { { "CP_Hero_Archer", "CP_Hero_Lightkeeper", "CP_Hero_Shieldbearer" }, "north,north,south" },
        { { "CP_Hero_Archer", "CP_Hero_Frostcaller", "CP_Hero_Rider" }, "north,north,south" },
        { { "CP_Hero_Archer", "CP_Hero_General" }, "north,south" },
        { { "CP_Hero_Archer" }, "north" },
    }
    for _, case in ipairs(cases) do
        local got = lanes(case[1])
        assert(got == case[2], "Lane split for " .. table.concat(case[1], ",") .. " is " .. got .. ", want " .. case[2])
    end
end

-- The live 3v3 draft must give each team a listed composition and split the
-- lanes two and one.
local function check_live_draft()
    local names = composition_names(3)
    for _, team in ipairs { "sw", "ne" } do
        local roles, north, line = {}, 0, {}
        for _, side in ipairs(SIDES) do
            if wesnoth.sides[side].team_name == team then
                local unit = assert(hero_of(side), "Missing hero on side " .. side)
                local lane = plan.lane(side)
                roles[#roles + 1] = plan.roles[unit.type]
                if lane == "north" then north = north + 1 end
                line[#line + 1] = string.format("%s %s %s", unit.type, plan.roles[unit.type], lane)
            end
        end
        wesnoth.log("warn", "Hero AI team " .. team .. ": " .. table.concat(line, "; "))
        assert(names[sorted_roles(roles)], "AI team " .. team .. " drafted " .. sorted_roles(roles))
        assert(north == 2, "AI team " .. team .. " did not send two heroes north")
    end
end

function wesnoth.wml_actions.cp_test_hero_ai_end_turn()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side > 6 then return end
    local status = wml.variables.cp_test_hero_ai or {}
    local hero = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
    if turn == 1 then
        if side == 1 then
            check_plans()
            check_plan_slots()
            check_full_inventory_quote()
            check_draft()
        end
        if side == 6 then check_live_draft() end
        assert(plan.active(side), "Side " .. side .. " is not an active AI hero")
        for ai_cfg in wml.child_range(wesnoth.sides[side].__cfg, "ai") do
            for stage in wml.child_range(ai_cfg, "stage") do
                assert(stage.id ~= "main_loop", "The stock RCA loop still controls the hero")
            end
        end
        local list = plan.items[hero.type]
        assert(shop.inventory(hero)[1] == list[1], "AI hero did not buy its opener on turn 1")
        status["opener_" .. side] = hero.variables.cp_ai_shop_step
    end
    if hero then
        local fountain = wesnoth.current.map.special_locations[wesnoth.sides[side].team_name .. "_fountain"]
        if wesnoth.map.distance_between(hero.x, hero.y, fountain.x, fountain.y) > 2 then
            status["outside_" .. side] = (status["outside_" .. side] or 0) + 1
        end
    end
    wml.variables.cp_test_hero_ai = status
    if turn ~= CHECK_TURN or side ~= 6 then return end
    -- Lane fights and fog make one hero's income vary, so check purchases,
    -- ranks and last hits for each team, and the build and lane play per hero.
    local bought, ranked, last_hits = { sw = 0, ne = 0 }, { sw = 0, ne = 0 }, { sw = 0, ne = 0 }
    for _, check_side in ipairs(SIDES) do
        local unit = assert(hero_of(check_side), "Missing hero on side " .. check_side)
        local team = wesnoth.sides[check_side].team_name
        local row = wml.variables["cp_scoreboard.slot_" .. check_side]
        local step = unit.variables.cp_ai_shop_step or 0
        wesnoth.log("warn", string.format("Hero AI side %d: %s rank %d, shop step %d, gold %d, last hits %d, kills %d, deaths %d",
            check_side, unit.type, progression.hero_rank(unit), step, wesnoth.sides[check_side].gold,
            row.last_hits, row.kills, row.deaths))
        bought[team] = bought[team] + step - status["opener_" .. check_side]
        if progression.hero_rank(unit) >= 2 then ranked[team] = ranked[team] + 1 end
        last_hits[team] = last_hits[team] + row.last_hits
        check_build(unit)
        assert((status["outside_" .. check_side] or 0) >= 15, "AI hero stayed at the fountain")
    end
    -- Siege progress for balance reviews. The match can end before this turn.
    for _, team in ipairs { "sw", "ne" } do
        local standing = {}
        for _, unit in ipairs(wesnoth.units.find_on_map { side = team == "sw" and 7 or 8,
            type = "CP_Outer_Tower,CP_Inner_Tower,CP_Base_Tower,CP_Barracks,CP_Crownstone" }) do
            standing[#standing + 1] = string.format("%s %d/%d", unit.id, unit.hitpoints, unit.max_hitpoints)
        end
        table.sort(standing)
        wesnoth.log("warn", "Hero AI structures " .. team .. ": " .. table.concat(standing, ", "))
    end
    for _, team in ipairs { "sw", "ne" } do
        assert(bought[team] >= 2, "AI team " .. team .. " bought too little after the openers")
        assert(ranked[team] >= 2, "AI team " .. team .. " did not rank up")
        assert(last_hits[team] >= 12, "AI team " .. team .. " did not last-hit creeps")
    end
    wml.variables.cp_test_hero_ai = nil
    wesnoth.log("warn", "Crownstone hero AI test passed")
end
