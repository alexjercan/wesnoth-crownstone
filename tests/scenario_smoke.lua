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

-- Destroy the outer tower, inner tower and barracks gate of a lane. This
-- exposes the barracks, but not the guards.
local function breach_lane(prefix, killer)
    local outer, inner, gate, barracks = prefix .. "_outer_tower", prefix .. "_inner_tower", prefix .. "_gate", prefix .. "_barracks"
    assert(not is_protected(outer) and is_protected(inner) and is_protected(gate) and is_protected(barracks))
    kill_as(outer, killer, 25)
    assert(not is_protected(inner) and is_protected(gate) and is_protected(barracks), "Outer tower unlocked the wrong objectives")
    kill_as(inner, killer, 25)
    assert(not is_protected(gate) and is_protected(barracks), "Inner tower did not unlock only its barracks gate")
    kill_as(gate, killer, 25)
    assert(not is_protected(barracks), "Barracks gate did not unlock its barracks")
    if units.get("ne_north_barracks") and units.get("ne_south_barracks") then
        assert(is_protected("ne_north_base_tower") and is_protected("ne_south_base_tower"),
            "A barracks gate must not unlock the guards")
    end
end

-- Run after the first barracks falls.
local function kill_guards(killer)
    assert(not is_protected("ne_north_base_tower") and not is_protected("ne_south_base_tower"),
        "The first barracks must unlock both guards")
    assert(is_protected("ne_crownstone"), "A barracks unlocked the Crownstone before both guards fell")
    local guard = units.get("ne_north_base_tower").loc
    kill_as("ne_north_base_tower", killer, 25)
    -- No SW unit sees the ruin, so it is in fog again.
    assert(wesnoth.sides.is_fogged(1, guard), "A destroyed guard left a clear hex in the enemy view")
    assert(is_protected("ne_crownstone"), "A single remaining guard must protect the Crownstone")
    kill_as("ne_south_base_tower", killer, 25)
    assert(not is_protected("ne_crownstone"), "Both fallen guards must expose the Crownstone")
    assert(units.get("ne_south_barracks") and is_protected("ne_south_barracks"),
        "The other barracks must stay protected until its gate falls")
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
    [4] = { 4, 38, 20 }, -- Fountain boundary: +10 HP despite a hit.
    [9] = { 5, 39, 11 }, -- Just outside the fountain after respawn.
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

local function split_fixture(list)
    for _, spec in ipairs(list) do
        local id, x, y = table.unpack(spec)
        assert(not units.get(x, y), "Tower split fixture hex is occupied: " .. id)
        aura_creep(id, x, y, 10)
    end
end

-- Enemy heroes and creeps within range of a tower.
local function split_targets(id)
    local tower = assert(units.get(id), "Missing tower " .. id)
    local count = 0
    for _, unit in ipairs(units.find_on_map { tag.filter_location { x = tower.x, y = tower.y, radius = 3 } }) do
        if (unit.variables.cp_hero or unit.variables.cp_lane) and wesnoth.sides.is_enemy(unit.side, tower.side) then
            count = count + 1
        end
    end
    return count
end

local function setup_restoration()
    local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
    local function burn(unit)
        unit.variables.cp_burn_previous_halo = ""
        unit.variables.cp_burn_turns = 2
        unit.variables.cp_burn_damage = 2
        unit.halo = combat.BURN_HALO
    end
    local function probe(id, name, side, x, y, rank)
        local unit = units.create { type = "CP_Hero_" .. name, id = id, side = side, random_traits = false }
        unit.variables.cp_hero = true
        if rank then unit.variables[name == "Lightkeeper" and "cp_upgrade_radiant_mend" or "cp_upgrade_frost_mend"] = rank end
        unit.variables.cp_took_damage = true
        unit.hitpoints = 10
        unit.resting = false
        units.to_map(unit, x, y)
        return unit
    end

    probe("restoration_weak", "Lightkeeper", 1, 20, 19, 2)
    probe("restoration_strong", "Frostcaller", 1, 20, 21, 4)
    probe("restoration_off_side", "Frostcaller", 7, 21, 20, 4)
    aura_creep("restoration_overlap", 20, 20, 10)
    units.get("restoration_overlap").max_hitpoints = 40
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

    probe("restoration_late", "Lightkeeper", 7, 25, 21, 1)
    probe("restoration_late_ally", "Rider", 1, 25, 22)
    probe("restoration_late_partner", "Frostcaller", 7, 25, 19, 4)
    burn(probe("restoration_burning_hero", "Vanguard", 1, 25, 20))
end

