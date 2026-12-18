-- Extra event actions for the throwaway scenario assembled by smoke_test.py.
local actions = wesnoth.wml_actions
local units = wesnoth.units
local tag = wml.tag
local starting_positions = {}
local defeated_hero
local aura_defeated_hero
local pursuit_position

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
        if unit.attacks[1].range == "ranged" then
            ranged[unit.level] = ranged[unit.level] + 1
            if side == 7 and unit.level == 0 then
                local image = unit.__cfg.image
                assert(image == "units/human-peasants/woodsman.png", "Southwest level-0 archer must use the Woodsman sprite")
                local width, height = filesystem.image_size(image)
                assert(width == 72 and height == 72, "Could not load the Woodsman sprite")
            end
        end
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

local function kill_as(id, killer, bounty)
    local player = wesnoth.sides[killer.side]
    local gold = player.gold
    actions.kill { id = id, fire_event = true, tag.secondary_unit { id = killer.id } }
    if bounty then assert(player.gold == gold + bounty, "Wrong bounty for " .. id) end
end

local function is_protected(id)
    return assert(units.get(id), "Missing protected objective: " .. id).status.invulnerable
end

local function check_outline(aura_id, expected, radius)
    radius = radius or 3
    local center = wesnoth.current.map.special_locations[aura_id]
    local count = 0
    for _, hex in ipairs(wesnoth.map.find { x = center.x, y = center.y, radius = 4 }) do
        for _, item in ipairs(wesnoth.interface.get_items(hex.x, hex.y)) do
            if item.name == "cp_aura_" .. aura_id then
                assert(wesnoth.map.distance_between(center, hex) == radius, "Outline is not on the aura boundary")
                assert(not item.visible_in_fog, "Aura outline must respect fog")
                local width, height = filesystem.image_size(item.image)
                assert(width == 72 and height == 72, "Could not load a tower outline tile")
                count = count + 1
            end
        end
    end
    assert(count == expected, "Wrong number of outline tiles for " .. aura_id .. ": " .. count)
end

local function check_scenery(location, image)
    for _, item in ipairs(wesnoth.interface.get_items(location.x, location.y)) do
        if item.image == image then
            assert(not item.visible_in_fog, "Fountain scenery must respect fog")
            local width, height = filesystem.image_size(image)
            assert(width == 72 and height == 72, "Could not load fountain scenery")
            return
        end
    end
    error("Missing fountain scenery: " .. image)
end

local function breach_lane(prefix, killer)
    local outer, inner, barracks = prefix .. "_outer_tower", prefix .. "_inner_tower", prefix .. "_barracks"
    assert(not is_protected(outer) and is_protected(inner) and is_protected(barracks))
    kill_as(outer, killer, 25)
    assert(not is_protected(inner) and is_protected(barracks), "Outer tower unlocked the wrong objectives")
    kill_as(inner, killer, 25)
    assert(not is_protected(barracks), "Inner tower did not unlock its barracks")
end

local function kill_guards(killer)
    assert(not is_protected("ne_north_base_tower") and not is_protected("ne_south_base_tower"),
        "Breaching either lane must unlock both guards")
    assert(is_protected("ne_crownstone"), "Lane breach unlocked the Crownstone before both guards fell")
    kill_as("ne_north_base_tower", killer, 25)
    assert(is_protected("ne_crownstone"), "A single remaining guard must protect the Crownstone")
    kill_as("ne_south_base_tower", killer, 25)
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
    [2] = { 20, 20, 10 }, -- Combat hit resets recovery.
    [3] = { 8, 27, 11 }, -- First damage-free turn.
    [4] = { 4, 39, 20 }, -- Fountain boundary: +10 HP despite a hit.
    [9] = { 4, 40, 11 }, -- Just outside the fountain after respawn.
    [10] = { 20, 20, 12 },
    [11] = { 20, 20, 13 },
    [12] = { 20, 20, 15 },
    [13] = { 20, 20, 18 },
    [14] = { 20, 20, 18 }, -- Cap stays at 8.
    [15] = { 20, 20, 10 }, -- Damage resets even if HP was restored.
}

local function aura_creep(id, x, y, hp, side)
    side = side or 7
    local type_id = side == 7 and "CP_SW_Creep_0" or "CP_NE_Creep_0"
    local unit = units.create { type = type_id, id = id, side = side, random_traits = false }
    unit.max_hitpoints = math.max(unit.max_hitpoints, hp)
    unit.hitpoints = hp
    unit.variables.cp_lane = "north"
    units.to_map(unit, x, y)
