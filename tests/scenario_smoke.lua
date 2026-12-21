-- Extra event actions for the throwaway scenario assembled by smoke_test.py.
local actions = wesnoth.wml_actions
local units = wesnoth.units
local tag = wml.tag
local creep_types = wesnoth.require("~add-ons/wesnoth-crownstone/lua/creeps.lua")
local starting_positions = {}
local defeated_hero
local equipped_hero_hp, equipped_hero_blade
local aura_defeated_hero
local respawn_blade
local pursuit_position
local shop = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop.lua")
local shop_effects = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local shop_ui = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_ui.lua")
local shop_regression = wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/shop_regression.lua")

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
        local tier = assert(creep_types.tier(unit), "Wave creep has no tier")
        assert(unit.level == 0, "Creeps must have combat level 0")
        counts[tier] = counts[tier] + 1
        assert(#unit.attacks == 1, "A creep must specialize in one attack range")
        if unit.attacks[1].range == "ranged" then
            ranged[tier] = ranged[tier] + 1
            if side == 7 and tier == 0 then
                local image = unit.__cfg.image
                assert(image == "units/human-peasants/woodsman.png", "Southwest level-0 archer must use the Woodsman sprite")
                local width, height = filesystem.image_size(image)
                assert(width == 72 and height == 72, "Could not load the Woodsman sprite")
            end
        end
    end
    local first_tier = true
    for tier = 0, 2 do
        assert(counts[tier] == expected[tier + 1], string.format(
            "Side %d %s wave %d: expected %d tier %d creeps, got %d",
            side, lane, wave, expected[tier + 1], tier, counts[tier]))
        local archers = first_tier and counts[tier] > 0 and 2 or 0
        assert(ranged[tier] == archers, "Incorrect melee/ranged wave mix")
        if counts[tier] > 0 then first_tier = false end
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
    [2] = { 20, 20, 10 }, -- Hero strike resets recovery.
    [3] = { 8, 27, 11 }, -- First damage-free turn.
    [4] = { 4, 39, 20 }, -- Fountain boundary: +10 HP despite a hit.
    [9] = { 4, 40, 11 }, -- Just outside the fountain after respawn.
    [10] = { 20, 20, 12 },
    [11] = { 20, 20, 12 }, -- Creep strike: 9 HP + 3 recovery.
    [12] = { 20, 20, 15 },
    [13] = { 20, 20, 18 },
    [14] = { 20, 20, 17 }, -- Creep retaliation: 9 HP + 8 recovery.
    [15] = { 20, 20, 10 }, -- Tower strike resets even if HP was restored.
    [16] = { 20, 20, 11 }, -- Recovery restarts at 1.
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

local function setup_restoration()
    local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
    local function burn(unit)
        unit.variables.cp_burn_previous_halo = ""
        unit.variables.cp_burn_turns = 2
        unit.halo = combat.BURN_HALO
    end
    local function probe(id, name, side, x, y, rank)
        local unit = units.create { type = "CP_Hero_" .. name, id = id, side = side, random_traits = false }
        unit.variables.cp_hero = true
        unit.variables.cp_upgrade_restoration = rank
        unit.variables.cp_took_damage = true
        unit.hitpoints = 10
        unit.resting = false
        units.to_map(unit, x, y)
        return unit
    end

    probe("restoration_weak", "Lightkeeper", 1, 20, 19, 2)
    probe("restoration_strong", "Frostcaller", 1, 20, 21, 3)
    local frost = probe("restoration_off_side", "Frostcaller", 7, 21, 20)
    frost.variables.cp_hero_rework = true
    frost.variables.cp_upgrade_frost_mend = 4
    aura_creep("restoration_overlap", 20, 20, 10)
    units.get("restoration_overlap").max_hitpoints = 30
    units.get("restoration_overlap").resting = false
    aura_creep("restoration_cross_side", 20, 18, 10)
    units.get("restoration_cross_side").resting = false
    aura_creep("restoration_same_side", 20, 22, 10, 1)
    burn(units.get("restoration_same_side"))
    aura_creep("restoration_full_hp", 21, 21, 20)
    local full_hp = units.get("restoration_full_hp")
    full_hp.status.poisoned = true
    full_hp.status.slowed = true
    full_hp.status.petrified = true
    burn(full_hp)

    local light = probe("restoration_late", "Lightkeeper", 7, 25, 21)
    light.variables.cp_hero_rework = true
    light.variables.cp_upgrade_radiant_mend = 1
    light.variables.cp_upgrade_rescue_beacon = 3
    probe("restoration_rescue_ally", "Rider", 1, 25, 22)
    probe("restoration_rescue_competitor", "Frostcaller", 7, 25, 19, 4)
    burn(probe("restoration_burning_hero", "Vanguard", 1, 25, 20))

end

local function check_restoration(side)
    local overlap = units.get("restoration_overlap")
    local cross_side = units.get("restoration_cross_side")
    local burning_hero = units.get("restoration_burning_hero")
    if side == 1 then
        assert(units.get("restoration_same_side").hitpoints == 16
            and not units.get("restoration_same_side").variables.cp_burn_turns,
            "Restoration must prevent the burn tick and heal once")
        -- Only the Lightkeeper is next to the Frostcaller on side 7. No healer heals itself.
        assert(units.get("restoration_weak").hitpoints == 18 and units.get("restoration_strong").hitpoints == 10,
            "A healer must heal another healer and not itself: " .. units.get("restoration_weak").hitpoints
            .. ", " .. units.get("restoration_strong").hitpoints)
        assert(overlap.hitpoints == 10 and cross_side.hitpoints == 10,
            "A healer must not heal an ally on the healer's turn")
        assert(units.get("restoration_full_hp").variables.cp_burn_turns == 2,
            "A healer must not cleanse an ally on the healer's turn")
        assert(burning_hero.hitpoints == 20 and not burning_hero.variables.cp_burn_turns
            and (burning_hero.halo or "") == "", "Healers on another side must heal and stop Burn on the recipient's turn")
        for _, name in ipairs { "frost_full", "radiant_full", "frost_low_full", "mender_full" } do
            local unit = assert(units.get("restoration_" .. name))
            if name == "frost_low_full" then
                assert(unit.status.slowed and unit.status.petrified and unit.variables.cp_frozen_crossing
                    and unit.variables.cp_burn_turns == 1, "Rank-3 Frost Mend cleansed early")
            else
                assert(unit.hitpoints == unit.max_hitpoints)
                assert(not (unit.status.slowed or unit.status.petrified
                    or unit.variables.cp_frozen_crossing or unit.variables.cp_shop_daze_turn
                    or unit.variables.cp_burn_turns) and (unit.halo or "") == "",
                    "A cleanse missed a full-HP allied creep: " .. name)
            end
            unit:erase()
        end
        for _, name in ipairs { "radiant", "frost_low", "mender" } do units.get("restoration_" .. name):erase() end
        local item_ally = assert(units.get("restoration_item_ally"))
        assert(item_ally.hitpoints == 13 and item_ally.variables.cp_rescue_moves == 2,
            "Lightkeeper item healing did not activate Rescue Beacon")
        item_ally:erase()
        units.get("restoration_item_healer"):erase()
        local rescued = units.get("restoration_rescue_ally")
        assert(rescued.hitpoints == 12 and not rescued.variables.cp_rescue_moves
            and burning_hero.variables.cp_rescue_moves == 3,
            "Rescue Beacon did not find the lowest-HP ally Lightkeeper actually healed")
        local support = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_rework_support.lua")
        burning_hero.canrecruit = true
        local moves, attacks = burning_hero.moves, burning_hero.attacks_left
        support.moves(1)
        support.moves(1)
        assert(burning_hero.moves == moves + 3 and burning_hero.attacks_left == attacks
            and not burning_hero.variables.cp_rescue_moves,
            "Rescue Beacon must apply movement once without granting an attack")
        -- The Lightkeeper already helped this turn, so a later side gets nothing.
        local light = units.get("restoration_late")
        burning_hero.hitpoints = 1
        support.rescue(burning_hero, { { source = light, amount = 2 } })
        assert(not burning_hero.variables.cp_rescue_moves, "Rescue Beacon worked twice in one turn")
        -- Next turn it helps again, but only the adjacent ally with the lowest HP.
        light.variables.cp_rescue_turn = wesnoth.current.turn - 1
        support.rescue(rescued, { { source = light, amount = 2 } })
        assert(not rescued.variables.cp_rescue_moves and light.variables.cp_rescue_turn ~= wesnoth.current.turn,
            "Rescue Beacon skipped the lowest-HP ally")
        support.rescue(burning_hero, { { source = light, amount = 2 } })
        assert(burning_hero.variables.cp_rescue_moves == 3, "Rescue Beacon did not reset")
        burning_hero.hitpoints = 20
        -- Hold the healers in place until the creeps' turn.
        for _, name in ipairs { "weak", "strong" } do
            local healer = units.get("restoration_" .. name)
            healer.moves, healer.attacks_left = 0, 0
        end
    else
        assert(overlap.hitpoints == 28, "Every adjacent healer must heal in one total: " .. overlap.hitpoints)
        assert(cross_side.hitpoints == 14, "Restoration must heal multiple allies on another side")
        assert(units.get("restoration_same_side").hitpoints == 16 and burning_hero.hitpoints == 20,
            "A recipient must not heal again on the healer's turn")
        local full_hp = units.get("restoration_full_hp")
        assert(full_hp.hitpoints == full_hp.max_hitpoints and not (full_hp.status.poisoned or full_hp.status.slowed
            or full_hp.status.petrified or full_hp.variables.cp_burn_turns) and (full_hp.halo or "") == "",
            "Restoration must cleanse allies on another side even at full HP")
        for _, name in ipairs { "weak", "strong", "off_side", "overlap", "cross_side", "same_side", "full_hp", "late", "burning_hero", "rescue_ally", "rescue_competitor" } do
            units.get("restoration_" .. name):erase()
        end
    end
end

function actions.cp_test_before_refresh()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side == 1 and turn == 3 then setup_restoration() end
    if side == 1 and turn == 3 then
        local healer = units.create { type = "CP_Hero_Lightkeeper", side = 7, id = "restoration_item_healer" }
        healer.variables.cp_hero = true
        healer.variables.cp_hero_rework = true
        healer.variables.cp_upgrade_rescue_beacon = 2
        healer.variables.cp_shop_inventory = { slot1 = "cp254-banner-buckler" }
        local recipient = units.create { type = "CP_Hero_Rider", side = 1, id = "restoration_item_ally", hitpoints = 10 }
        recipient.variables.cp_hero = true
        recipient.variables.cp_took_damage = true
        assert(not units.get(25, 26) and not units.get(25, 27))
        units.to_map(healer, 25, 26)
        units.to_map(recipient, 25, 27)
        local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
        for _, spec in ipairs {
            { "restoration_radiant", "CP_Hero_Lightkeeper", 29, 22, "radiant_mend", 4 },
            { "restoration_frost_low", "CP_Hero_Frostcaller", 29, 18, "frost_mend", 3 },
            { "restoration_mender", "CP_Hero_Vanguard", 29, 26, "anchor_stance", 0 },
        } do
            local id, type_id, x, y, branch, rank = table.unpack(spec)
            assert(not units.get(x, y), "Occupied Mend fixture hex")
            local healer = units.create { type = type_id, id = id, side = 7, random_traits = false }
            healer.variables.cp_hero = true
            healer.variables.cp_hero_rework = true
            healer.variables["cp_upgrade_" .. branch] = rank
            units.to_map(healer, x, y)
        end
        aura_creep("restoration_frost_full", 22, 20, 20, 1)
        aura_creep("restoration_radiant_full", 29, 23, 20, 1)
        aura_creep("restoration_frost_low_full", 29, 19, 20, 1)
        units.get("restoration_mender").variables.cp_shop_inventory = { slot1 = "cp254-menders-staff" }
        aura_creep("restoration_mender_full", 29, 27, 20, 1)
        for _, name in ipairs { "frost_full", "radiant_full", "frost_low_full", "mender_full" } do
            local unit = assert(units.get("restoration_" .. name))
            unit.hitpoints = unit.max_hitpoints
            unit.status.slowed, unit.status.petrified = true, true
            unit.variables.cp_shop_daze_turn = 4
            unit.variables.cp_frozen_crossing = 3
            unit.variables.cp_burn_turns = 2
            unit.variables.cp_burn_previous_halo = ""
            unit.halo = combat.BURN_HALO
        end
    end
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
        local creep_hit = turn == 11 or turn == 14
        if creep_hit or turn == 2 or turn == 4 or turn == 15 then
            local x, y = wesnoth.paths.find_vacant_hex(unit.x, unit.y)
            local type_id = creep_hit and "CP_NE_Creep_0" or (turn == 15 and "CP_Outer_Tower" or "CP_Hero_Vanguard")
            local foe = units.create { type = type_id, side = 8, random_traits = false }
            if creep_hit then foe.variables.cp_lane = "north"
            elseif turn ~= 15 then foe.variables.cp_hero = true end
            units.to_map(foe, x, y)
            unit.hitpoints = unit.hitpoints - 1
            wml.variables.damage_inflicted = 1
            if turn == 4 or turn == 14 then
                wesnoth.game_events.fire("defender hits", unit.x, unit.y, foe.x, foe.y)
            else
                wesnoth.game_events.fire("attacker hits", foe.x, foe.y, unit.x, unit.y)
            end
            wml.variables.damage_inflicted = nil
            assert((not not unit.variables.cp_took_damage) == not creep_hit, "Wrong regeneration reset for damage source")
            foe:erase()
            if not creep_hit then unit.hitpoints = 10 end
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
        -- Barracks and the Crownstone follow the same rule. Native rest must add nothing.
        for id, wound in pairs { sw_crownstone = 5, sw_north_barracks = 5, sw_south_barracks = 1 } do
            local building = units.get(id)
            building.hitpoints, building.resting = building.max_hitpoints - wound, true
        end
        local enemy = hero(2)
        wml.variables.damage_inflicted = 1
        wesnoth.game_events.fire("attacker hits", enemy.x, enemy.y, outer.x, outer.y)
        wml.variables.damage_inflicted = nil
        assert(outer.variables.cp_took_damage, "Combat hit did not mark the tower")
        local barracks = units.get("sw_north_barracks")
        wml.variables.damage_inflicted = 1
        wesnoth.game_events.fire("attacker hits", enemy.x, enemy.y, barracks.x, barracks.y)
        wml.variables.damage_inflicted = nil
        assert(barracks.variables.cp_took_damage, "Combat hit did not mark the barracks")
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
        -- This weaker tower sorts before both guards in the pulse scan.
        local inner = units.create { type = "CP_Inner_Tower", id = "aura_overlap_inner", side = 8 }
        assert(not units.get(35, 8) and wesnoth.map.distance_between(34, 7, 35, 8) <= 3,
            "Invalid mixed-tier overlap fixture")
        units.to_map(inner, 35, 8)
        local duelist = units.create {
            type = "CP_Hero_Duelist", id = "guard_pulse_duelist", side = 1, random_traits = false,
        }
        duelist.variables.cp_hero = true
        assert(not units.get(32, 5), "Duelist fixture hex is occupied")
        units.to_map(duelist, 32, 5)
        assert(duelist.max_hitpoints == 34 and duelist.hitpoints == 34, "Duelist must start at full 34 HP")
        local nearby = units.find_on_map { side = 8, ability = "cp_tower_aura", tag.filter_location {
            x = duelist.x, y = duelist.y, radius = 3,
        } }
        assert(#nearby == 1 and nearby[1].type == "CP_Base_Tower", "Duelist must face one guard pulse")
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
    shop_regression.before_refresh(side, turn)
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
    local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
    local unit = units.create { type = "CP_Hero_Vanguard", random_traits = false }
    progression.initialize(unit)
    assert(unit.max_experience == 10 and unit.level == 0)
    assert(not progression.purchase(unit, "vitality"), "Bought an upgrade without XP")
    unit.experience = 700
    unit.hitpoints = 10
    for _ = 1, 4 do assert(progression.purchase(unit, "sweeping_spear")) end
    for _ = 1, 5 do assert(progression.purchase(unit, "conditioning")) end
    assert(unit.level == 9 and not progression.purchase(unit, "sweeping_spear"), "Early capstone unlocked")
    assert(progression.purchase(unit, "vitality") and unit.level == 10 and unit.max_experience == 30)
    assert(progression.purchase(unit, "sweeping_spear"), "Capstone locked after rank 10")
    for _ = 1, 4 do assert(progression.purchase(unit, "vitality")) end
    for _ = 1, 5 do assert(progression.purchase(unit, "mobility")) end
    assert(unit.level == 20 and unit.experience == 120 and unit.hitpoints == 10)
    assert(unit.max_hitpoints == 77 and unit.max_moves == 10 and unit.vision == 10,
        "Vitality, Strong and Mobility do not contribute their full rank bonuses")
    assert(unit:resistance_against("impact") == 0, "Conditioning was not applied to impact resistance")
    assert(not progression.purchase(unit, "brace"), "Bought an upgrade past rank 20")
    local restored = units.create(unit.__cfg)
    assert(restored.level == 20 and restored.experience == 120 and progression.hero_rank(restored) == 20)
    assert(progression.rank(restored, "sweeping_spear") == 5)
    local count = 0
    for trait in wml.child_range(wml.get_child(restored.__cfg, "modifications"), "trait") do
        if trait.id == "cp_upgrade_sweeping_spear" then
            assert(trait.name == "Sweeping Spear 5", "Wrong visible trait rank")
            count = count + 1
        end
    end
    assert(count == 1, "Old trait ranks were not replaced")
    local duelist = units.create { type = "CP_Hero_Duelist", random_traits = false }
    progression.initialize(duelist)
    local abilities = wml.get_child(duelist.__cfg, "abilities")
    local assassin = assert(wml.get_child(abilities, "skirmisher"))
    assert(assassin.name == "Assassin" and assassin.affect_self == true)
    for _, hero_type in ipairs { "Duelist", "Javelineer", "Shieldbearer", "Archer" } do
        local probe = units.create { type = "CP_Hero_" .. hero_type, random_traits = false }
        progression.initialize(probe)
        local trait = assert(wml.get_child(wml.get_child(probe.__cfg, "modifications"), "trait"))
        assert(trait.id == "cp_inherited" and (not trait.name or trait.name == ""), "Duplicate inherited label")
    end
    for hero_type, branch in pairs { Pyromancer = "ember_trail", Frostcaller = "restoration", Lightkeeper = "restoration" } do
        local probe = units.create { type = "CP_Hero_" .. hero_type, random_traits = false }
        progression.initialize(probe)
        probe.experience = 100
        assert(progression.purchase(probe, "vitality"))
        for rank = 1, 2 do
            assert(progression.purchase(probe, branch))
            local copy = units.create(probe.__cfg)
            local seen = {}
            for trait in wml.child_range(wml.get_child(copy.__cfg, "modifications"), "trait") do
                assert(not seen[trait.id], "Duplicate trait: " .. trait.id)
                seen[trait.id] = tostring(trait.name)
            end
            assert(not seen.cp_inherited and seen.cp_upgrade_vitality == "Vitality 1")
            assert(seen["cp_upgrade_" .. branch]:match(" " .. rank .. "$"))
        end
    end
end

local function check_hero_combat()
    local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
    local traits = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
    local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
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
    -- Auras are live outside combat, so the sidebar and forecast show them.
    assert(shield:resistance_against("blade", false) == 80, "Formation must respect Steadfast's cap")
    assert(shield:resistance_against("fire", false) == 10, "Formation must cover Shieldbearer's fire weakness")
    -- Remove a unit and put it back, as if it moved away and returned.
    local function without(unit, check)
        local cfg, hex = unit.__cfg, { x = unit.x, y = unit.y }
        unit:erase()
        check()
        units.to_map(cfg, hex.x, hex.y)
        return units.get(hex.x, hex.y)
    end
    wesnoth.game_events.fire("pre attack", enemy.x, enemy.y, shield.x, shield.y)
    general = without(general, function()
        assert(shield:resistance_against("fire", false) == 10, "The Formation snapshot changed when its source left")
        wesnoth.game_events.fire("attack end", enemy.x, enemy.y, shield.x, shield.y)
        assert(shield:resistance_against("fire", false) == -10 and not shield.variables.cp_combat_snapshot,
            "The Formation snapshot did not clear after combat")
    end)
    assert(shield:resistance_against("fire", false) == 10, "Formation did not return with its source")
    local function leadership_traits(unit)
        local count, name = 0, nil
        for trait in wml.child_range(wml.get_child(unit.__cfg, "modifications"), "trait") do
            if trait.id == "cp_inherited" or trait.id == "cp_upgrade_leadership" then
                count, name = count + 1, tostring(trait.name)
            end
        end
        return count == 1 and name
    end
    assert(traits.auras(shield).leadership == 5 and leadership_traits(general) == "Leadership")
    buy(general, "leadership", 1)
    assert(traits.auras(shield).leadership == 10 and leadership_traits(general) == "Leadership 1")
    buy(general, "leadership", 3)
    assert(leadership_traits(units.create(general.__cfg)) == "Leadership 4", "Serialized hero did not retain only the current Leadership trait")
    local _, _, buffed = wesnoth.simulate_combat(shield, 1, enemy, 1)
    local base
    general = without(general, function() _, _, base = wesnoth.simulate_combat(shield, 1, enemy, 1) end)
    assert(buffed.damage > base.damage, "Leadership did not modify the forecast weapon damage")
    wesnoth.game_events.fire("pre attack", shield.x, shield.y, enemy.x, enemy.y)
    local _, _, frozen = wesnoth.simulate_combat(shield, 1, enemy, 1)
    assert(frozen.damage == buffed.damage and shield.variables.cp_snap_leadership == 25,
        "The Leadership snapshot differs from the forecast")
    wesnoth.game_events.fire("attack end", shield.x, shield.y, enemy.x, enemy.y)
    local _, _, cleared = wesnoth.simulate_combat(shield, 1, enemy, 1)
    assert(cleared.damage == buffed.damage and not shield.variables.cp_combat_snapshot,
        "Combat changed the live Leadership forecast")
    general:erase()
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
    local original_halo = shield.halo
    wesnoth.game_events.fire("attacker hits", enemy.x, enemy.y, shield.x, shield.y)
    wml.variables.damage_inflicted = nil
    assert(shield.variables.cp_burn_turns == 2 and shield.halo == combat.BURN_HALO,
        "Ember Trail did not apply burning and its visual")
    combat.burn_turn(1)
    assert(shield.hitpoints == hp - 2 and shield.variables.cp_burn_turns == 1, "Burn must deal exactly 2 HP per turn")
    combat.burn_turn(1)
    assert(shield.hitpoints == hp - 4 and not shield.variables.cp_burn_turns and shield.halo == original_halo,
        "Burn or its visual did not expire after two turns")
    local support = spawn("Lightkeeper", 1, x, y)
    local heal, cleanse = traits.restoration(shield)
    assert(heal == 2 and not cleanse)
    buy(support, "restoration", 1)
    heal, cleanse = traits.restoration(shield)
    assert(heal == 2 and cleanse)
    wesnoth.game_events.fire("attacker hits", enemy.x, enemy.y, shield.x, shield.y)
    combat.burn_turn(1)
    assert(shield.hitpoints == hp - 4 and not shield.variables.cp_burn_turns and shield.halo == original_halo,
        "Restoration cleanse did not remove burn and its visual")
    support:erase()
    local frost = spawn("Frostcaller", 1, x, y)
    buy(frost, "sanctuary", 4)
    assert(traits.auras(shield).frost_ward == 20 and traits.auras(shield).sanctuary == 0)
    -- Compare with the same multiplier as a plain special and no Frostcaller.
    local function expect_damage_multiplier(expected)
        local _, _, live = wesnoth.simulate_combat(enemy, 1, shield, 1)
        local reference
        frost = without(frost, function()
            enemy:add_modification("object", { id = "cp_test_reference", tag.effect { apply_to = "attack",
                tag.set_specials { mode = "append", tag.damage { id = "cp_test_reference", multiply = expected,
                    active_on = "offense" } } } })
            _, _, reference = wesnoth.simulate_combat(enemy, 1, shield, 1)
            enemy:remove_modifications { id = "cp_test_reference" }
        end)
        assert(live.damage == reference.damage, "Wrong damage multiplier with Frost Ward and Winter Dread")
    end
    expect_damage_multiplier(0.8)
    buy(frost, "winter_dread", 4)
    expect_damage_multiplier(0.8)
    buy(frost, "vitality", 2)
    buy(frost, "winter_dread", 1)
    expect_damage_multiplier(0.7)
    frost:erase()
    shield:erase()
    enemy:erase()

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

    for _, setup in ipairs { { "Vanguard", "sweeping_spear" }, { "Javelineer", "javelin_fan" } } do
        local source = spawn(setup[1], 1, x, y)
        local primary = spawn("Archer", 2, next_hex.x, next_hex.y)
        local extra = spawn("Archer", 2, other.x, other.y)
        local starting_hp, facing = extra.hitpoints, extra.facing
        buy(source, setup[2], 4)
        wml.variables.damage_inflicted = 7
        wesnoth.game_events.fire("attacker hits", x, y, primary.x, primary.y)
        wml.variables.damage_inflicted = nil
        assert(extra.hitpoints == starting_hp - 7 and extra.facing == facing,
            "Splash visual changed damage or unit facing for " .. setup[2])
        source:erase()
        primary:erase()
        extra:erase()
    end

    local jav = spawn("Javelineer", 1, x, y)
    local target = spawn("Archer", 2, next_hex.x, next_hex.y)
    local _, _, _, retaliation = wesnoth.simulate_combat(target, 1, jav, 1)
    assert(retaliation.firststrike, "Set Javelin did not grant defensive First Strike")
    jav.variables.cp_hero_rank = 10
    buy(jav, "javelin_fan", 5)
    local far_hex = wesnoth.map.get_direction(next_hex.x, next_hex.y, "ne")
    local far = spawn("Archer", 2, far_hex.x, far_hex.y)
    local far_hp = far.hitpoints
    wml.variables.damage_inflicted = 7
    wesnoth.game_events.fire("attacker hits", x, y, target.x, target.y)
    wml.variables.damage_inflicted = nil
    assert(far.hitpoints == far_hp - 7, "The rank-5 Javelin Fan did not damage its two-hex target")
    far:erase()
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

    local duelist = spawn("Duelist", 1, x, y)
    local crit_target = spawn("Vanguard", 2, next_hex.x, next_hex.y)
    -- Unlock the capstone and force a successful critical roll for the stain check.
    duelist.variables.cp_hero_rank = 10
    buy(duelist, "critical_strike", 5)
    local random = mathx.random
    mathx.random = function() return 50 end
    wml.variables.damage_inflicted = 4
    wesnoth.game_events.fire("attacker hits", x, y, crit_target.x, crit_target.y)
    wml.variables.damage_inflicted = nil
    mathx.random = random
    local stains = wml.array_access.get("cp_critical_stains")
    assert(#stains == 1 and stains[1].x == crit_target.x and stains[1].y == crit_target.y,
        "Killing Frenzy did not mark the impact hex")
    combat.expire_stains(wesnoth.current.turn + 3)
    assert(not wml.array_access.get("cp_critical_stains")[1], "Critical impact stain did not expire")
    duelist:erase()
    crit_target:erase()

    local recruit = spawn("Vanguard", 1, x, y)
    local rival = spawn("Vanguard", 2, next_hex.x, next_hex.y)
    recruit.experience, rival.experience = 9, 9
    recruit.attacks_left = 1
    wesnoth.sync.invoke_command("attack", {
        weapon = 0, defender_weapon = 0,
        tag.source { x = x, y = y }, tag.destination { x = rival.x, y = rival.y },
    })
    for _, unit in ipairs { recruit, rival } do
        assert(progression.hero_rank(unit) == 1 and unit.experience == 0 and unit.max_experience == 12,
            "Real combat did not advance an eligible hero immediately")
    end
    recruit.experience = 29
    recruit:advance(false, true)
    assert(progression.hero_rank(recruit) == 3 and progression.rank(recruit, "vitality") == 3,
        "Native pre advance did not resolve both affordable hero upgrades")
    assert(recruit.experience == 3 and recruit.max_experience == 16 and recruit.level == 3,
        "Native advancement spent overflow or did not match the hero level")
    recruit.experience = 700
    recruit:advance(false, true)
    assert(progression.hero_rank(recruit) == 20 and recruit.level == 20 and recruit.experience == 156,
        "Rank cap must keep overflow and prevent a native marker advancement")
    recruit:erase()
    rival:erase()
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
        assert(not wml.get_child(mods, "trait"), "Hero starts with a trait: " .. id)
        for _, ability in ipairs(wml.get_child(cfg, "abilities") or {}) do
            assert(ability[1] == "cp_support_visual", "Hero starts with an ability: " .. id)
        end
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

local function check_inventory(unit, expected)
    local slots = shop.inventory(unit)
    for i = 1, shop.capacity do
        assert(slots[i] == expected[i], "Unexpected item in slot " .. i)
    end
end

local function check_no_item_overlay(unit)
    assert(not table.concat(unit.overlays, ","):find("items/", 1, true), "Items must not appear on the map unit")
end

-- Drive the chooser callbacks in the headless engine. The real GUI exercises
-- this same chooser inside the owner-only sync callback.
local function with_test_shop_dialog(run, inspect)
    local function widget()
        return setmetatable({}, { __index = function(t, key)
            local child = widget()
            t[key] = child
            return child
        end })
    end
    local calls, original = 0, gui.show_dialog
    gui.show_dialog = function(_, preshow, postshow)
        calls = calls + 1
        assert(calls == 1, "Opened a second shop dialog")
        local dialog = widget()
        dialog.catalog.add_item, dialog.catalog.focus = widget, function() end
        preshow(dialog)
        local result = inspect(dialog)
        postshow(dialog)
        return result
    end
    local ok, choice = pcall(run)
    gui.show_dialog = original
    assert(ok, choice)
    assert(calls == 1, "Did not open the shop dialog")
    return choice
end

local function choose_in_test_dialog(unit, inspect)
    local view = assert(shop.status(unit.id))
    local choice = with_test_shop_dialog(function() return shop_ui.choose(view) end,
        function(dialog) return inspect(dialog, view) end)
    assert(wesnoth.sides[unit.side].gold == view.gold, "Chooser changed gold")
    check_inventory(unit, view.slots)
    return choice
end

local function check_shop_session(unit)
    local view = assert(shop.status(unit.id))
    local function transact(choice)
        choice.hero_id = unit.id
        wesnoth.sync.invoke_command("cp_shop_transaction", choice)
        return shop.status(unit.id)
    end
    with_test_shop_dialog(function() shop_ui.open(view, transact) end, function(dialog)
        local function buy(id, balance)
            for i, offer in ipairs(view.offers) do
                if offer.item.id == id then
                    dialog.catalog.selected_index = i
                    break
                end
            end
            local index = dialog.catalog.selected_index
            dialog.catalog.on_modified()
            assert(dialog.accept_offer.enabled, "Shop did not update affordability")
            dialog.accept_offer.on_button_click()
            assert(dialog.catalog.selected_index == index, "Purchase changed the selected offer")
            assert(tostring(dialog.gold.label):find(balance .. " gold", 1, true), "Shop balance did not update")
        end
        buy("cp254-wooden-shield", 80)
        assert(tostring(dialog.slot_1_name.label) == "Wooden Shield")
        buy("cp254-iron-rivet", 70)
        buy("cp254-bulwark-shield", 58)
        check_inventory(unit, { "cp254-bulwark-shield" })
        assert(tostring(dialog.slot_2_name.label) == "Empty", "Shop did not clear the consumed slot")
        dialog.slot_1_sell.on_button_click()
        assert(tostring(dialog.gold.label):find("79 gold", 1, true))
        assert(tostring(dialog.slot_1_name.label) == "Empty")
        return -2
    end)
    check_inventory(unit, {})
    assert(wesnoth.sides[unit.side].gold == 79)
end

local function check_shop_choice(unit, id, available, net_price, ingredients, cancel)
    local choice = choose_in_test_dialog(unit, function(dialog, view)
        local index
        for i, offer in ipairs(view.offers) do
            if offer.item.id == id then index = i; break end
        end
        dialog.catalog.selected_index = assert(index, "Missing shop offer for " .. id)
        dialog.catalog.on_modified()
        assert(dialog.accept_offer.enabled == available, "Wrong Buy state for " .. id)
        local details = tostring(dialog.details.label)
        local color = net_price <= view.gold and "#e8bc78" or "#ff9595"
        local price = ('<span color="%s">%d gold</span>'):format(color, net_price)
        assert(tostring(dialog.preview_cost.label) == price, "Wrong preview price or affordability color for " .. id)
        local offer = view.offers[index]
        assert(details:find("Ingredient credit: " .. offer.credit .. " gold<", 1, true), "Wrong preview credit for " .. id)
        if id == "cp254-snare-staff" then
            local bonuses = '<span color="#a4e7cd">+12% magical resistance</span>\n'
                .. '<span color="#a4e7cd">+3 maximum HP</span>\n\nPin: '
            assert(details:find(bonuses, 1, true), "Mechanical lines must precede the Pin prose")
        end
        local heading = "<b>Ingredients to consume:</b>"
        local entries = {}
        for entry in details:gmatch("\n(Slot [^\n]+)") do entries[#entries + 1] = entry end
        assert((details:find(heading, 1, true) ~= nil) == (#ingredients > 0), "Wrong ingredient heading for " .. id)
        assert(table.concat(entries, "\n") == table.concat(ingredients, "\n"), "Wrong ingredient slots for " .. id)
        -- Also simulate a Buy result for blocked offers to exercise the return guard.
        return cancel and -2 or 1
    end)
    if available and not cancel then
        assert(choice and choice.action == "buy" and choice.item_id == id, "Wrong shop choice for " .. id)
        return choice.item_id
    end
    assert(not choice, "Unexpected shop choice for " .. id)
end

local function check_sell_choice(unit, slot, id, payout)
    local choice = choose_in_test_dialog(unit, function(dialog, view)
        local prefix = "slot_" .. slot
        local button = dialog[prefix .. "_sell"]
        local item = shop.catalog.by_id[id]
        assert(view.sale_values[slot] == payout and button.enabled == (id ~= nil), "Wrong sale availability")
        assert(tostring(dialog[prefix .. "_name"].label) == (item and item.name or "Empty"), "Wrong sale target label")
        assert(button.visible == (id and "visible" or "hidden"), "Wrong sale button visibility")
        if id then assert(tostring(button.label) == "Sell: " .. payout .. " gold", "Wrong sale value label") end
        return 10 + slot
    end)
    if id then
        assert(choice and choice.action == "sell" and choice.slot == slot and choice.item_id == id
            and choice.price == nil and choice.payout == nil, "Wrong sale selection")
    else
        assert(not choice, "Empty slot produced a sale selection")
    end
    return choice
end

local function check_shop(unit)
    local player, enemy = wesnoth.sides[2], wesnoth.sides[1]
    local original_gold = player.gold
    local hp, blade = unit.max_hitpoints, unit:resistance_against("blade", false)
    assert(original_gold == 30 + wesnoth.current.turn - 1, "Wrong opening gold or passive income")
    player.gold = 30
    assert(shop.apply(unit.id, "cp254-wooden-shield") and player.gold == 10,
        "Opening gold did not buy a Wooden Shield")
    check_inventory(unit, { "cp254-wooden-shield" })
    unit.variables.cp_shop_inventory = nil
    player.gold = 100
    local function expect_rejected(id, expected, target)
        local before, gold, enemy_gold = shop.inventory(unit), player.gold, enemy.gold
        local ok, reason = shop.apply(target or unit.id, id)
        assert(not ok and reason == expected, "Wrong shop rejection: " .. tostring(reason))
        assert(player.gold == gold and enemy.gold == enemy_gold, "Rejected shop action charged gold")
        check_inventory(unit, before)
    end
    local function purchase(id, cost)
        local gold = player.gold
        assert(shop.apply(unit.id, id))
        shop_effects.refresh(unit)
        assert(player.gold == gold - cost, "Wrong shop charge for " .. id)
    end
    local function expect_sale_rejected(slot, id, expected, target)
        local before, gold, enemy_gold = shop.inventory(unit), player.gold, enemy.gold
        local max_hp, current_hp, resistance = unit.max_hitpoints, unit.hitpoints, unit:resistance_against("blade", false)
        local overlays = table.concat(unit.overlays, ",")
        local ok, reason = shop.sell(target or unit.id, slot, id)
        assert(not ok and reason == expected, "Wrong sale rejection: " .. tostring(reason))
        assert(player.gold == gold and enemy.gold == enemy_gold, "Rejected sale changed gold")
        check_inventory(unit, before)
        assert(unit.max_hitpoints == max_hp and unit.hitpoints == current_hp
            and unit:resistance_against("blade", false) == resistance and table.concat(unit.overlays, ",") == overlays,
            "Rejected sale changed item effects")
    end
    local function sell(slot, id, payout)
        local choice = check_sell_choice(unit, slot, id, payout)
        local gold = player.gold
        assert(shop.sell(unit.id, choice.slot, choice.item_id))
        shop_effects.refresh(unit)
        assert(player.gold == gold + payout, "Wrong sale payout for " .. id)
    end
    local view = assert(shop.status(unit.id))
    assert(shop.capacity == 3 and view.gold == 100 and #view.offers == 28)
    for _, offer in ipairs(view.offers) do
        local item = offer.item
        local price = item.purchase_gold or item.recipe.total_gold
        assert(offer.action == "buy" and offer.available == (price <= view.gold) and offer.full_price == price
            and offer.credit == 0 and offer.net_price == price, "Wrong price with empty inventory for " .. item.id)
    end
    local function expect_offer(id, full, credit, net, reason)
        for _, offer in ipairs(assert(shop.status(unit.id)).offers) do
            if offer.item.id == id then
                assert(offer.action == "buy" and offer.full_price == full and offer.credit == credit
                    and offer.net_price == net and offer.available == (reason == nil) and offer.reason == reason,
                    "Wrong offer for " .. id)
                return
            end
        end
        error("Missing offer for " .. id)
    end
    local ok, reason = shop.interact(unit.id, function() error("AI opened the player shop") end)
    assert(not ok and reason == "cancelled" and player.gold == 100)
    check_shop_session(unit)
    unit.variables.cp_shop_inventory = nil
    player.gold = 100
    expect_rejected("cp254-wooden-shield", "wrong_side", hero(1).id)
    expect_rejected("cp254-wooden-shield", "no_live_hero", "missing_hero")
    expect_rejected("cp254-wooden-shield", "no_live_hero", "ne_fountain")
    expect_rejected("incorrect-id", "unknown_item")
    local x, y = unit.x, unit.y
    local loc = wesnoth.current.map.special_locations.sw_fountain
    local away_x, away_y = wesnoth.paths.find_vacant_hex(loc[1], loc[2], unit)
    assert(wesnoth.map.distance_between(away_x, away_y, loc[1], loc[2]) <= 2)
    units.to_map(unit, away_x, away_y)
    expect_rejected("cp254-wooden-shield", "outside_fountain")
    units.to_map(unit, x, y)
    player.gold = 19
    expect_rejected("cp254-wooden-shield", "insufficient_gold")
    assert(unit.variables.cp_shop_inventory == nil, "Rejected action created inventory state")

    player.gold = 100
    purchase("cp254-wooden-shield", 20)
    purchase("cp254-iron-rivet", 10)
    expect_offer("cp254-snare-staff", 54, 0, 54)
    purchase(check_shop_choice(unit, "cp254-snare-staff", true, 54, {}), 54)
    check_inventory(unit, { "cp254-wooden-shield", "cp254-iron-rivet", "cp254-snare-staff" })
    unit.variables.cp_shop_inventory = nil

    player.gold = 100
    purchase("cp254-wooden-shield", 20)
    purchase("cp254-iron-rivet", 10)
    purchase("cp254-ward-bead", 10)
    purchase("cp254-bulwark-shield", 12)
    check_inventory(unit, { [1] = "cp254-bulwark-shield", [3] = "cp254-ward-bead" })
    expect_offer("cp254-spellguard-shield", 48, 10, 38)
    local ward = { "Slot 3: Ward Bead" }
    check_shop_choice(unit, "cp254-spellguard-shield", true, 38, ward, true)
    purchase(check_shop_choice(unit, "cp254-spellguard-shield", true, 38, ward), 38)
    check_inventory(unit, { [1] = "cp254-bulwark-shield", [3] = "cp254-spellguard-shield" })
    check_sell_choice(unit, 2)
    expect_sale_rejected(0, "cp254-bulwark-shield", "invalid_slot")
    expect_sale_rejected(4, "cp254-bulwark-shield", "invalid_slot")
    expect_sale_rejected(1.5, "cp254-bulwark-shield", "invalid_slot")
    expect_sale_rejected("1", "cp254-bulwark-shield", "invalid_slot")
    expect_sale_rejected(1, "wrong-id", "item_mismatch")
    expect_sale_rejected(1, "cp254-spellguard-shield", "item_mismatch")
    expect_sale_rejected(1, "cp254-bulwark-shield", "wrong_side", hero(1).id)
    expect_sale_rejected(1, "cp254-bulwark-shield", "no_live_hero", "missing_hero")
    units.to_map(unit, away_x, away_y)
    expect_sale_rejected(1, "cp254-bulwark-shield", "outside_fountain")
    units.to_map(unit, x, y)
    unit.hitpoints = unit.max_hitpoints
    sell(1, "cp254-bulwark-shield", 21) -- Resale uses full price, not combine fee.
    check_inventory(unit, { [3] = "cp254-spellguard-shield" })
    check_no_item_overlay(unit)
    assert(unit.max_hitpoints == hp + 3 and unit.hitpoints == hp + 3 and unit:resistance_against("blade", false) == blade + 10,
        "Sold Bulwark Shield left HP or blade resistance behind")
    expect_sale_rejected(1, "cp254-bulwark-shield", "item_mismatch")
    purchase("cp254-wooden-shield", 20)
    check_inventory(unit, { [1] = "cp254-wooden-shield", [3] = "cp254-spellguard-shield" })
    expect_sale_rejected(1, "cp254-bulwark-shield", "item_mismatch")
    sell(1, "cp254-wooden-shield", 10)
    sell(3, "cp254-spellguard-shield", 24)
    check_inventory(unit, {})
    check_no_item_overlay(unit)
    for object in wml.child_range(wml.get_child(unit.__cfg, "modifications"), "object") do
        assert(object.id ~= "cp_shop_effects", "Selling the last item left the effect object")
    end

    player.gold = 100
    purchase("cp254-wooden-shield", 20)
    purchase("cp254-wooden-shield", 20)
    purchase("cp254-iron-rivet", 10)
    check_inventory(unit, { "cp254-wooden-shield", "cp254-wooden-shield", "cp254-iron-rivet" })
    check_no_item_overlay(unit)
    assert(unit.max_hitpoints == hp + 6 and unit:resistance_against("blade", false) == blade + 10,
        "Duplicate shields or rivet did not grant their stats")
    sell(2, "cp254-wooden-shield", 10)
    check_inventory(unit, { [1] = "cp254-wooden-shield", [3] = "cp254-iron-rivet" })
    check_no_item_overlay(unit)
    assert(unit:resistance_against("blade", false) == blade + 10, "Sale removed the wrong duplicate bonus")
    expect_sale_rejected(2, "cp254-wooden-shield", "item_mismatch")
    purchase("cp254-wooden-shield", 20)
    check_inventory(unit, { "cp254-wooden-shield", "cp254-wooden-shield", "cp254-iron-rivet" })
    expect_rejected("cp254-wooden-shield", "inventory_full")
    expect_offer("cp254-snare-staff", 54, 0, 54, "inventory_full")
    expect_rejected("cp254-snare-staff", "inventory_full")
    check_shop_choice(unit, "cp254-snare-staff", false, 54, {})
    local ingredients = { "Slot 1: Wooden Shield", "Slot 3: Iron Rivet" }
    player.gold = 11
    expect_offer("cp254-bulwark-shield", 42, 30, 12, "insufficient_gold")
    expect_rejected("cp254-bulwark-shield", "insufficient_gold")
    check_shop_choice(unit, "cp254-bulwark-shield", false, 12, ingredients)
    player.gold = 12
    purchase(check_shop_choice(unit, "cp254-bulwark-shield", true, 12, ingredients), 12)
    check_inventory(unit, { "cp254-bulwark-shield", "cp254-wooden-shield" })
    check_no_item_overlay(unit)
    player.gold = 22
    purchase("cp254-iron-rivet", 10)
    purchase("cp254-bulwark-shield", 12)
    check_inventory(unit, { "cp254-bulwark-shield", "cp254-bulwark-shield" })
    assert(unit.max_hitpoints == hp + 7 and unit:resistance_against("blade", false) == blade + 12,
        "Identical shield bonuses should not stack")
    sell(1, "cp254-bulwark-shield", 21)
    player.gold = 56
    purchase("cp254-bastion-shield", 56)
    check_inventory(unit, { "cp254-bastion-shield", "cp254-bulwark-shield" })
    player.gold = 46
    local vision, max_moves = unit.vision, unit.max_moves
    purchase("cp254-wayfinder-boots", 46)
    assert(unit.vision == vision + 2 and unit.max_moves == max_moves + 1 and shop_effects.recovery(unit) == 2)
    unit.moves = unit.max_moves
    sell(3, "cp254-wayfinder-boots", 23)
    assert(unit.vision == vision and unit.max_moves == max_moves and unit.moves == max_moves
        and shop_effects.recovery(unit) == 0, "Sold Wayfinder Boots left movement, vision, or recovery behind")
    local restored = units.create(unit.__cfg)
    check_inventory(restored, { "cp254-bastion-shield", "cp254-bulwark-shield" })
    check_no_item_overlay(restored)
    equipped_hero_hp, equipped_hero_blade = hp + 12, blade + 28
    assert(restored.max_hitpoints == equipped_hero_hp
        and restored:resistance_against("blade", false) == equipped_hero_blade,
        "Different shield bonuses did not stack or survive serialization")
    player.gold = original_gold
end

function actions.cp_test_refresh()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if turn == 3 and (side == 1 or side == 7) then check_restoration(side) end
    if side == 2 and turn >= 17 and turn < 22 then
        assert(not units.get(defeated_hero) and has_respawn_statue(2), "Rank 20 hero respawned early")
        return
    end
    if side == 2 and turn == 22 then
        local unit = assert(units.get(defeated_hero), "Rank 20 hero did not respawn after six rounds")
        assert(unit.variables.cp_hero_rank == 20 and not has_respawn_statue(2))
    end
    if side <= 2 then
        local unit = hero(side)
        if side == 1 then check_day_night(turn) end
        local night = (turn - 1) % #phases >= 4
        local rework = unit.variables.cp_hero_rework == true
        local branch = rework and "aimed_shot" or "mobility"
        local mobility = unit.variables.cp_upgrade_mobility or 0
        assert(unit.vision == 5 + mobility - (night and 2 or 0), "Wrong hero vision on turn " .. turn)
        if side == 1 and turn == 5 then
            local scout = assert(units.get("pursuit_test"))
            assert(scout.vision == 1, "Night vision fell below its minimum")
            scout:erase()
        elseif side == 2 and turn == 5 then
            local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
            unit.experience = 28
            assert(progression.purchase(unit, branch) and unit.vision == (rework and 3 or 4),
                "First night upgrade changed sight incorrectly")
            assert(progression.purchase(unit, branch) and unit.vision == (rework and 3 or 5),
                "Second night upgrade changed sight incorrectly")
        elseif side == 2 and turn == 6 then
            local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
            assert(unit.id == defeated_hero and progression.rank(unit, branch) == 2
                and unit.experience == 6 and unit.max_experience == 14, "Night respawn did not preserve the upgraded hero")
            assert(unit.__cfg.image == wesnoth.unit_types[unit.type].image, "Respawn changed the hero sprite")
            check_inventory(unit, { "cp254-bastion-shield", "cp254-bulwark-shield" })
            check_no_item_overlay(unit)
            assert(unit.max_hitpoints == equipped_hero_hp
                and unit:resistance_against("blade", false) == equipped_hero_blade,
                "Respawned hero kept the items but lost their bonuses")
            shop_regression.assert_no_control(unit)
            upgraded_upkeep = unit.upkeep
        elseif side == 2 and turn == 7 then
            assert(unit.max_experience == 14 and unit.upkeep == upgraded_upkeep, "Dawn changed non-vision hero stats")
        end
        if turn == 1 then
            wesnoth.require("~add-ons/wesnoth-crownstone/tests/first_turn_shop.lua")(unit)
            check_inventory(unit, {})
            local expected = side == 1 and "CP_Hero_Vanguard" or "CP_Hero_Archer"
            assert(unit.type == expected and not unit.status.invulnerable, "Selected hero not placed: " .. unit.type)
            assert(unit.moves == 0 and unit.attacks_left == 0, "Hero can move or attack during the draft")
            if side == 2 then assert(hero(1).type ~= unit.type, "Opposing teams drafted the same hero") end
            if side == 1 then
                check_hero_roles()
                check_progression()
                wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/hero_rework_progression.lua")()
                check_hero_combat()
                wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/combat_forecast.lua")()
                wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/combat_visuals.lua")()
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
            assert(not (unit.status.poisoned or unit.status.slowed or unit.status.petrified or unit.status.unhealable
                or unit.status.uncovered or unit.variables.cp_burn_turns or unit.variables.cp_burn_source
                or unit.variables.cp_burn_previous_halo) and unit.halo == "halo/illuminates-aura.png",
                "Respawn did not clear harmful statuses and restore the original halo")
            local spawn = wesnoth.current.map.special_locations["2"]
            assert(unit.x == spawn.x and unit.y == spawn.y and not has_respawn_statue(2),
                "Respawn did not use the fountain spawn or clear its statue")
            local objects = {}
            for item in wml.child_range(wml.get_child(unit.__cfg, "modifications"), "object") do
                objects[item.id] = (objects[item.id] or 0) + 1
            end
            local vars = unit.variables
            assert(objects.cp_combat_auras == 1 and not objects.cp_battle_effects and not vars.cp_battle_effects
                and not vars.cp_combat_snapshot and not vars.cp_snap_resistance and not vars.cp_shock_chain
                and not vars.cp_before_attack_moves and unit:resistance_against("blade", false) == respawn_blade,
                "Respawn kept stale combat state")
            shop_regression.assert_no_control(unit)
            assert(unit.moves == unit.max_moves and unit.attacks_left == unit.max_attacks,
                "Pending shop controls restricted the respawned hero")
            check_shop(unit)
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
        if side == 2 and turn == 2 then shop_regression.recipes(unit, check_inventory, check_shop_choice) end
        shop_regression.after_refresh(side, turn)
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
        for id, missing in pairs { sw_crownstone = { 3, 1, 0 }, sw_north_barracks = { 5, 3, 1 }, sw_south_barracks = { 0, 0, 0 } } do
            local building = units.get(id)
            assert(building.max_hitpoints - building.hitpoints == missing[turn - 1], "Wrong structure recovery: " .. id)
        end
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
            assert(unit:matches { ability = "cp_structure_recovery" } == (unit.type ~= "CP_Fountain"), "Wrong recovery tooltip: " .. unit.type)
            if unit.type:match("_Tower$") then
                assert(unit.max_moves == 0 and #unit.attacks == 0, "Aura towers must not retaliate")
                assert(unit:matches { ability = "cp_tower_aura" }, "Tower lacks its aura tooltip")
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
            assert(burned.hitpoints == 8 and not burned.status.poisoned and not burned.status.slowed,
                "Burn should deal only the outer tower pulse, with no lingering status")
            burned:erase()
            units.get("enemy_overlap").moves = 0
            units.get("enemy_overlap").attacks_left = 0
            for _, id in ipairs { "friendly_outer", "friendly_edge", "friendly_guard", "outside_edge" } do
                units.get(id):erase()
            end
        else
            assert(units.get("enemy_overlap").hitpoints == 24, "Overlapping towers should deal only the 24 HP guard pulse")
            local duelist = units.get("guard_pulse_duelist")
            assert(duelist and duelist.hitpoints == 10, "A full-health Duelist must survive one guard pulse at 10 HP")
            assert(duelist.variables.cp_took_damage, "Guard pulse did not interrupt hero recovery")
            assert(not units.get("enemy_lethal"), "Tower pulse was not lethal to a second enemy")
            assert(units.get("enemy_protected").hitpoints == 14, "A protected enemy inner tower did not deal 16 damage")
            local poisoned = units.get("enemy_outer")
            assert(poisoned.hitpoints == 8 and not poisoned.status.poisoned and not poisoned.status.slowed,
                "Poison should deal only the outer tower pulse, with no lingering status")
            for _, id in ipairs { "enemy_overlap", "enemy_protected", "enemy_outer", "guard_pulse_duelist",
                "aura_overlap_inner" } do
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
            assert(not wml.variables.cp_match_result, "Result existed before Crownstone death")
            kill_as("ne_crownstone", hero(1), 0)
            assert(wesnoth.scenario.end_level_data, "Crownstone death did not end the game")
            local result = assert(wml.variables.cp_match_result, "Crownstone death did not record the result")
            assert(result.winner_side == 7 and result.turn == turn, "Incorrect winner or final turn")
            wesnoth.log("warn", "Crownstone Pass smoke test passed")
        end
    end
end

function actions.cp_test_end_turn()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    shop_regression.after_end_turn(side, turn)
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
    if turn == 16 and side == 8 then
        local opponent = hero(2)
        defeated_hero = opponent.id
        -- Keep the native level unchanged so this must use the hero rank.
        opponent.variables.cp_hero_rank = 20
        actions.kill { id = defeated_hero, fire_event = true }
        assert(has_respawn_statue(2) and wml.variables["cp_respawn_2.turn"] == 22,
            "Rank 20 death did not schedule a six-round countdown")
    end
    if turn == 5 and side == 8 then
        local opponent = hero(2)
        opponent.variables.cp_shop_pin_immune = turn + 1
        opponent.variables.cp_shop_slow_immune = turn + 1
        kill_as(opponent.id, hero(1), 24)
    end
    if turn == 1 and side == 8 then
            local killer, opponent = hero(1), hero(2)
            local gold = wesnoth.sides[1].gold
            defeated_hero = opponent.id
            -- A hero that dies during combat is saved with its combat state.
            -- Respawn must not keep it, or an object from an older version.
            respawn_blade = opponent:resistance_against("blade", false)
            opponent:add_modification("object", { id = "cp_battle_effects",
                tag.effect { apply_to = "resistance", tag.resistance { blade = -25 } } })
            opponent.variables.cp_battle_effects = true
            opponent.variables.cp_combat_snapshot = 1
            opponent.variables.cp_snap_resistance = 25
            opponent.variables.cp_shock_chain = 2
            opponent.variables.cp_before_attack_moves = 3
            assert(opponent:resistance_against("blade", false) == respawn_blade + 50, "Stale respawn fixture not applied")
            opponent.experience = 6
            opponent.status.poisoned, opponent.status.petrified = true, true
            opponent.status.unhealable, opponent.status.uncovered = true, true
            shop_regression.seed_control(opponent, turn + 1)
            opponent.variables.cp_shop_control_hit = { target = killer.id, daze = true }
            opponent.variables.cp_burn_turns = 3
            opponent.variables.cp_burn_source = killer.id
            opponent.variables.cp_burn_previous_halo = "halo/illuminates-aura.png"
            opponent.halo = "halo/fire-aura.png~SCALE(62,62)"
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
