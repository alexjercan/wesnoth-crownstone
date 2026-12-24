-- Checks that six AI-controlled heroes play a 3v3 match: shop, upgrade, farm and leave the fountain.
local shop = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop.lua")
local plan = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_ai_plan.lua")
local ai_state = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_ai_state.lua")
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local CHECK_TURN = 45 -- Match HERO_AI_TURNS in scripts/smoke_test.py.
local SIDES = { 1, 2, 3, 4, 5, 6 }
-- A team can win before CHECK_TURN. Extra Crownstone HP keeps the match open.
local EXTRA_HP = 5000

local function hero_of(side)
    local hero = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
    if hero then return hero end
    -- A dead hero waits for respawn as a stored unit.
    local stored = wml.variables["cp_respawn_" .. side .. ".unit"]
    return stored and wesnoth.units.create(stored)
end

-- The hero took its picks in its guide's order. A branch rank can lag behind the
-- order only when a later pick was not yet legal.
local function check_build(hero)
    local guide = assert(plan.guide(hero), "No AI guide for " .. hero.type)
    local order = guide.skills
    local rank, counts = progression.hero_rank(hero), {}
    for i = 1, rank do counts[order[i]] = (counts[order[i]] or 0) + 1 end
    for branch, count in pairs(counts) do
        assert(progression.rank(hero, branch) == count,
            string.format("%s did not follow its build order: %s rank %d, expected %d", hero.type, branch,
                progression.rank(hero, branch), count))
    end
end