local function check_restoration(side)
    local overlap = units.get("restoration_overlap")
    local cross_side = units.get("restoration_cross_side")
    local burning_hero = units.get("restoration_burning_hero")
    local item_ally = assert(units.get("restoration_item_ally"))
    local late_ally = units.get("restoration_late_ally")
    if side == 1 then
        -- Each healer heals and cleanses at the start of its own turn.
        assert(units.get("restoration_same_side").hitpoints == 18
            and not units.get("restoration_same_side").variables.cp_burn_turns,
            "A healer on the same side must cleanse before the Burn tick and heal once")
        -- Only the Frostcaller on side 7 is next to the Lightkeeper. No healer heals itself.
        assert(units.get("restoration_weak").hitpoints == 10 and units.get("restoration_strong").hitpoints == 10,
            "A healer on side 7 healed on side 1's turn, or a healer healed itself: "
            .. units.get("restoration_weak").hitpoints .. ", " .. units.get("restoration_strong").hitpoints)
        assert(overlap.hitpoints == 22 and cross_side.hitpoints == 14,
            "Healers on side 1 must heal allies on another side on side 1's turn: "
            .. overlap.hitpoints .. ", " .. cross_side.hitpoints)
        local full_hp = units.get("restoration_full_hp")
        assert(full_hp.hitpoints == full_hp.max_hitpoints and not (full_hp.status.poisoned or full_hp.status.slowed
            or full_hp.status.petrified or full_hp.variables.cp_burn_turns) and (full_hp.halo or "") == "",
            "A healer must cleanse an ally on another side at the start of the healer's turn, even at full HP")
        assert(burning_hero.hitpoints == 8 and burning_hero.variables.cp_burn_turns == 1,
            "Burn must tick on the burning unit's turn before healers on a later side act: " .. burning_hero.hitpoints)
        assert(late_ally.hitpoints == 10 and item_ally.hitpoints == 10,
            "A healer on side 7 healed on side 1's turn")
        -- Hold the side 1 units in place until the creeps' turn.
        for _, name in ipairs { "weak", "strong", "burning_hero", "late_ally", "item_ally" } do
            local unit = units.get("restoration_" .. name)
            unit.moves, unit.attacks_left = 0, 0
        end
    else
        assert(overlap.hitpoints == 30, "Every adjacent healer must heal on its own turn: " .. overlap.hitpoints)
        assert(cross_side.hitpoints == 14 and units.get("restoration_same_side").hitpoints == 18,
            "A unit healed again without a healer on side 7")
        assert(units.get("restoration_weak").hitpoints == 18, "A healer on side 7 did not heal a hero on side 1")
        assert(burning_hero.hitpoints == 18 and not burning_hero.variables.cp_burn_turns
            and (burning_hero.halo or "") == "", "Healers on side 7 must heal and cleanse on their own turn")
        assert(late_ally.hitpoints == 12, "A rank 1 healer must heal every adjacent ally")
        assert(item_ally.hitpoints == 12, "Banner Buckler did not heal an ally on another side")
        for _, name in ipairs { "frost_full", "radiant_full", "frost_low_full", "mender_full" } do
            local unit = assert(units.get("restoration_" .. name))
            if name == "frost_low_full" then
                assert(unit.status.slowed and unit.status.petrified and unit.variables.cp_frozen_crossing
                    and unit.variables.cp_burn_turns == 1, "Rank-3 Frost Mend cleansed")
            else
                assert(unit.hitpoints == unit.max_hitpoints)
                assert(not (unit.status.slowed or unit.status.petrified
                    or unit.variables.cp_frozen_crossing or unit.variables.cp_shop_daze_turn
                    or unit.variables.cp_burn_turns) and (unit.halo or "") == "",
                    "A cleanse before the Burn tick missed a full-HP allied creep: " .. name)
            end
            unit:erase()
        end
        for _, name in ipairs { "radiant", "frost_low", "mender", "item_ally", "item_healer", "weak", "strong",
            "off_side", "overlap", "cross_side", "same_side", "full_hp", "late", "burning_hero", "late_ally",
            "late_partner" } do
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
        aura_creep("restoration_frost_full", 22, 20, 20)
        aura_creep("restoration_radiant_full", 29, 23, 20)
        aura_creep("restoration_frost_low_full", 29, 19, 20)
        units.get("restoration_mender").variables.cp_shop_inventory = { slot1 = "cp254-menders-staff" }
        aura_creep("restoration_mender_full", 29, 27, 20)
        for _, name in ipairs { "frost_full", "radiant_full", "frost_low_full", "mender_full" } do
            local unit = assert(units.get("restoration_" .. name))
            unit.hitpoints = unit.max_hitpoints
            unit.status.slowed, unit.status.petrified = true, true
            unit.variables.cp_shop_daze_turn = 4
            unit.variables.cp_frozen_crossing = 3
            unit.variables.cp_burn_turns = 2
            unit.variables.cp_burn_damage = 2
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
        units.to_map(unit, 38, 18)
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
        aura_creep("enemy_overlap", 34, 3, 48)
        aura_creep("burn_target", 6, 15, 16, 8)
    elseif side == 8 and turn == 2 then
        for _, lane in ipairs { "north", "south" } do
            local guard = units.get("ne_" .. lane .. "_base_tower")
            assert(wesnoth.map.distance_between(34, 3, guard.x, guard.y) <= 3, "Invalid overlap fixture")
        end
        -- This weaker tower sorts before both guards in the pulse scan.
        local inner = units.create { type = "CP_Inner_Tower", id = "aura_overlap_inner", side = 8 }
        assert(not units.get(34, 6) and wesnoth.map.distance_between(34, 3, 34, 6) <= 3,
            "Invalid mixed-tier overlap fixture")
        units.to_map(inner, 34, 6)
        local duelist = units.create {
            type = "CP_Hero_Duelist", id = "guard_pulse_duelist", side = 1, random_traits = false,
        }
        duelist.variables.cp_hero = true
        assert(not units.get(33, 3), "Duelist fixture hex is occupied")
        units.to_map(duelist, 33, 3)
        assert(duelist.max_hitpoints == 28 and duelist.hitpoints == 28, "Duelist must start at full 28 HP")
        local nearby = units.find_on_map { side = 8, ability = "cp_tower_aura", tag.filter_location {
            x = duelist.x, y = duelist.y, radius = 3,
        } }
        assert(#nearby == 1 and nearby[1].type == "CP_Base_Tower", "Duelist must face one guard pulse")
        assert(units.get("enemy_overlap").hitpoints == 48, "Damage fired on the target's turn")
        aura_creep("enemy_lethal", 34, 4, 8)
        -- The HP warning shows the share with the current positions.
        local interface = wesnoth.interface
        local displayed, viewing = interface.get_displayed_unit, interface.get_viewing_side
        interface.get_displayed_unit = function() return duelist end
        interface.get_viewing_side = function() return 1, true end
        local ok, report = pcall(interface.game_display.unit_status)
        interface.get_displayed_unit, interface.get_viewing_side = displayed, viewing
        assert(ok, report)
        local tips = {}
        for element in wml.child_range(report, "element") do tips[#tips + 1] = tostring(element.tooltip) end
        local text = table.concat(tips, "\n")
        assert(text:find("Tower aura: -8 HP", 1, true), "The HP warning must show the split share: " .. text)
        aura_creep("enemy_outer", 35, 29, 16)
        assert(is_protected("ne_south_inner_tower"), "Damage test requires a protected inner tower")
        aura_creep("enemy_protected", 38, 18, 30)
        -- The south Outer Tower splits 8 as 3/3/2: two targets at distance 1, one at 2.
        split_fixture({ { "split_near", 34, 27 }, { "split_far", 35, 30 } })
        assert(split_targets("ne_south_outer_tower") == 3, "Unexpected targets near the south Outer Tower")
    elseif side == 8 and turn == 3 then
        -- 8 among four targets, with one on the range edge and one just outside it.
        split_fixture({ { "split_a", 35, 29 }, { "split_b", 35, 30 }, { "split_edge", 35, 31 }, { "split_d", 33, 28 },
            { "split_out", 35, 32 } })
        assert(split_targets("ne_south_outer_tower") == 4, "Unexpected targets near the south Outer Tower")
    elseif side == 8 and turn == 4 then
        -- More targets than damage points: nine targets share 8 damage.
        split_fixture({ { "crowd_1", 34, 27 }, { "crowd_2", 34, 28 }, { "crowd_3", 35, 27 }, { "crowd_4", 35, 29 },
            { "crowd_5", 36, 27 }, { "crowd_6", 36, 28 }, { "crowd_7", 33, 28 }, { "crowd_8", 34, 29 }, { "crowd_9", 36, 29 } })
        assert(split_targets("ne_south_outer_tower") == 9, "Unexpected targets near the south Outer Tower")
    elseif side == 7 and turn == 3 then
        local outer = units.get("sw_south_outer_tower")
        assert(outer.hitpoints == outer.max_hitpoints - 3, "Native rest healing stacked with tower recovery")
        local ally = hero(1)
        units.to_map(ally, 8, 27)
        ally.hitpoints = 12
        aura_creep("pursuit_test", 6, 23, 20)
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
        if tower then assert(tower.vision == (phase >= 5 and 1 or 3), "Wrong tower vision on turn " .. turn) end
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

local function check_hero_combat()
    local progression = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
    local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
    local function spawn(name, side, x, y)
        assert(not units.get(x, y), "Occupied combat fixture")
        local unit = units.create { type = "CP_Hero_" .. name, side = side, random_traits = false }
        unit.variables.cp_hero = true
        progression.initialize(unit)
        units.to_map(unit, x, y)
        return unit
    end
    local x, y = 16, 24
    local next_hex = wesnoth.map.get_direction(x, y, "ne")

    local mage, shield = spawn("Pyromancer", 2, x, y), spawn("Shieldbearer", 1, next_hex.x, next_hex.y)
    local original_halo, hp = shield.halo, shield.hitpoints
    mage.variables.cp_upgrade_ember_brand = 4
    wml.variables.damage_inflicted = 10
    wesnoth.game_events.fire("attacker hits", mage.x, mage.y, shield.x, shield.y)
    wml.variables.damage_inflicted = nil
    assert(shield.variables.cp_burn_turns == 2 and shield.halo == combat.BURN_HALO,
        "Ember Brand did not apply burning and its visual")
    combat.burn_turn(1)
    assert(shield.hitpoints == hp - 6 and shield.variables.cp_burn_turns == 1, "Burn must deal the stored tick")
    combat.burn_turn(1)
    assert(shield.hitpoints == hp - 12 and not shield.variables.cp_burn_turns and shield.halo == original_halo,
        "Burn or its visual did not expire after two turns")
    mage:erase()
    shield:erase()

    local duelist = spawn("Duelist", 1, x, y)
    local crit_target = spawn("Vanguard", 2, next_hex.x, next_hex.y)
    duelist.variables.cp_upgrade_critical_strike = 5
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
    assert(progression.hero_rank(recruit) == 3, "Native pre advance did not resolve both affordable hero upgrades")
    assert(recruit.experience == 3 and recruit.max_experience == 16 and recruit.level == 3,
        "Native advancement spent overflow or did not match the hero level")
    -- Stop one rank short of the cap. A level-20 hero with 50 XP must advance at once.
    recruit.experience = 0
    for rank = 3, 19 do recruit.experience = recruit.experience + progression.cost(rank) end
    recruit:advance(false, true)
    assert(progression.hero_rank(recruit) == 20 and recruit.experience == 0, "Fixture did not reach level 20")
    recruit.experience = progression.cost(20)
    recruit:advance(false, true)
    assert(progression.hero_rank(recruit) == 21 and recruit.level == 21, "A level-20 hero did not advance")
    assert(recruit.experience == 0 and recruit.max_experience == progression.cost(21),
        "A max-level hero kept XP: " .. recruit.experience .. "/" .. recruit.max_experience)
    local function markers()
        return #wml.child_array(wml.get_child(recruit.__cfg, "modifications") or {}, "advancement")
    end
    local before = markers()
    recruit.experience = 500
    recruit:advance(false, true)
    assert(progression.hero_rank(recruit) == 21 and markers() == before and not recruit:matches { tag.filter_wml {
        tag.variables { cp_hero_rank = 20 } } }, "A max-level hero advanced again")
    progression.clamp_xp(recruit)
    assert(recruit.experience == 0, "Turn refresh did not clear max-level XP")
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
            assert(unit.max_moves == 7 and res.pierce > 100, "Rider should be fast and weak to pierce")
        end
    end
end

local function check_inventory(unit, expected)
    local slots = shop.inventory(unit)
    for i = 1, shop.capacity do
        assert(slots[i] == expected[i], "Unexpected item in slot " .. i .. ": " .. tostring(slots[i]))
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
        buy("cp254-bulwark-shield", 48)
        check_inventory(unit, { "cp254-bulwark-shield" })
        assert(tostring(dialog.slot_2_name.label) == "Empty", "Shop did not clear the consumed slot")
        dialog.slot_1_sell.on_button_click()
        assert(tostring(dialog.gold.label):find("74 gold", 1, true))
        assert(tostring(dialog.slot_1_name.label) == "Empty")
        return -2
    end)
    check_inventory(unit, {})
    assert(wesnoth.sides[unit.side].gold == 74)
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
                .. '<span color="#a4e7cd">+3 maximum HP</span>\n'
                .. '<span color="#a4e7cd">Recover +1 HP at the start of your turn</span>\n\nPin: '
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
    assert(shop.capacity == 3 and view.gold == 100 and #view.offers == 41)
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
    expect_offer("cp254-snare-staff", 68, 0, 68)
    purchase(check_shop_choice(unit, "cp254-snare-staff", true, 68, {}), 68)
    check_inventory(unit, { "cp254-wooden-shield", "cp254-iron-rivet", "cp254-snare-staff" })
    unit.variables.cp_shop_inventory = nil

    player.gold = 100
    purchase("cp254-wooden-shield", 20)
    purchase("cp254-iron-rivet", 10)
    purchase("cp254-cloak", 16)
    purchase("cp254-bulwark-shield", 22)
    check_inventory(unit, { [1] = "cp254-bulwark-shield", [3] = "cp254-cloak" })
    player.gold = 60
    expect_offer("cp254-spellguard-cloak", 52, 16, 36)
    local ward = { "Slot 3: Cloak" }
    check_shop_choice(unit, "cp254-spellguard-cloak", true, 36, ward, true)
    purchase(check_shop_choice(unit, "cp254-spellguard-cloak", true, 36, ward), 36)
    check_inventory(unit, { [1] = "cp254-bulwark-shield", [3] = "cp254-spellguard-cloak" })
    check_sell_choice(unit, 2)
    expect_sale_rejected(0, "cp254-bulwark-shield", "invalid_slot")
    expect_sale_rejected(4, "cp254-bulwark-shield", "invalid_slot")
    expect_sale_rejected(1.5, "cp254-bulwark-shield", "invalid_slot")
    expect_sale_rejected("1", "cp254-bulwark-shield", "invalid_slot")
    expect_sale_rejected(1, "wrong-id", "item_mismatch")
    expect_sale_rejected(1, "cp254-spellguard-cloak", "item_mismatch")
    expect_sale_rejected(1, "cp254-bulwark-shield", "wrong_side", hero(1).id)
    expect_sale_rejected(1, "cp254-bulwark-shield", "no_live_hero", "missing_hero")
    units.to_map(unit, away_x, away_y)
    expect_sale_rejected(1, "cp254-bulwark-shield", "outside_fountain")
    units.to_map(unit, x, y)
    unit.hitpoints = unit.max_hitpoints
    sell(1, "cp254-bulwark-shield", 26) -- Resale uses full price, not combine fee.
    check_inventory(unit, { [3] = "cp254-spellguard-cloak" })
    check_no_item_overlay(unit)
    assert(unit.max_hitpoints == hp + 7 and unit.hitpoints == hp + 7 and unit:resistance_against("blade", false) == blade,
        "Sold Bulwark Shield left HP or blade resistance behind")
    expect_sale_rejected(1, "cp254-bulwark-shield", "item_mismatch")
    purchase("cp254-wooden-shield", 20)
    check_inventory(unit, { [1] = "cp254-wooden-shield", [3] = "cp254-spellguard-cloak" })
    expect_sale_rejected(1, "cp254-bulwark-shield", "item_mismatch")
    sell(1, "cp254-wooden-shield", 10)
    sell(3, "cp254-spellguard-cloak", 26)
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
    assert(unit.max_hitpoints == hp + 9 and unit:resistance_against("blade", false) == blade + 20,
        "Duplicate shields or rivet did not grant their stats")
    sell(2, "cp254-wooden-shield", 10)
    check_inventory(unit, { [1] = "cp254-wooden-shield", [3] = "cp254-iron-rivet" })
    check_no_item_overlay(unit)
    assert(unit:resistance_against("blade", false) == blade + 10, "Sale removed the wrong duplicate bonus")
    expect_sale_rejected(2, "cp254-wooden-shield", "item_mismatch")
    purchase("cp254-wooden-shield", 20)
    check_inventory(unit, { "cp254-wooden-shield", "cp254-wooden-shield", "cp254-iron-rivet" })
    expect_rejected("cp254-wooden-shield", "inventory_full")
    expect_offer("cp254-snare-staff", 68, 0, 68, "inventory_full")
    expect_rejected("cp254-snare-staff", "inventory_full")
    check_shop_choice(unit, "cp254-snare-staff", false, 68, {})
    local ingredients = { "Slot 1: Wooden Shield", "Slot 3: Iron Rivet" }
    player.gold = 21
    expect_offer("cp254-bulwark-shield", 52, 30, 22, "insufficient_gold")
    expect_rejected("cp254-bulwark-shield", "insufficient_gold")
    check_shop_choice(unit, "cp254-bulwark-shield", false, 22, ingredients)
    player.gold = 22
    purchase(check_shop_choice(unit, "cp254-bulwark-shield", true, 22, ingredients), 22)
    check_inventory(unit, { "cp254-bulwark-shield", "cp254-wooden-shield" })
    check_no_item_overlay(unit)
    player.gold = 32
    purchase("cp254-iron-rivet", 10)
    purchase("cp254-bulwark-shield", 22)
    check_inventory(unit, { "cp254-bulwark-shield", "cp254-bulwark-shield" })
    assert(unit.max_hitpoints == hp + 14 and unit:resistance_against("blade", false) == blade + 30,
        "Identical shield bonuses must stack")
    player.gold = 38
    purchase("cp254-bastion-shield", 38)
    check_inventory(unit, { "cp254-bastion-shield", "cp254-bulwark-shield" })
    player.gold = 50
    local vision, max_moves = unit.vision, unit.max_moves
    purchase("cp254-wayfinder-boots", 50)
    assert(unit.vision == vision + 1 and unit.max_moves == max_moves + 1 and shop_effects.recovery(unit) == 4)
    unit.moves = unit.max_moves
    sell(3, "cp254-wayfinder-boots", 25)
    assert(unit.vision == vision and unit.max_moves == max_moves and unit.moves == max_moves
        and shop_effects.recovery(unit) == 2, "Sold Wayfinder Boots left movement, vision, or recovery behind")
    local restored = units.create(unit.__cfg)
    check_inventory(restored, { "cp254-bastion-shield", "cp254-bulwark-shield" })
    check_no_item_overlay(restored)
    equipped_hero_hp, equipped_hero_blade = hp + 14, blade + 35
    assert(restored.max_hitpoints == equipped_hero_hp
        and restored:resistance_against("blade", false) == equipped_hero_blade,
        "Different shield bonuses did not stack or survive serialization")
    player.gold = original_gold
end

-- Neutral camps: layout, first spawn, reset, attacks, and respawn.
local camps = wesnoth.require("~add-ons/wesnoth-crownstone/lua/camps.lua")
local towers = wesnoth.require("~add-ons/wesnoth-crownstone/lua/towers.lua")
local kill_feed = wesnoth.require("~add-ons/wesnoth-crownstone/lua/kill_feed.lua")
local CAMP_TYPES = { goblins = "CP_Camp_Goblin", bats = "CP_Camp_Bat", wolves = "CP_Camp_Wolf", gryphons = "CP_Camp_Gryphon" }
local camp_fixture = {}

local function camp(id)
    for _, entry in ipairs(camps.layout()) do
        if entry.id == id then return entry end
    end
    error("Missing camp " .. id)
end

local function camp_units(id)
    local found = {}
    for _, unit in ipairs(units.find_on_map { side = camps.SIDE }) do
        if unit.variables.cp_camp == id then found[#found + 1] = unit end
    end
    return found
end

local function on_camp(x, y)
    for _, entry in ipairs(camps.layout()) do
        for _, hex in ipairs(entry.hexes) do
            if hex[1] == x and hex[2] == y then return true end
        end
    end
end

-- A free hex at DISTANCE from the camp, and farther from every other camp hex.
local function camp_spot(id, distance, probe)
    local entry = camp(id)
    for _, h in ipairs(wesnoth.map.find { x = entry.hexes[1][1], y = entry.hexes[1][2], radius = distance }) do
        local nearest = 99
        for _, other in ipairs(camps.layout()) do
            for _, hex in ipairs(other.hexes) do
                nearest = math.min(nearest, wesnoth.map.distance_between(h.x, h.y, hex[1], hex[2]))
            end
        end
        if nearest == distance and not units.get(h.x, h.y) and probe:movement_on(wesnoth.current.map[h]) < 10 then
            return h.x, h.y
        end
    end
    error("No camp test hex at distance " .. distance .. " from " .. id)
end

-- A side 1 unit that the side 1 AI cannot move or attack with.
local function still_unit(name)
    local unit = units.create { type = "CP_SW_Creep_0", side = 1, id = name, random_traits = false }
    unit:add_modification("object", { tag.effect { apply_to = "movement", set = 0 },
        tag.effect { apply_to = "remove_attacks" } })
    return unit
end

local function camp_dummy(id, distance, name)
    local unit = still_unit(name)
    unit.max_hitpoints, unit.hitpoints = 200, 200
    local x, y = camp_spot(id, distance, unit)
    units.to_map(unit, x, y)
    return unit
end

local function check_camps(turn)
    local layout = camps.layout()
    if turn == 1 then
        assert(#layout == 8, "Expected 8 camps, got " .. #layout)
        local count = 0
        for _, entry in ipairs(layout) do
            local mirror = camp((entry.id:gsub("_sw_", "_XX_"):gsub("_ne_", "_sw_"):gsub("_XX_", "_ne_")))
            assert(#mirror.hexes == #entry.hexes, "Camp mirror differs: " .. entry.id)
            for index, hex in ipairs(entry.hexes) do
                count = count + 1
                local other = mirror.hexes[index]
                assert(other[1] == 41 - hex[1] and other[2] == 41 - hex[2], "Camp hex is not mirrored: " .. entry.id)
                for _, tower in ipairs(units.find_on_map { ability = "cp_tower_aura" }) do
                    assert(wesnoth.map.distance_between(hex[1], hex[2], tower.x, tower.y) > towers.RADIUS,
                        "A tower reaches camp " .. entry.id)
                end
            end
        end
        assert(count == 22, "Expected 22 camp hexes, got " .. count)
        -- Type, HP, defense, and each weapon as range:type:damage-strikes, with specials.
        local expected = {
            CP_Camp_Goblin = { 10, 40, "ranged:pierce:4-2" },
            CP_Camp_Bat = { 10, 40, "melee:blade:4-2" },
            CP_Camp_Wolf = { 20, 50, "melee:blade:6-2" },
            CP_Camp_Gryphon = { 30, 60, "melee:blade:6-3,ranged:impact:6-3" },
        }
        for id, spec in pairs(expected) do
            local unit = units.create { type = id, side = camps.SIDE, random_traits = false }
            local weapons = {}
            for _, attack in ipairs(unit.attacks) do
                local specials = attack.specials and #attack.specials or 0
                weapons[#weapons + 1] = attack.range .. ":" .. attack.type .. ":" .. attack.damage .. "-" .. attack.number
                    .. (specials > 0 and "+specials" or "")
            end
            local weapon_list = table.concat(weapons, ",")
            assert(unit.max_hitpoints == spec[1] and unit.max_moves == 0 and unit.level == 0
                and unit:defense_on(wesnoth.current.map[{ 10, 10 }]) == spec[2] and weapon_list == spec[3],
                string.format("Wrong camp type %s: %d HP, defense %d, %s", id, unit.max_hitpoints,
                    unit:defense_on(wesnoth.current.map[{ 10, 10 }]), weapon_list))
        end
        -- The Archer pays 1 move per forest hex from level 0. Other foot heroes pay 2.
        for type_id, cost in pairs { CP_Hero_Archer = 1, CP_Hero_Pyromancer = 2 } do
            local hero = units.create { type = type_id, side = 1, random_traits = false }
            for _, forest in ipairs { "Gs^Fds", "Gg^Fet", "Gs^Fms" } do
                assert(hero:movement_on(forest) == cost, string.format("%s pays %d moves on %s, expected %d",
                    type_id, hero:movement_on(forest), forest, cost))
            end
            assert(hero:movement_on("Gg") == 1 and hero:movement_on("Hh") == 2, type_id .. " changed its other move costs")
        end
        local line = tostring(kill_feed.describe({ kind = "denied", cause = "neutral", victim_type = "CP_Hero_Vanguard",
            victim_side = 1 }, false))
        assert(line:find("died to a neutral", 1, true), "Wrong neutral death line: " .. line)
        -- All camps are on the map from match start.
        for _, entry in ipairs(layout) do
            local found = camp_units(entry.id)
            assert(#found == #entry.hexes, "Camp did not spawn: " .. entry.id)
            for _, unit in ipairs(found) do
                assert(unit.type == CAMP_TYPES[entry.kind] and unit.hitpoints == unit.max_hitpoints
                    and unit.max_moves == 0 and unit.variables.cp_lane == "camp" and on_camp(unit.x, unit.y),
                    "Wrong camp creep in " .. entry.id)
                -- Camp creeps keep only the stock art: no stock traits or abilities.
                -- The add-on's own hidden aura hooks have cp_ ids.
                local cfg = unit.__cfg
                local mods = wml.get_child(cfg, "modifications")
                local traits = mods and wml.child_count(mods, "trait") or 0
                local stock = {}
                for _, ability in ipairs(wml.get_child(cfg, "abilities") or {}) do
                    local ability_id = ability[2].id or ability[1]
                    if not tostring(ability_id):find("^cp_") then stock[#stock + 1] = tostring(ability_id) end
                end
                assert(traits == 0 and #stock == 0, string.format("Camp creep %s has %d traits and stock abilities: %s",
                    unit.type, traits, table.concat(stock, ",")))
            end
        end
        local wolf = camp_units("camp_sw_wolves")[1]
        wolf.hitpoints = 5
        camp_fixture.wolf = wolf.id
        local goblin = camp_units("camp_sw_goblins")[1]
        goblin.hitpoints = 3
        camp_fixture.goblin = goblin.id
        camp_dummy("camp_sw_goblins", 2, "camp_watcher")
        camp_dummy("camp_ne_bats", 1, "camp_bait")
    elseif turn == 2 then
        assert(units.get(camp_fixture.wolf).hitpoints == units.get(camp_fixture.wolf).max_hitpoints,
            "A camp with no enemy near did not reset")
        assert(units.get(camp_fixture.goblin).hitpoints == 3, "A camp reset with an enemy 2 hexes away")
        units.get("camp_watcher"):erase()
        units.get("camp_bait"):erase()
        for _, unit in ipairs(camp_units("camp_sw_bats")) do
            actions.kill { id = unit.id, fire_event = true }
        end
        for _, unit in ipairs(camp_units("camp_ne_gryphons")) do
            actions.kill { id = unit.id, fire_event = true }
        end
    elseif turn == 3 then
        assert(#camp_units("camp_sw_bats") == 0, "A cleared camp respawned before turn 10")
    elseif turn == 9 then
        assert(#camp_units("camp_sw_bats") == 0, "A cleared camp respawned before turn 10")
        local hex = camp("camp_sw_bats").hexes[2]
        units.to_map(still_unit("camp_blocker"), hex[1], hex[2])
    elseif turn == 10 then
        assert(#camp_units("camp_sw_bats") == 0, "A camp respawned onto an occupied hex")
        assert(#camp_units("camp_ne_gryphons") == 2, "An empty camp did not respawn on turn 10")
        units.get("camp_blocker"):erase()
    elseif turn == 11 then
        assert(#camp_units("camp_sw_bats") == 0, "A blocked camp respawned before the next refill turn")
    elseif turn == 20 then
        local bats = camp_units("camp_sw_bats")
        assert(#bats == 3, "A camp did not respawn on turn 20")
        for _, entry in ipairs(layout) do
            assert(#camp_units(entry.id) <= #entry.hexes, "Camp creeps stacked: " .. entry.id)
        end
        wesnoth.log("warn", "Crownstone camp checks passed")
    end
end

-- Camp creeps attack an adjacent enemy and stay put otherwise.
local function check_camp_attacks(turn)
    if turn ~= 1 then return end
    local bait = units.get("camp_bait")
    local attacked = false
    for x, y in wesnoth.map.iter_adjacent(wesnoth.current.map, bait.x, bait.y) do
        local unit = units.get(x, y)
        if unit and unit.side == camps.SIDE and unit.attacks_left == 0 then attacked = true end
    end
    assert(attacked, "No camp creep attacked the adjacent enemy")
    for _, unit in ipairs(camp_units("camp_sw_wolves")) do
        assert(unit.attacks_left > 0, "A camp creep attacked with no enemy next to it")
    end
end

function actions.cp_test_refresh()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side == camps.SIDE then return check_camps(turn) end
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
            -- Regular rank 2 needs level 3, so the rework hero takes a second branch.
            assert(progression.purchase(unit, rework and "steady_aim" or branch) and unit.vision == (rework and 3 or 5),
                "Second night upgrade changed sight incorrectly")
        elseif side == 2 and turn == 6 then
            local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
            assert(unit.id == defeated_hero and progression.hero_rank(unit) == 2
                and progression.rank(unit, branch) == (rework and 1 or 2) and unit.experience == 6 and unit.max_experience == 14, "Night respawn did not preserve the upgraded hero")
            assert(unit.__cfg.image == wesnoth.unit_types[unit.type].image, "Respawn changed the hero sprite")
            check_inventory(unit, { "cp254-bastion-shield", "cp254-bulwark-shield" })
            check_no_item_overlay(unit)
            assert(unit.max_hitpoints == equipped_hero_hp
                and unit:resistance_against("blade", false) == equipped_hero_blade,
                "Respawned hero kept the items but lost their bonuses")
            shop_regression.assert_no_control(unit)
            upgraded_upkeep = unit.upkeep
        elseif side == 2 and turn == 7 then
            assert(unit.max_experience == 14 and unit.upkeep == upgraded_upkeep, "Dawn changed non-vision hero stats: " .. unit.max_experience .. " " .. tostring(unit.upkeep) .. " " .. tostring(upgraded_upkeep))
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
                wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/hero_rework_progression.lua")()
                check_hero_combat()
                wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/combat_forecast.lua")()
                wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/combat_rules.lua")()
                wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/hero_ai_rules.lua")()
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
                "Respawn kept stale combat state: " .. table.concat({ tostring(objects.cp_combat_auras),
                    tostring(objects.cp_battle_effects), tostring(vars.cp_combat_snapshot), tostring(vars.cp_snap_resistance),
                    unit:resistance_against("blade", false), respawn_blade }, " "))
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
    if side < 7 or side > 8 then return end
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
        -- A tower sees 4 hexes, one past its aura. The ford between the outer towers stays dark.
        for _, lane in ipairs { "north", "south" } do
            local outer = map.special_locations[team .. "_" .. lane .. "_outer_tower"]
            for _, hex in ipairs(wesnoth.map.find { x = outer.x, y = outer.y, radius = 4 }) do
                assert(not wesnoth.sides.is_fogged(player, hex), "A tower cannot see " .. hex.x .. "," .. hex.y)
            end
            assert(wesnoth.sides.is_fogged(player, map.special_locations[lane .. "_bend"]), "A tower sees the lane ford")
        end
        for _, p in ipairs { { 16, 24 }, { 17, 23 }, { 20, 20 } } do
            local x, y = table.unpack(p)
            if side == 8 then x, y = 41 - x, 41 - y end
            assert(wesnoth.sides.is_fogged(player, x, y), "Home forest exposed without scouting at " .. x .. "," .. y)
        end
        -- Standing enemy structures show through fog, but the hexes around them do not.
        local structure_types = "CP_Outer_Tower,CP_Inner_Tower,CP_Barracks_Gate,CP_Base_Tower,CP_Barracks,CP_Crownstone"
        local enemy_structures = units.find_on_map { side = 15 - side, type = structure_types }
        assert(#enemy_structures >= 9, "Missing enemy structures")
        for _, unit in ipairs(enemy_structures) do
            assert(not wesnoth.sides.is_fogged(player, unit.loc), "An enemy structure is fogged: " .. unit.id)
        end
        -- The waiting team does not see this team's base structures, so an enemy
        -- that walks over its own tower stays hidden.
        local waiting = 3 - player
        for _, unit in ipairs(units.find_on_map { side = side, type = "CP_Base_Tower,CP_Barracks,CP_Crownstone" }) do
            assert(wesnoth.sides.is_fogged(waiting, unit.loc), "The waiting team sees a structure through fog: " .. unit.id)
        end
        -- A waiting unit next to a structure keeps seeing it, and an
        -- unscouted structure stays in fog.
        local seen = units.find_on_map { side = side, type = "CP_Inner_Tower" }[1]
        local scout = units.create { type = "Peasant", side = waiting, random_traits = false }
        local sx, sy = wesnoth.paths.find_vacant_hex(seen.x, seen.y, scout)
        assert(sx and wesnoth.map.distance_between(sx, sy, seen.x, seen.y) <= 2, "No hex for the scout near " .. seen.id)
        scout:to_map(sx, sy)
        wesnoth.wml_actions.redraw { clear_shroud = true }
        assert(not wesnoth.sides.is_fogged(waiting, seen.loc), "The scout does not see " .. seen.id)
        wesnoth.wml_actions.cp_reveal_structures {}
        assert(not wesnoth.sides.is_fogged(waiting, seen.loc), "A waiting unit lost sight of the structure next to it")
        for _, unit in ipairs(units.find_on_map { side = side, type = "CP_Base_Tower,CP_Barracks,CP_Crownstone" }) do
            assert(wesnoth.sides.is_fogged(waiting, unit.loc), "An unscouted structure is visible to the waiting team: " .. unit.id)
        end
        scout:erase()
        local crown = map.special_locations[enemy .. "_crownstone"]
        local around = 0
        for _, hex in ipairs(wesnoth.map.find { x = crown.x, y = crown.y, radius = 1 }) do
            local unit = units.get(hex.x, hex.y)
            if not (unit and unit:matches { type = structure_types }) then
                assert(wesnoth.sides.is_fogged(player, hex), "Fog lifted next to the enemy Crownstone")
                around = around + 1
            end
        end
        assert(around > 0, "No open hex next to the enemy Crownstone")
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
        assert(#roster == 12, "Expected only twelve structures before the first wave")
        for _, unit in ipairs(roster) do
            check_sprite(unit)
            assert(unit:matches { ability = "cp_structure_recovery" } == (unit.type ~= "CP_Fountain"), "Wrong recovery tooltip: " .. unit.type)
            if unit.type:match("_Tower$") or unit.type == "CP_Barracks_Gate" then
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
            -- North guard: 24 among the creep, the lethal creep and the Duelist, 8 each. South guard: 24
            -- among the two creeps, 12 each. Inner tower: 16 among the two creeps, 8 each.
            assert(units.get("enemy_overlap").hitpoints == 36,
                "Overlapping towers should deal only the largest 12 HP share: " .. units.get("enemy_overlap").hitpoints)
            local duelist = units.get("guard_pulse_duelist")
            assert(duelist and duelist.hitpoints == 20, "The Duelist must take a third of the guard pulse: " .. duelist.hitpoints)
            assert(duelist.variables.cp_took_damage, "Guard pulse did not interrupt hero recovery")
            assert(not units.get("enemy_lethal"), "Tower pulse was not lethal to a second enemy")
            assert(units.get("enemy_protected").hitpoints == 14, "A protected enemy inner tower did not deal 16 damage")
            local poisoned = units.get("enemy_outer")
            assert(poisoned.hitpoints == 13 and not poisoned.status.poisoned and not poisoned.status.slowed,
                "Poison should deal only the 3 HP outer tower share, with no lingering status: " .. poisoned.hitpoints)
            local split = {}
            for _, id in ipairs { "split_near", "split_far" } do
                split[#split + 1] = units.get(id).hitpoints
                units.get(id):erase()
            end
            assert(table.concat(split, ",") == "7,8", "The Outer Tower must split 8 as 3/3/2: " .. table.concat(split, ","))
            for _, id in ipairs { "enemy_overlap", "enemy_protected", "enemy_outer", "guard_pulse_duelist",
                "aura_overlap_inner" } do
                units.get(id):erase()
            end
        end
    elseif turn == 3 and side == 7 then
        assert(hero(1).hitpoints == 12, "An allied tower should not heal a hero")
    elseif turn == 3 and side == 8 then
        local split = {}
        for _, id in ipairs { "split_a", "split_b", "split_edge", "split_d", "split_out" } do
            split[#split + 1] = units.get(id).hitpoints
            units.get(id):erase()
        end
        assert(table.concat(split, ",") == "8,8,8,8,10",
            "The Outer Tower must split 8 as 2/2/2/2 and skip the target out of range: " .. table.concat(split, ","))
    elseif turn == 4 and side == 8 then
        local crowd = {}
        for index = 1, 9 do
            local unit = units.get("crowd_" .. index)
            crowd[#crowd + 1] = unit.hitpoints
            unit:erase()
        end
        assert(table.concat(crowd, ",") == "9,9,9,9,9,9,9,9,10",
            "Nine targets must share 8 damage, and the last target must take none: " .. table.concat(crowd, ","))
    elseif turn == 5 then
        for _, lane in ipairs { "north", "south" } do
            check_wave(side, lane, 1, { 5, 0, 0 })
            for _, unit in ipairs(creeps(side, lane, 1)) do
                assert(unit.vision == 3, "Night wave did not spawn with reduced vision")
                starting_positions[unit.id] = { unit.x, unit.y }
            end
        end
        if side == 7 then
            kill_as("ne_north_barracks", hero(1))
            kill_guards(hero(1))
        end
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
    if side == camps.SIDE then return check_camp_attacks(turn) end
    if side < 7 or side > 8 or turn >= 25 then return end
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
        kill_as(opponent.id, hero(1), 12)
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
            assert(opponent:resistance_against("blade", false) == respawn_blade + 25, "Stale respawn fixture not applied")
            opponent.experience = 6
            opponent.status.poisoned, opponent.status.petrified = true, true
            opponent.status.unhealable, opponent.status.uncovered = true, true
            shop_regression.seed_control(opponent, turn + 1)
            opponent.variables.cp_shop_control_hit = { target = killer.id, daze = true }
            opponent.variables.cp_burn_turns = 3
            opponent.variables.cp_burn_damage = 2
            opponent.variables.cp_burn_source = killer.id
            opponent.variables.cp_burn_previous_halo = "halo/illuminates-aura.png"
            opponent.halo = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua").BURN_HALO
            kill_as(opponent.id, killer)
            assert(wesnoth.sides[1].gold == gold + 4 and not units.get(defeated_hero), "Hero death or bounty failed")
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