end

function actions.cp_test_before_refresh()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side <= 2 and turn == 1 then
        local unit = assert(units.find_on_map { side = side, canrecruit = true }[1])
        assert(unit.type == "CP_Hero_Placeholder" and unit.max_moves == 0 and #unit.attacks == 0,
            "Active slot must have a blank starter before its draft")
    elseif side == 1 and heal_tests[turn] then
        local unit = hero(side)
        if turn >= 11 and turn <= 14 then
            assert(unit.hitpoints == heal_tests[turn - 1][3], "Native rest healing stacked with passive regeneration")
        end
        local x, y = table.unpack(heal_tests[turn])
        units.to_map(unit, x, y)
        unit.hitpoints = 10
        if turn == 2 or turn == 4 or turn == 15 then
            local foe = assert(units.get("ne_crownstone"))
            if turn == 4 then
                wesnoth.game_events.fire("defender hits", unit.x, unit.y, foe.x, foe.y)
            else
                wesnoth.game_events.fire("attacker hits", foe.x, foe.y, unit.x, unit.y)
            end
            assert(unit.variables.cp_took_damage, "Combat hit did not mark the damaged hero")
        end
    elseif side == 8 and turn == 7 then
        local unit = hero(1)
        aura_defeated_hero = unit.id
        units.to_map(unit, 33, 19)
        unit.hitpoints = 1
    elseif side == 1 and turn == 8 then
        local spawn = wesnoth.current.map.special_locations["1"]
        aura_creep("occupied_spawn", spawn.x, spawn.y, 20)
    elseif side == 7 and turn == 2 then
        assert(is_protected("sw_north_inner_tower"), "Healing test requires a protected inner tower")
        local outer = units.get("sw_south_outer_tower")
        local inner = units.get("sw_north_inner_tower")
        local guard = units.get("sw_south_base_tower")
        outer.hitpoints = outer.max_hitpoints - 3
        inner.hitpoints = inner.max_hitpoints - 1
        guard.hitpoints = guard.max_hitpoints - 4
        local enemy = hero(2)
        wesnoth.game_events.fire("attacker hits", enemy.x, enemy.y, outer.x, outer.y)
        assert(outer.variables.cp_took_damage, "Combat hit did not mark the tower")
        aura_creep("friendly_outer", 6, 14, 10)
        aura_creep("friendly_edge", 8, 27, 10)
        aura_creep("friendly_guard", 7, 35, 10)
        aura_creep("outside_edge", 8, 28, 10)
        aura_creep("enemy_overlap", 34, 7, 48)
        aura_creep("burn_target", 6, 15, 16, 8)
    elseif side == 8 and turn == 2 then
        for _, lane in ipairs { "north", "south" } do
            local guard = units.get("ne_" .. lane .. "_base_tower")
            assert(wesnoth.map.distance_between(34, 7, guard.x, guard.y) <= 3, "Invalid overlap fixture")
        end
        assert(units.get("enemy_overlap").hitpoints == 48, "Damage fired on the target's turn")
        aura_creep("enemy_lethal", 33, 6, 8)
        aura_creep("enemy_outer", 35, 29, 16)
        assert(is_protected("ne_south_inner_tower"), "Damage test requires a protected inner tower")
        aura_creep("enemy_protected", 33, 19, 30)
    elseif side == 7 and turn == 3 then
        local outer = units.get("sw_south_outer_tower")
        assert(outer.hitpoints == outer.max_hitpoints - 3, "Native rest healing stacked with tower recovery")
        local ally = hero(1)
        units.to_map(ally, 8, 27)
        ally.hitpoints = 12
        aura_creep("pursuit_test", 7, 23, 20)
        local enemy = hero(2)
        units.to_map(enemy, 7, 28)
        enemy.hitpoints = enemy.max_hitpoints
    end
end

local function check_sprite(unit)
    local width, height = filesystem.image_size(unit.__cfg.image)
    assert(width and width > 0 and height and height > 0, "Missing sprite for " .. unit.type)
end

