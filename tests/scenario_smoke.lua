-- Extra event actions for the throwaway scenario assembled by smoke_test.py.
local actions = wesnoth.wml_actions
local units = wesnoth.units
local tag = wml.tag
local starting_positions = {}
local defeated_hero

local function creeps(side, lane, wave)
    local found = {}
    for _, unit in ipairs(units.find_on_map { side = side }) do
        if unit.variables.cp_lane == lane and unit.variables.cp_wave == wave then
            found[#found + 1] = unit
        end
    end
    return found
end

local function check_wave(side, lane, wave, expected)
    local counts = { [0] = 0, [1] = 0, [2] = 0 }
    local ranged = { [0] = 0, [1] = 0, [2] = 0 }
    for _, unit in ipairs(creeps(side, lane, wave)) do
        counts[unit.level] = counts[unit.level] + 1
        assert(#unit.attacks == 1, "A creep must specialize in one attack range")
        if unit.attacks[1].range == "ranged" then ranged[unit.level] = ranged[unit.level] + 1 end
    end
    local first_tier = true
    for level = 0, 2 do
        assert(counts[level] == expected[level + 1], string.format(
            "Side %d %s wave %d: expected %d level %d creeps, got %d",
            side, lane, wave, expected[level + 1], level, counts[level]))
        local archers = first_tier and counts[level] > 0 and 2 or 0
        assert(ranged[level] == archers, "Incorrect melee/ranged wave mix")
        if counts[level] > 0 then first_tier = false end
    end
end

local function hero(side)
    local unit = assert(units.find_on_map { side = side, canrecruit = true }[1], "Missing hero on side " .. side)
    assert(unit.type:match("^CP_Hero_") and unit.variables.cp_hero, "Hero era or setup not applied")
    return unit
end

local function kill_as(id, killer)
    actions.kill { id = id, fire_event = true, tag.secondary_unit { id = killer.id } }
end

local function is_protected(id)
    return assert(units.get(id), "Missing protected objective: " .. id).status.invulnerable
end

local function breach_lane(prefix, killer)
    local outer, inner, barracks = prefix .. "_outer_tower", prefix .. "_inner_tower", prefix .. "_barracks"
    assert(not is_protected(outer) and is_protected(inner) and is_protected(barracks))
    kill_as(outer, killer)
    assert(not is_protected(inner) and is_protected(barracks), "Outer tower unlocked the wrong objectives")
    kill_as(inner, killer)
    assert(not is_protected(barracks), "Inner tower did not unlock its barracks")
end

local function kill_guards(killer)
    assert(not is_protected("ne_north_base_tower") and not is_protected("ne_south_base_tower"),
        "Breaching either lane must unlock both guards")
    assert(is_protected("ne_crownstone"), "Lane breach unlocked the Crownstone before both guards fell")
    kill_as("ne_north_base_tower", killer)
    assert(is_protected("ne_crownstone"), "A single remaining guard must protect the Crownstone")
    kill_as("ne_south_base_tower", killer)
    assert(not is_protected("ne_crownstone"), "Both fallen guards must expose the Crownstone")
    assert(units.get("ne_north_barracks") and units.get("ne_south_barracks"), "Barracks are optional")
end

local function has_respawn_statue(side)
    local loc = wesnoth.current.map.special_locations[tostring(side)]
    for _, item in ipairs(wesnoth.interface.get_items(loc.x, loc.y)) do
        if item.name == "cp_respawn_" .. side then
            assert(item.image:find("~GS()", 1, true), "Respawn statue is not gray")
            return true
        end
    end
    return false
end

local heal_tests = {
    [2] = { 20, 20, 12 }, -- Open ground: +2 HP.
    [3] = { 8, 27, 14 }, -- Exactly three hexes from the protected inner tower.
    [4] = { 4, 38, 18 }, -- Fountain: +8 HP.
}

local function aura_creep(id, x, y, hp)
    local unit = units.create { type = "CP_SW_Creep_0", id = id, side = 7, random_traits = false, hitpoints = hp }
    unit.variables.cp_lane = "north"
    units.to_map(unit, x, y)
end

function actions.cp_test_before_refresh()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side == 1 and heal_tests[turn] then
        local unit = hero(side)
        local x, y = table.unpack(heal_tests[turn])
        units.to_map(unit, x, y)
        unit.hitpoints = 10
    elseif side == 7 and turn == 2 then
        assert(is_protected("sw_north_inner_tower"), "Healing test requires a protected inner tower")
        aura_creep("friendly_edge", 8, 27, 10)
        aura_creep("outside_edge", 8, 28, 10)
        for _, lane in ipairs { "north", "south" } do
            local guard = units.get("ne_" .. lane .. "_base_tower")
            assert(wesnoth.map.distance_between(34, 7, guard.x, guard.y) <= 3, "Invalid overlap fixture")
        end
        aura_creep("enemy_overlap", 34, 7, 16)
        aura_creep("enemy_lethal", 33, 6, 8)
        assert(is_protected("ne_south_inner_tower"), "Damage test requires a protected inner tower")
        aura_creep("enemy_protected", 33, 19, 20)
    end
end

local function check_sprite(unit)
    local width, height = filesystem.image_size(unit.__cfg.image)
    assert(width and width > 0 and height and height > 0, "Missing sprite for " .. unit.type)
end

local function check_hero_roles()
    for _, name in ipairs {
        "Vanguard", "Archer", "Pyromancer", "Shieldbearer", "Duelist", "Rider",
        "Javelineer", "Arbalist", "Frostcaller", "Mender",
    } do
        check_sprite(units.create { type = "CP_Hero_" .. name, random_traits = false })
    end
    local vanguard = units.create { type = "CP_Hero_Vanguard", random_traits = false }
    local archer = units.create { type = "CP_Hero_Archer", random_traits = false }
    local pyromancer = units.create { type = "CP_Hero_Pyromancer", random_traits = false }
    assert(#vanguard.attacks == 1 and vanguard.attacks[1].range == "melee")
    assert(#archer.attacks == 2 and #pyromancer.attacks == 2)
    assert(archer.attacks[1].range == "melee" and archer.attacks[2].range == "ranged")
    assert(pyromancer.attacks[1].range == "melee" and pyromancer.attacks[2].range == "ranged")
    assert(archer.attacks[1].damage * archer.attacks[1].number > pyromancer.attacks[1].damage * pyromancer.attacks[1].number)
    assert(pyromancer.attacks[2].damage > archer.attacks[2].damage)
end

function actions.cp_test_refresh()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side <= 2 then
        local unit = hero(side)
        if turn == 1 then
            local expected = side == 1 and "CP_Hero_Mender" or "CP_Hero_Frostcaller"
            assert(unit.type == expected, "Selected hero not placed: " .. unit.type)
            if side == 1 then check_hero_roles() end
        end
        if side == 2 and turn == 2 then
            assert(unit.id == defeated_hero and unit.experience == 6 and unit.hitpoints == unit.max_hitpoints,
                "Respawn did not restore the hero, XP, and full HP")
            local spawn = wesnoth.current.map.special_locations["2"]
            assert(unit.x == spawn.x and unit.y == spawn.y and not has_respawn_statue(2),
                "Respawn did not use the fountain spawn or clear its statue")
        elseif side == 1 and heal_tests[turn] then
            assert(unit.hitpoints == heal_tests[turn][3], "Incorrect hero regeneration on turn " .. turn)
            local spawn = wesnoth.current.map.special_locations["1"]
            if unit.x ~= spawn.x or unit.y ~= spawn.y then units.to_map(unit, spawn.x, spawn.y) end
        end
        unit.moves = 0
        unit.attacks_left = 0
        return
    end
    if side < 7 then return end
    if turn == 1 then
        local player = side - 6
        local team = side == 7 and "sw" or "ne"
        local enemy = side == 7 and "ne" or "sw"
        local map = wesnoth.current.map
        for _, lane in ipairs { "north", "south" } do
            local outer = map.special_locations[team .. "_" .. lane .. "_outer_tower"]
            local bend = map.special_locations[lane .. "_bend"]
            assert(not wesnoth.sides.is_fogged(player, outer), "A player cannot see their own outer tower")
            assert(not wesnoth.sides.is_fogged(player, bend), "A player cannot see the lane ford")
        end
        for _, p in ipairs { { 6, 20 }, { 22, 35 } } do
            local x, y = table.unpack(p)
            if side == 8 then x, y = 41 - x, 41 - y end
            assert(not wesnoth.sides.is_fogged(player, x, y), "A gap in allied lane vision at " .. x .. "," .. y)
        end
        for _, p in ipairs { { 16, 24 }, { 17, 23 }, { 20, 20 } } do
            local x, y = table.unpack(p)
            if side == 8 then x, y = 41 - x, 41 - y end
            assert(wesnoth.sides.is_fogged(player, x, y), "Home forest exposed without scouting at " .. x .. "," .. y)
        end
        assert(wesnoth.sides.is_fogged(player, map.special_locations[enemy .. "_crownstone"]), "Enemy base exposed")
        for _, name in ipairs { "fountain", "shop", "crownstone", "north_base_tower", "south_base_tower" } do
            assert(not wesnoth.sides.is_fogged(player, map.special_locations[team .. "_" .. name]), "Home base has fog")
        end
        for i = 3, 6 do assert(#units.find_on_map { side = i } == 0, "Empty slot received a hero") end
        local roster = units.find_on_map { side = side }
        assert(#roster == 19, "Expected nine structures and ten creeps")
        for _, unit in ipairs(roster) do
            check_sprite(unit)
            if unit.type:match("_Tower$") then
                assert(unit.max_moves == 0 and #unit.attacks == 0, "Aura towers must not retaliate")
            elseif unit.type == "CP_Crownstone" then
                assert(unit.max_moves == 0 and #unit.attacks == 2, "Crownstone lost its retaliation")
            end
        end
        for _, lane in ipairs { "north", "south" } do
            check_wave(side, lane, 1, { 5, 0, 0 })
            for _, unit in ipairs(creeps(side, lane, 1)) do starting_positions[unit.id] = { unit.x, unit.y } end
        end
    elseif turn == 2 then
        check_wave(side, "north", 2, { 0, 0, 0 })
        if side == 7 then
            assert(units.get("friendly_edge").hitpoints == 14, "An allied creep at radius 3 did not heal")
            assert(units.get("outside_edge").hitpoints == 10, "Tower healed a creep outside radius 3")
            assert(units.get("enemy_overlap").hitpoints == 8, "Overlapping towers should deal a single 8 HP pulse")
            assert(not units.get("enemy_lethal"), "Tower pulse was not lethal to a second enemy")
            assert(units.get("enemy_protected").hitpoints == 12, "A protected enemy inner tower did not pulse")
            for _, id in ipairs { "friendly_edge", "outside_edge", "enemy_overlap", "enemy_protected" } do
                units.get(id):erase()
            end
            local killer = hero(1)
            kill_guards(killer)
            kill_as("ne_north_barracks", killer)
        end
    elseif turn == 6 and side == 7 then
        check_wave(7, "north", 2, { 0, 5, 0 })
        check_wave(7, "south", 2, { 5, 0, 0 })
        local killer = hero(1)
        breach_lane("ne_south", killer)
        kill_as("ne_south_barracks", killer)
    elseif turn == 21 then
        local expected = side == 7 and { 0, 0, 6 } or { 5, 1, 0 }
        check_wave(side, "north", 5, expected)
        check_wave(side, "south", 5, expected)
        if side == 8 then
            kill_as("ne_crownstone", hero(1))
            assert(wesnoth.scenario.end_level_data, "Crownstone death did not end the game")
            wesnoth.log("warn", "Crownstone Pass smoke test passed")
        end
    end
end

function actions.cp_test_end_turn()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side < 7 or turn > 20 then return end
    if turn == 1 then
        for _, lane in ipairs { "north", "south" } do
            local bend = wesnoth.current.map.special_locations[lane .. "_bend"]
            local advanced = false
            for _, unit in ipairs(creeps(side, lane, 1)) do
                local start = starting_positions[unit.id]
                local before = wesnoth.map.distance_between(start[1], start[2], bend[1], bend[2])
                local after = wesnoth.map.distance_between(unit.x, unit.y, bend[1], bend[2])
                if after < before then advanced = true end
            end
            assert(advanced, "Creeps did not advance toward the " .. lane .. " bend, side " .. side)
        end
        if side == 8 then
            local killer, opponent = hero(1), hero(2)
            local gold = wesnoth.sides[1].gold
            kill_as(creeps(8, "north", 1)[1].id, killer)
            assert(wesnoth.sides[1].gold == gold + 5, "Creep bounty not paid")
            defeated_hero = opponent.id
            opponent.experience = 6
            kill_as(opponent.id, killer)
            assert(wesnoth.sides[1].gold == gold + 25 and not units.get(defeated_hero), "Hero death or bounty failed")
            assert(has_respawn_statue(2) and wml.variables["cp_respawn_2.turn"] == 2,
                "Dead hero did not leave a statue with the expected respawn turn")
            assert(is_protected("ne_north_base_tower") and is_protected("ne_south_base_tower"), "Base guards start protected")
            breach_lane("ne_north", killer)
            assert(is_protected("ne_crownstone"), "A single lane breach bypassed the base guards")
            assert(is_protected("ne_south_inner_tower") and is_protected("ne_south_barracks"),
                "Breaching one lane exposed the other")
        end
    end
    -- Keep this test deterministic after verifying real lane AI movement.
    for _, unit in ipairs(units.find_on_map { side = side }) do
        if unit.variables.cp_lane then unit:erase() end
    end
end