-- Every flat item list through the if steps of a guide.
local function item_paths(steps)
    local result = { {} }
    for _, step in ipairs(steps) do
        local tails = { { step } }
        if type(step) ~= "string" then
            tails = item_paths(step.yes)
            for _, tail in ipairs(item_paths(step.no)) do tails[#tails + 1] = tail end
        end
        local extended = {}
        for _, prefix in ipairs(result) do
            for _, tail in ipairs(tails) do
                local copy = { table.unpack(prefix) }
                for _, id in ipairs(tail) do copy[#copy + 1] = id end
                extended[#extended + 1] = copy
            end
        end
        result = extended
    end
    return result
end

-- Every hero has guides. Each skill order names real branches, takes 21 picks
-- and stays within each branch's ranks. Every item path names real items, finds
-- a slot for each purchase, and ends with three finished items.
local function check_guides()
    for id, hero in pairs(progression.catalog) do
        local entry = assert(plan.guides.heroes[id], "No AI guides for " .. id)
        local limits = {}
        for _, branch in ipairs(hero.branches) do limits[branch.id] = #branch.ranks end
        for guide_id, guide in pairs(entry.guides) do
            local name, counts = id .. "/" .. guide_id, {}
            assert(#guide.skills == 21, name .. " skill order must have 21 picks")
            for _, branch in ipairs(guide.skills) do
                counts[branch] = (counts[branch] or 0) + 1
                assert(limits[branch] and counts[branch] <= limits[branch], name .. " has an invalid pick: " .. branch)
            end
            for _, list in ipairs(item_paths(guide.items)) do
                local slots = {}
                for _, item_id in ipairs(list) do
                    local item, needed = assert(shop.catalog.by_id[item_id], name .. " lists an unknown item: " .. item_id), {}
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
                    assert(destination, name .. " has no free slot for " .. item_id)
                    slots[destination] = item_id
                end
                for i = 1, 3 do
                    local held = assert(slots[i], name .. " ends with an empty slot")
                    assert(shop.catalog.by_id[held].recipe, name .. " ends with a component: " .. held)
                end
            end
        end
    end
end

local function check_full_inventory_quote()
    local hero = wesnoth.units.create { type = "CP_Hero_Javelineer", side = 1, random_traits = false }
    hero.variables.cp_ai_guide = "skirmisher"
    hero.variables.cp_shop_inventory = {
        slot1 = "cp254-blade", slot2 = "cp254-wooden-shield", slot3 = "cp254-wooden-shield",
    }
    local shield = shop.catalog.by_id["cp254-wooden-shield"]
    assert(plan.next_price(hero) == shop.quote(hero, "cp254-blade").net_price - shop.sale_value(shield),
        "AI did not quote a purchase that sells a spare item")

    hero.variables.cp_ai_shop_step = 2
    assert(plan.next_price(hero) == 44, "AI did not quote Breaker Blade with credit for the held Blade")

    -- No spare item: the hero skips Keen Fang and Duelist's Edge and saves for Stormfang.
    hero.variables.cp_shop_inventory = {
        slot1 = "cp254-breaker-blade", slot2 = "cp254-ironclad-greaves", slot3 = "cp254-twinfang-blade",
    }
    hero.variables.cp_ai_shop_step, hero.variables.cp_ai_choices = 6, "1=no;"
    assert(plan.next_item(hero) == "cp254-keen-fang", "The skirmisher path changed; update this case")
    assert(plan.next_price(hero) == shop.quote(hero, "cp254-stormfang-blade").net_price,
        "A full inventory hid the price of the next recipe")

    -- The held Blade is part of Breaker Blade, so the hero does not sell it for a Padded Vest.
    hero.variables.cp_shop_inventory = {
        slot1 = "cp254-blade", slot2 = "cp254-ironclad-greaves", slot3 = "cp254-twinfang-blade",
    }
    hero.variables.cp_ai_shop_step = 1
    assert(plan.next_price(hero) == shop.quote(hero, "cp254-breaker-blade").net_price,
        "AI planned to sell a component of its next recipe")
end

-- A saved hero with an older item path finds its place from the items it holds.
local function check_path_change()
    local entry = plan.guides.heroes.CP_Hero_Javelineer.guides.skirmisher
    local original = entry.items
    local function resync(items, held, step)
        entry.items = items
        local hero = wesnoth.units.create { type = "CP_Hero_Javelineer", side = 1, random_traits = false }
        local slots = {}
        for i, id in ipairs(held) do slots["slot" .. i] = "cp254-" .. id end
        hero.variables.cp_ai_guide, hero.variables.cp_ai_shop_step = "skirmisher", step
        hero.variables.cp_shop_inventory = slots
        plan.resync(hero)
        local first = plan.next_item(hero)
        plan.resync(hero)
        assert(plan.next_item(hero) == first, "A second resync moved the hero")
        return first and first:gsub("^cp254%-", ""), hero.variables.cp_ai_shop_step, hero
    end
    local function same(got, expected, message)
        assert(got == expected, message .. ": expected " .. tostring(expected) .. ", got " .. tostring(got))
    end
    local blade, breaker, shield = "cp254-blade", "cp254-breaker-blade", "cp254-wooden-shield"
    same(resync({ blade, breaker, shield }, { "blade" }, 1), "breaker-blade", "Kept component")
    same(resync({ blade, breaker, shield }, { "breaker-blade" }, 2), "wooden-shield", "Finished recipe")
    -- The recipe moved behind the boots: buy the boots, then nothing twice.
    local item, _, hero = resync({ "cp254-fleetstep-boots", blade, breaker }, { "breaker-blade" }, 2)
    same(item, "fleetstep-boots", "Reordered path")
    hero.variables.cp_ai_shop_step = 1
    same(plan.next_item(hero), nil, "Held items bought again")
    same(resync({ shield, blade, breaker }, { "blade", "blade" }, 9), "breaker-blade", "Sold component bought again")
    same(resync({ blade, { node = 1, cond = "ahead", yes = { shield }, no = { breaker } }, blade },
        { "breaker-blade" }, 2), "blade", "Branch of a held item")
    -- The Cloak inside a Spellguard Cloak is not the separate Cloak of the yes branch.
    local cloak, guard, boots = "cp254-cloak", "cp254-spellguard-cloak", "cp254-marching-boots"
    local branches = { guard, { node = 1, cond = "ahead", yes = { cloak, breaker }, no = { boots, "cp254-ironclad-greaves" } } }
    same(resync(branches, { "spellguard-cloak", "marching-boots" }, 2), "ironclad-greaves", "Component inside a recipe")
    same(resync({ blade }, {}, 0), "blade", "Fresh hero")
    -- Recipes count each copy of an ingredient, and full slots never cost a listed item.
    for id, item in pairs(shop.catalog.by_id) do
        for _, ingredient in ipairs(item.recipe and item.recipe.ingredients or {}) do
            local path = {}
            for _ = 1, ingredient.count do path[#path + 1] = ingredient.id end
            path[#path + 1] = id
            same(resync(path, { (id:gsub("^cp254%-", "")) }, #path), nil, "Finished " .. id)
        end
    end
    entry.items = original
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

-- The lane tree: defend the base first, then an unguarded lane under hard push
-- while the own lane is calm, then push an open enemy base when ahead.
local function check_lane_tree()
    local function action(features)
        local full = { lane_pressure = 0, other_pressure = 0, other_allies = 0, base_pressure = 0,
            enemy_barracks_lost = 0, gold_lead = 0 }
        for name, value in pairs(features) do full[name] = value end
        full.other_need = full.other_pressure - 3 * full.other_allies
        return plan.lane_action(full)
    end
    local cases = {
        { {}, "stay" },
        { { base_pressure = 3 }, "defend_base" },
        { { base_pressure = 3, other_pressure = 9 }, "defend_base" },
        { { other_pressure = 4 }, "defend_other" },
        { { other_pressure = 4, other_allies = 1 }, "stay" },
        { { other_pressure = 7, other_allies = 1 }, "defend_other" },
        { { other_pressure = 4, lane_pressure = 2 }, "stay" },
        { { enemy_barracks_lost = 1, gold_lead = 30 }, "group_push" },
        { { enemy_barracks_lost = 1, gold_lead = 10 }, "stay" },
    }
    for _, case in ipairs(cases) do
        local got = action(case[1])
        assert(got == case[2], "Lane tree chose " .. got .. ", want " .. case[2])
    end
end

-- Live lane features: two enemy creeps beside the other lane's front tower add
-- 2 to other_pressure. The creeps are removed again in the same event.
local function check_lane_features(side)
    local home = plan.home_lane(side)
    local other = home == "north" and "south" or "north"
    local team = wesnoth.sides[side].team_name
    local foe_side = team == "sw" and 8 or 7
    local creep_type = team == "sw" and "CP_NE_Creep_0" or "CP_SW_Creep_0"
    local tower
    for _, kind in ipairs { "outer_tower", "inner_tower", "gate", "base_tower" } do
        tower = tower or wesnoth.units.get(team .. "_" .. other .. "_" .. kind)
    end
    assert(tower, "No front tower in the " .. other .. " lane")
    local before = ai_state.lane_features(side, home, plan.lane).other_pressure
    local spawned = {}
    for i = 1, 2 do
        local unit = wesnoth.units.create { type = creep_type, side = foe_side, random_traits = false }
        local x, y = wesnoth.paths.find_vacant_hex(tower.x, tower.y, unit)
        unit.variables.cp_lane = other
        wesnoth.units.to_map(unit, x, y)
        spawned[i] = unit
    end
    local after = ai_state.lane_features(side, home, plan.lane)
    for _, unit in ipairs(spawned) do unit:erase() end
    assert(after.other_pressure - before >= 2,
        string.format("Lane pressure did not rise: %d before, %d after", before, after.other_pressure))
    local features = { lane_pressure = 0, other_pressure = after.other_pressure + 2, other_allies = 0,
        other_need = after.other_pressure + 2,
        base_pressure = 0, enemy_barracks_lost = 0, gold_lead = 0 }
    assert(plan.lane_action(features) == "defend_other", "AI did not switch lanes to defend")
    wesnoth.log("warn", string.format("Hero AI lane check: other_pressure %d -> %d, action defend_other",
        before, after.other_pressure))
end

function wesnoth.wml_actions.cp_test_hero_ai_end_turn()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side > 6 then return end
    local status = wml.variables.cp_test_hero_ai or {}
    local hero = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
    if turn == 1 then
        if side == 1 then
            for _, unit in ipairs(wesnoth.units.find_on_map { type = "CP_Crownstone" }) do
                unit:add_modification("object", { id = "cp_test_hp", wml.tag.effect { apply_to = "hitpoints",
                    increase_total = EXTRA_HP, increase = EXTRA_HP } })
            end
            check_guides()
            check_path_change()
            check_full_inventory_quote()
            check_lane_tree()
            check_draft()
        end
        if side == 6 then check_live_draft() end
        assert(plan.active(side), "Side " .. side .. " is not an active AI hero")
        for ai_cfg in wml.child_range(wesnoth.sides[side].__cfg, "ai") do
            for stage in wml.child_range(ai_cfg, "stage") do
                assert(stage.id ~= "main_loop", "The stock RCA loop still controls the hero")
            end
        end
    end
    -- The guide waits until every hero is drafted. The opener follows on turn 1
    -- for the last side to draft and on turn 2 for the others.
    if turn == 2 and side == 1 then check_lane_features(side) end
    if turn == 2 and hero then
        assert(plan.guide(hero), "AI hero has no guide on turn 2")
        local list = plan.items(hero)
        assert(shop.inventory(hero)[1] == list[1], "AI hero did not buy its guide opener by turn 2")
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
        wesnoth.log("warn", string.format("Hero AI side %d: %s guide %s, rank %d, shop step %d, gold %d, last hits %d, kills %d, deaths %d",
            check_side, unit.type, unit.variables.cp_ai_guide, progression.hero_rank(unit), step, wesnoth.sides[check_side].gold,
            row.last_hits, row.kills, row.deaths))
        bought[team] = bought[team] + step - status["opener_" .. check_side]
        if progression.hero_rank(unit) >= 2 then ranked[team] = ranked[team] + 1 end
        last_hits[team] = last_hits[team] + row.last_hits
        check_build(unit)
        assert((status["outside_" .. check_side] or 0) >= 15, "AI hero stayed at the fountain")
    end
    -- Siege progress for balance reviews.
    -- Destroyed structures are gone, so the share uses the full starting HP.
    local full = 0
    for type, count in pairs { CP_Outer_Tower = 2, CP_Inner_Tower = 2, CP_Barracks_Gate = 2, CP_Base_Tower = 2, CP_Barracks = 2,
        CP_Crownstone = 1 } do
        full = full + count * wesnoth.unit_types[type].max_hitpoints
    end
    local share = {}
    for _, team in ipairs { "sw", "ne" } do
        local standing, hp = {}, 0
        for _, unit in ipairs(wesnoth.units.find_on_map { side = team == "sw" and 7 or 8,
            type = "CP_Outer_Tower,CP_Inner_Tower,CP_Barracks_Gate,CP_Base_Tower,CP_Barracks,CP_Crownstone" }) do
            local extra = unit.type == "CP_Crownstone" and EXTRA_HP or 0
            local left = math.max(0, unit.hitpoints - extra)
            standing[#standing + 1] = string.format("%s %d/%d", unit.id, left, unit.max_hitpoints - extra)
            hp = hp + left
        end
        share[team] = hp / full
        table.sort(standing)
        wesnoth.log("warn", "Hero AI structures " .. team .. ": " .. table.concat(standing, ", "))
    end
    -- Training label for scripts/train_ai_trees.py: structure HP share lead
    -- plus a small term for the hero kill lead.
    local kills = { sw = 0, ne = 0 }
    for _, check_side in ipairs(SIDES) do
        local team = wesnoth.sides[check_side].team_name
        kills[team] = kills[team] + wml.variables["cp_scoreboard.slot_" .. check_side].kills
    end
    local score = share.sw - share.ne + 0.02 * (kills.sw - kills.ne)
    wesnoth.log("warn", string.format("Hero AI result team sw score %.3f", score))
    wesnoth.log("warn", string.format("Hero AI result team ne score %.3f", -score))
    for _, team in ipairs { "sw", "ne" } do
        assert(bought[team] >= 2, "AI team " .. team .. " bought too little after the openers")
        assert(ranked[team] >= 2, "AI team " .. team .. " did not rank up")
        assert(last_hits[team] >= 12, "AI team " .. team .. " did not last-hit creeps")
    end
    wml.variables.cp_test_hero_ai = nil
    wesnoth.log("warn", "Crownstone hero AI test passed")
end