local function check_terrain_parity()
    local map = wesnoth.current.map
    local probes = {}
    for _, type_id in ipairs { "CP_Hero_Vanguard", "CP_Hero_Rider", "CP_SW_Ranged_0", "CP_Base_Tower" } do
        probes[#probes + 1] = units.create { type = type_id, random_traits = false }
    end
    local different, ridges = 0, 0
    for y = 1, 40 do
        for x = 1, 40 do
            local loc = { x, y }
            local opposite = { 41 - x, 41 - y }
            local a, b = map[loc], map[opposite]
            if x - y >= 2 and (a == "Mm" or a == "Mm^Xm") then
                local ne = wesnoth.schedule.get_time_of_day(loc)
                local sw = wesnoth.schedule.get_time_of_day(opposite)
                assert(a == b and ne.id == sw.id and ne.lawful_bonus == sw.lawful_bonus,
                    "Dark ridges must keep mirrored terrain and combat modifiers")
                ridges = ridges + 1
            end
            if a ~= b then
                different = different + 1
                for _, unit in ipairs(probes) do
                    assert(unit:movement_on(a) == unit:movement_on(b) and unit:defense_on(a) == unit:defense_on(b)
                        and unit:vision_on(a) == unit:vision_on(b), "Themed terrain changed gameplay: " .. a .. " vs " .. b)
                end
            end
        end
    end
    assert(different > 200 and ridges > 50, "Expected a sizeable undead terrain variant with dark ridges")
end

local upgraded_upkeep
local phases = { "dawn", "morning", "afternoon", "dusk", "first_watch", "second_watch" }
local bonuses = { 0, 25, 25, 0, -25, -25 }
local function check_day_night(turn)
    local phase = (turn - 1) % #phases + 1
    local day = wesnoth.schedule.get_time_of_day(nil)
    assert(day.id == phases[phase] and day.lawful_bonus == bonuses[phase], "Wrong global phase on turn " .. turn)
    for _, spec in ipairs { { "cp_undead_bank", -37, -37, -22 }, { "cp_undead_ridges", -83, -77, -57 } } do
        local tod = wesnoth.schedule.get_time_of_day(spec[1])
        assert(tod.id == day.id and tod.lawful_bonus == day.lawful_bonus, "Themed bank is out of sync")
        assert(tod.red == day.red + spec[2] and tod.green == day.green + spec[3] and tod.blue == day.blue + spec[4],
            "Wrong lighting offset for " .. spec[1])
    end
    local map = wesnoth.current.map
    for player, team in ipairs { "sw", "ne" } do
        local tower = units.get(team .. "_south_outer_tower")
        if tower then assert(tower.vision == (phase >= 5 and 6 or 8), "Wrong tower vision on turn " .. turn) end
        local enemy = player == 1 and "ne" or "sw"
        if phase >= 5 then
            assert(wesnoth.sides.is_fogged(player, map.special_locations[enemy .. "_fountain"]),
                "Enemy fountain exposed at night")
        end
        for _, name in ipairs { "fountain", "fountain_spire_a", "fountain_spire_b", "crownstone" } do
            assert(not wesnoth.sides.is_fogged(player, map.special_locations[team .. "_" .. name]), "Home base has fog")
        end
    end
end

local function check_progression()
    local progression = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_progression.lua")
    local unit = units.create { type = "CP_Hero_Vanguard", random_traits = false }
    progression.initialize(unit)
    assert(unit.max_experience == 10 and unit.level == 1)
    assert(not progression.purchase(unit, "vitality"), "Bought an upgrade without XP")
    unit.experience = 700
    unit.hitpoints = 10
    for _ = 1, 4 do assert(progression.purchase(unit, "sweeping_spear")) end
    for _ = 1, 5 do assert(progression.purchase(unit, "conditioning")) end
    assert(unit.level == 1 and not progression.purchase(unit, "sweeping_spear"), "Early capstone unlocked")
    assert(progression.purchase(unit, "vitality") and unit.level == 2 and unit.max_experience == 30)
    assert(progression.purchase(unit, "sweeping_spear"), "Capstone locked after rank 10")
    for _ = 1, 4 do assert(progression.purchase(unit, "vitality")) end
    for _ = 1, 5 do assert(progression.purchase(unit, "mobility")) end
    assert(unit.level == 3 and unit.experience == 120 and unit.hitpoints == 10)
    assert(unit.max_hitpoints == 77 and unit.max_moves == 10 and unit.vision == 10,
        "Vitality, Strong and Mobility do not contribute their full rank bonuses")
    assert(unit:resistance_against("impact") == 0, "Conditioning was not applied to impact resistance")
    assert(not progression.purchase(unit, "brace"), "Bought an upgrade past rank 20")
    local restored = units.create(unit.__cfg)
    assert(restored.level == 3 and restored.experience == 120 and progression.hero_rank(restored) == 20)
    assert(progression.rank(restored, "sweeping_spear") == 5)
    local count = 0
    for trait in wml.child_range(wml.get_child(restored.__cfg, "modifications"), "trait") do
        if trait.id == "cp_upgrade_sweeping_spear" then
            assert(trait.name == "Sweeping Spear 5", "Wrong visible trait rank")
            count = count + 1
        end
    end
    assert(count == 1, "Old trait ranks were not replaced")
end

local function check_hero_combat()
    local progression = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_progression.lua")
    local traits = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_traits.lua")
    local combat = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_combat.lua")
    local function spawn(name, side, x, y)
        assert(not units.get(x, y), "Occupied combat fixture")
        local unit = units.create { type = "CP_Hero_" .. name, side = side, random_traits = false }
        unit.variables.cp_hero = true
        progression.initialize(unit)
        units.to_map(unit, x, y)
        return unit
    end
    local function buy(unit, id, ranks)
        unit.experience = 700
        for _ = 1, ranks do assert(progression.purchase(unit, id), "Cannot purchase " .. id) end
    end
    local x, y = 16, 24
    local next_hex = wesnoth.map.get_direction(x, y, "ne")
    local other = wesnoth.map.get_direction(x, y, "se")
    local general = spawn("General", 1, x, y)
    local shield = spawn("Shieldbearer", 1, next_hex.x, next_hex.y)
    local enemy = spawn("Pyromancer", 2, other.x, other.y)
    assert(shield:resistance_against("blade", false) == 40 and shield:resistance_against("blade", true) == 20)
    buy(shield, "conditioning", 5)
    assert(shield:resistance_against("blade", false) == 70, "Steadfast must double Conditioning when defending")
    assert(shield:resistance_against("pierce", false) == 70 and shield:resistance_against("fire", false) == -10
        and shield:resistance_against("cold", false) == 10, "Max Conditioning changed Shieldbearer's elemental counters")
    buy(general, "formation", 4)
    wesnoth.game_events.fire("pre attack", enemy.x, enemy.y, shield.x, shield.y)
    assert(shield:resistance_against("blade", false) == 80, "Formation must respect Steadfast's cap")
    assert(shield:resistance_against("fire", false) == 10, "Formation must cover Shieldbearer's fire weakness")
    wesnoth.game_events.fire("attack end", enemy.x, enemy.y, shield.x, shield.y)
    assert(shield:resistance_against("fire", false) == -10, "Formation did not clear after combat")
    assert(traits.auras(shield).leadership == 5)
    buy(general, "leadership", 4)
    local _, _, base = wesnoth.simulate_combat(shield, 1, enemy, 1)
    wesnoth.game_events.fire("pre attack", shield.x, shield.y, enemy.x, enemy.y)
    local _, _, buffed = wesnoth.simulate_combat(shield, 1, enemy, 1)
    assert(buffed.damage > base.damage, "Leadership did not modify the real weapon damage")
    wesnoth.game_events.fire("attack end", shield.x, shield.y, enemy.x, enemy.y)
    local _, _, cleared = wesnoth.simulate_combat(shield, 1, enemy, 1)
    assert(cleared.damage == base.damage, "Temporary combat buffs were not cleared")
    buy(shield, "shock", 1)
    local hp = shield.hitpoints
    wml.variables.damage_inflicted = 10
    wesnoth.game_events.fire("attacker hits", shield.x, shield.y, enemy.x, enemy.y)
    local _, _, shock = wesnoth.simulate_combat(shield, 1, enemy, 1)
    assert(shock.damage == base.damage + 1 and shield.hitpoints == hp, "Shock did not add damage after the first mace hit")
    wesnoth.game_events.fire("attacker misses", shield.x, shield.y, enemy.x, enemy.y)
    local _, _, reset = wesnoth.simulate_combat(shield, 1, enemy, 1)
    assert(reset.damage == base.damage, "Shock did not reset after a miss")
    buy(enemy, "ember_trail", 1)
    wesnoth.game_events.fire("attacker hits", enemy.x, enemy.y, shield.x, shield.y)
    wml.variables.damage_inflicted = nil
    assert(shield.variables.cp_burn_turns == 2, "Ember Trail did not add a turn of burning")
    combat.burn_turn(1)
    assert(shield.hitpoints == hp - 2 and shield.variables.cp_burn_turns == 1, "Burn must deal exactly 2 HP per turn")
    combat.burn_turn(1)
    assert(shield.hitpoints == hp - 4 and not shield.variables.cp_burn_turns, "Burn did not expire after two turns")
    general:erase()
    local support = spawn("Lightkeeper", 1, x, y)
    local heal, cleanse = traits.restoration(shield)
    assert(heal == 2 and not cleanse)
    buy(support, "restoration", 1)
    heal, cleanse = traits.restoration(shield)
    assert(heal == 2 and cleanse)
    shield.variables.cp_burn_turns = 2
    combat.burn_turn(1)
    assert(shield.hitpoints == hp - 4 and not shield.variables.cp_burn_turns, "Restoration cleanse did not prevent burn damage")
    shield:erase()
    enemy:erase()
    support:erase()

    local archer = spawn("Archer", 1, x, y)
    local first = spawn("Archer", 2, next_hex.x, next_hex.y)
    local second = spawn("Archer", 2, other.x, other.y)
    buy(archer, "chain_arrow", 4)
    buy(archer, "vitality", 5)
    buy(archer, "mobility", 1)
    buy(archer, "chain_arrow", 1)
    for _, foe in ipairs { first, second } do foe.max_hitpoints, foe.hitpoints = 150, 150 end
    wml.variables.damage_inflicted = 7
    wesnoth.game_events.fire("attacker hits", x, y, first.x, first.y)
    wml.variables.damage_inflicted = nil
    assert(first.hitpoints == 115 and second.hitpoints == 115, "Chain Arrow did not bounce ten times between two targets")
    first:erase()
    second:erase()
    archer:erase()

    local jav = spawn("Javelineer", 1, x, y)
    local target = spawn("Archer", 2, next_hex.x, next_hex.y)
    local _, _, _, retaliation = wesnoth.simulate_combat(target, 1, jav, 1)
    assert(retaliation.firststrike, "Set Javelin did not grant defensive First Strike")
    buy(jav, "kite", 4)
    jav.moves, jav.attacks_left = 5, 1
    wesnoth.game_events.fire("pre attack", x, y, target.x, target.y)
    jav.moves, jav.attacks_left = 0, 0
    wesnoth.game_events.fire("attack end", x, y, target.x, target.y)
    assert(jav.moves == 9 and jav.attacks_left == 0, "Kite must add the saved moves without granting another attack")
    jav:erase()
    local rider = spawn("Rider", 1, x, y)
    buy(rider, "cross_country", 4)
    assert(rider:movement_on("Ww") == 1 and rider:movement_on("Mm") > rider.max_moves,
        "Cross-Country must not open impassable terrain")
    buy(rider, "momentum", 3)
    combat.momentum(rider, target)
    assert(rider.moves == 4 and rider.attacks_left == 1)
    combat.momentum(rider, target)
    assert(rider.moves == 2)
    combat.momentum(rider, target)
    assert(rider.moves == 1)
    rider.moves = 0
    combat.momentum(rider, target)
    assert(rider.moves == 0, "Momentum exceeded its follow-up limit")
    rider:erase()
    target:erase()
end

local function check_hero_roles()
    local weapons = {
        Vanguard = "spear", Archer = "bow", Pyromancer = "fireball", Shieldbearer = "mace", Duelist = "saber",
        Rider = "saber", Javelineer = "javelin", General = "sword", Frostcaller = "frost", Lightkeeper = "lightbeam",
    }
    local resistances = {}
    for name, weapon in pairs(weapons) do
        local id = "CP_Hero_" .. name
        local unit = units.create { type = id }
        local cfg = wesnoth.unit_types[id].__cfg
        check_sprite(unit)
        assert(#unit.attacks == 1 and unit.attacks[1].name == weapon, "Hero lacks a single signature weapon: " .. id)
        local mods = wml.get_child(unit.__cfg, "modifications") or {}
        assert(not wml.get_child(mods, "trait") and not wml.get_child(cfg, "abilities"), "Hero is not a blank slate: " .. id)
        assert(#tostring(cfg.description) > 40 and filesystem.image_size(cfg.profile), "Missing hero profile: " .. id)
        local res = assert(wml.get_child(cfg, "resistance"))
        local key = table.concat({ res.blade, res.pierce, res.impact, res.fire, res.cold, res.arcane }, ",")
        assert(not resistances[key], "Duplicate resistance profile: " .. id)
        resistances[key] = true
        if name == "Rider" then
            assert(unit.max_moves == 8 and res.pierce > 100, "Rider should be fast and weak to pierce")
        end
    end
end

function actions.cp_test_refresh()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side <= 2 then
        local unit = hero(side)
        if side == 1 then check_day_night(turn) end
        local night = (turn - 1) % #phases >= 4
        local mobility = unit.variables.cp_upgrade_mobility or 0
        assert(unit.vision == 5 + mobility - (night and 2 or 0), "Wrong hero vision on turn " .. turn)
        if side == 1 and turn == 5 then
            local scout = assert(units.get("pursuit_test"))
            assert(scout.vision == 1, "Night vision fell below its minimum")
            scout:erase()
        elseif side == 2 and turn == 5 then
            local progression = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_progression.lua")
            unit.experience = 28
            assert(progression.purchase(unit, "mobility") and unit.vision == 4, "First night Mobility upgrade lost sight")
            assert(progression.purchase(unit, "mobility") and unit.vision == 5, "Second night Mobility upgrade lost sight")
        elseif side == 2 and turn == 6 then
            assert(unit.id == defeated_hero and mobility == 2 and unit.experience == 6 and unit.max_experience == 14,
                "Night respawn did not preserve the upgraded hero")
            upgraded_upkeep = unit.upkeep
        elseif side == 2 and turn == 7 then
            assert(unit.max_experience == 14 and unit.upkeep == upgraded_upkeep, "Dawn changed non-vision hero stats")
        end
        if turn == 1 then
            local expected = side == 1 and "CP_Hero_Vanguard" or "CP_Hero_Archer"
            assert(unit.type == expected and not unit.status.invulnerable, "Selected hero not placed: " .. unit.type)
            assert(unit.moves == 0 and unit.attacks_left == 0, "Hero can move or attack during the draft")
            if side == 2 then assert(hero(1).type ~= unit.type, "Opposing teams drafted the same hero") end
            if side == 1 then
                check_hero_roles()
                check_progression()
                check_hero_combat()
                check_terrain_parity()
                for name, alignment in pairs { Frostcaller = "chaotic", Lightkeeper = "lawful", Archer = "neutral" } do
                    local probe = units.create { type = "CP_Hero_" .. name, random_traits = false }
                    assert(probe.alignment == alignment, "Wrong alignment for " .. name)
                end
            end
        end
        if side == 1 and turn == 2 then
            assert(unit.moves == unit.max_moves and unit.attacks_left == unit.max_attacks,
                "Hero did not regain movement and attacks on turn two")
        end
        if side == 2 and turn == 2 then
            assert(unit.id == defeated_hero and unit.experience == 6 and unit.hitpoints == unit.max_hitpoints,
                "Respawn did not restore the hero, XP, and full HP")
            local spawn = wesnoth.current.map.special_locations["2"]
            assert(unit.x == spawn.x and unit.y == spawn.y and not has_respawn_statue(2),
                "Respawn did not use the fountain spawn or clear its statue")
        elseif side == 1 and turn == 8 then
            local loc = wesnoth.current.map.special_locations.sw_fountain
            assert(unit.id == aura_defeated_hero and wesnoth.map.distance_between(unit.x, unit.y, loc.x, loc.y) <= 2,
                "Blocked spawn should place the hero elsewhere within their fountain")
            assert(unit.hitpoints == unit.max_hitpoints and not has_respawn_statue(side), "Respawn not completed")
            units.get("occupied_spawn"):erase()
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
    if side == 7 and turn >= 2 and turn <= 4 then
        local outer = units.get("sw_south_outer_tower")
        local inner = units.get("sw_north_inner_tower")
        local guard = units.get("sw_south_base_tower")
        assert(outer.hitpoints == outer.max_hitpoints - ({ [2] = 3, [3] = 1, [4] = 0 })[turn],
            "Tower must skip recovery after damage, then recover up to 2 HP per turn")
        assert(inner.hitpoints == inner.max_hitpoints, "Tower recovery did not cap at maximum HP")
        assert(guard.hitpoints == guard.max_hitpoints - (turn == 2 and 2 or 0), "Guard tower did not recover 2 HP")
    end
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
        local fountain = map.special_locations[team .. "_fountain"]
        check_outline(team .. "_fountain", 12, 2)
        local tint = team == "ne" and "~CS(41,-57,8)" or ""
        local fountain_unit = assert(units.get(team .. "_fountain"), "Missing inspectable fountain")
        assert(fountain_unit.type == "CP_Fountain" and fountain_unit.x == fountain[1] and fountain_unit.y == fountain[2],
            "Fountain unit is not on its plaza marker")
        assert(fountain_unit.status.invulnerable and fountain_unit.max_moves == 0 and #fountain_unit.attacks == 0,
            "Fountain must be invulnerable, stationary, and unarmed")
        assert(fountain_unit:matches { ability = "cp_fountain_aura" }, "Fountain lacks its aura tooltip")
        for _, suffix in ipairs { "a", "b" } do
            check_scenery(map.special_locations[team .. "_fountain_spire_" .. suffix], "structures/fountain-spire.png" .. tint)
        end
        assert(wesnoth.sides.is_fogged(player, map.special_locations[enemy .. "_fountain"]), "Enemy fountain is visible")
        for slot = player, 6, 2 do
            local start = map.special_locations[tostring(slot)]
            assert(wesnoth.map.distance_between(start, fountain) <= 2, "Hero start is outside its fountain")
        end
        for _, name in ipairs { "fountain", "fountain_spire_a", "fountain_spire_b", "crownstone", "north_base_tower", "south_base_tower" } do
            assert(not wesnoth.sides.is_fogged(player, map.special_locations[team .. "_" .. name]), "Home base has fog")
        end
        for i = 3, 6 do assert(#units.find_on_map { side = i } == 0, "Empty slot received a hero") end
        local roster = units.find_on_map { side = side }
        assert(#roster == 10, "Expected only ten structures before the first wave")
        for _, unit in ipairs(roster) do
            check_sprite(unit)
            if unit.type:match("_Tower$") then
                assert(unit.max_moves == 0 and #unit.attacks == 0, "Aura towers must not retaliate")
                assert(unit:matches { ability = "cp_tower_aura" }, "Tower lacks its aura tooltip")
                assert(unit:matches { ability = "cp_tower_recovery" }, "Tower lacks its recovery tooltip")
                check_outline(unit.id, 0)
                local mods = wml.get_child(unit.__cfg, "modifications") or {}
                local recolored = false
                for object in wml.child_range(mods, "object") do
                    if object.id == "cp_undead_lighthouse" then recolored = true end
                end
                assert(recolored == (team == "ne"), "Only Northeast towers should have undead artwork")
            elseif unit.type == "CP_Barracks" then
                assert(unit:matches { ability = "cp_barracks_waves" }, "Barracks lacks its wave tooltip")
            elseif unit.type == "CP_Crownstone" then
                assert(unit.max_moves == 0 and #unit.attacks == 0, "Crownstone must not retaliate")
            end
        end
    elseif turn == 2 then
        check_wave(side, "north", 2, { 0, 0, 0 })
        if side == 7 then
            for _, id in ipairs { "friendly_outer", "friendly_edge", "friendly_guard", "outside_edge" } do
                assert(units.get(id).hitpoints == 10, "A tower healed or damaged an ally")
            end
            assert(units.get("enemy_overlap").hitpoints == 48, "Damage fired on the target's turn")
            local burned = units.get("burn_target")
            assert(burned.hitpoints == 4 and not burned.status.poisoned and not burned.status.slowed,
                "Burn should deal only the outer tower pulse, with no lingering status")
            burned:erase()
            units.get("enemy_overlap").moves = 0
            units.get("enemy_overlap").attacks_left = 0
            for _, id in ipairs { "friendly_outer", "friendly_edge", "friendly_guard", "outside_edge" } do
                units.get(id):erase()
            end
        else
            assert(units.get("enemy_overlap").hitpoints == 12, "Overlapping base towers should deal a single 36 HP pulse")
            assert(not units.get("enemy_lethal"), "Tower pulse was not lethal to a second enemy")
            assert(units.get("enemy_protected").hitpoints == 6, "A protected enemy inner tower did not pulse")
            local poisoned = units.get("enemy_outer")
            assert(poisoned.hitpoints == 4 and not poisoned.status.poisoned and not poisoned.status.slowed,
                "Poison should deal only the outer tower pulse, with no lingering status")
            for _, id in ipairs { "enemy_overlap", "enemy_protected", "enemy_outer" } do
                units.get(id):erase()
            end
            local killer = hero(1)
            kill_guards(killer)
        end
    elseif turn == 3 and side == 7 then
        assert(hero(1).hitpoints == 12, "An allied tower should not heal a hero")
    elseif turn == 5 then
        for _, lane in ipairs { "north", "south" } do
            check_wave(side, lane, 1, { 5, 0, 0 })
            for _, unit in ipairs(creeps(side, lane, 1)) do
                assert(unit.vision == 3, "Night wave did not spawn with reduced vision")
                starting_positions[unit.id] = { unit.x, unit.y }
            end
        end
        if side == 7 then kill_as("ne_north_barracks", hero(1)) end
    elseif turn == 7 and side == 8 then
        assert(not units.get(aura_defeated_hero) and has_respawn_statue(1), "Lethal tower damage bypassed respawn")
    elseif turn == 10 and side == 7 then
        check_wave(7, "north", 2, { 0, 5, 0 })
        check_wave(7, "south", 2, { 5, 0, 0 })
        local killer = hero(1)
        breach_lane("ne_south", killer)
        kill_as("ne_south_barracks", killer, 35)
    elseif turn == 25 then
        local expected = side == 7 and { 0, 0, 6 } or { 5, 1, 0 }
        check_wave(side, "north", 5, expected)
        check_wave(side, "south", 5, expected)
        if side == 8 then
            kill_as("ne_crownstone", hero(1), 0)
            assert(wesnoth.scenario.end_level_data, "Crownstone death did not end the game")
            wesnoth.log("warn", "Crownstone Pass smoke test passed")
        end
    end
end

function actions.cp_test_end_turn()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side < 7 or turn >= 25 then return end
    if turn < 5 then
        assert(#creeps(side, "north", 1) == 0 and #creeps(side, "south", 1) == 0, "Wave spawned early")
    elseif turn == 5 then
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
            local first = creeps(8, "north", 1)[1]
            local x, y = first.x, first.y
            local killer = hero(1)
            kill_as(first.id, killer, 5)
            for level = 1, 2 do
                local creep = units.create { type = "CP_NE_Creep_" .. level, side = 8 }
                creep.variables.cp_lane = "north"
                units.to_map(creep, x, y)
                kill_as(creep.id, killer, 5 - 2 * level)
            end
        end
    end
    if turn == 5 and side == 8 then kill_as(hero(2).id, hero(1), 24) end
    if turn == 1 and side == 8 then
            local killer, opponent = hero(1), hero(2)
            local gold = wesnoth.sides[1].gold
            defeated_hero = opponent.id
            opponent.experience = 6
            kill_as(opponent.id, killer)
            assert(wesnoth.sides[1].gold == gold + 20 and not units.get(defeated_hero), "Hero death or bounty failed")
            assert(has_respawn_statue(2) and wml.variables["cp_respawn_2.turn"] == 2,
                "Dead hero did not leave a statue with the expected respawn turn")
            assert(is_protected("ne_north_base_tower") and is_protected("ne_south_base_tower"), "Base guards start protected")
            breach_lane("ne_north", killer)
            assert(is_protected("ne_crownstone"), "A single lane breach bypassed the base guards")
            assert(is_protected("ne_south_inner_tower") and is_protected("ne_south_barracks"),
                "Breaching one lane exposed the other")
    end
    if side == 7 and turn == 3 then
        local creep = assert(units.get("pursuit_test"), "Pursuit test creep died")
        local enemy = hero(2)
        assert(wesnoth.map.distance_between(creep.x, creep.y, enemy.x, enemy.y) < 5,
            "Creep marched toward the objective instead of pursuing the hero behind it")
        pursuit_position = { creep.x, creep.y }
        local spawn = wesnoth.current.map.special_locations["2"]
        units.to_map(enemy, spawn.x, spawn.y)
    elseif side == 7 and turn == 4 then
        local creep = assert(units.get("pursuit_test"))
        local bend = wesnoth.current.map.special_locations.north_bend
        assert(wesnoth.map.distance_between(creep.x, creep.y, bend.x, bend.y)
            < wesnoth.map.distance_between(pursuit_position[1], pursuit_position[2], bend.x, bend.y),
            "Creep did not resume its lane after losing the hero")
        creep:add_modification("trait", { wml.tag.effect { apply_to = "vision", set = 2 } })
    end
    -- Keep subsequent checks deterministic after verifying real lane AI movement.
    for _, unit in ipairs(units.find_on_map { side = side }) do
        local keep = (turn == 2 and unit.id == "enemy_overlap") or (turn <= 4 and unit.id == "pursuit_test")
        if unit.variables.cp_lane and not keep then unit:erase() end
    end
end
