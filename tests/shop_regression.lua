-- Fountain Shop regressions that need the scenario's synced shop or turn events.
local shop = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop.lua")
local effects = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
local units = wesnoth.units
local tests = {}

local function equip(unit, inventory)
    unit.variables.cp_shop_inventory = inventory
    effects.refresh(unit)
end

local function offer_for(unit, id)
    for _, offer in ipairs(assert(shop.status(unit.id)).offers) do
        if offer.item.id == id then return offer end
    end
    error("Missing offer: " .. id)
end

local function check_recipes(unit, check_inventory, check_shop_choice)
    local player = wesnoth.sides[unit.side]
    local function fill(ids)
        equip(unit, nil)
        player.gold = 200
        for _, id in ipairs(ids) do assert(shop.apply(unit.id, id), "Cannot buy recipe fixture: " .. id) end
        check_inventory(unit, ids)
    end

    equip(unit, nil)
    local base_moves, base_vision, base_hp = unit.max_moves, unit.vision, unit.max_hitpoints
    equip(unit, { slot1 = "cp254-marching-boots", slot2 = "cp254-wayfinder-boots", slot3 = "cp254-ironclad-greaves" })
    assert(unit.max_moves == base_moves + 1 and unit.vision == base_vision + 4,
        "Boots must share the max movement cap but add vision")
    equip(unit, { slot1 = "cp254-iron-rivet", slot2 = "cp254-iron-rivet" })
    assert(unit.max_hitpoints == base_hp + 6 and unit.max_moves == base_moves and unit.vision == base_vision,
        string.format("Duplicate Rivets or removed Boots: HP %d/%d, move %d/%d, vision %d/%d",
            unit.max_hitpoints, base_hp + 6, unit.max_moves, base_moves, unit.vision, base_vision))

    local crown, edge, blade = "cp254-crownbreaker", "cp254-duelists-edge", "cp254-blade"
    local fang, rivet = "cp254-keen-fang", "cp254-iron-rivet"
    fill { rivet, edge, blade }
    player.gold = 29
    local offer = offer_for(unit, crown)
    assert(offer.full_price == 120 and offer.credit == 90 and offer.net_price == 30
        and not offer.available and offer.reason == "insufficient_gold", "Wrong full-slot Crownbreaker quote")
    local ok, reason = shop.apply(unit.id, crown)
    assert(not ok and reason == "insufficient_gold" and player.gold == 29, "Crownbreaker accepted insufficient gold")
    check_inventory(unit, { rivet, edge, blade })
    player.gold = 30
    local choice = check_shop_choice(unit, crown, true, 30, { "Slot 2: Duelist's Edge", "Slot 3: Blade" })
    assert(shop.apply(unit.id, choice) and player.gold == 0, "Crownbreaker did not charge only the combine fee")
    check_inventory(unit, { rivet, crown })

    fill { fang, blade, rivet }
    player.gold = 96
    offer = offer_for(unit, crown)
    assert(offer.credit == 24 and offer.net_price == 96, "Crownbreaker credited a transitive ingredient")
    choice = check_shop_choice(unit, crown, true, 96, { "Slot 2: Blade" })
    assert(shop.apply(unit.id, choice) and player.gold == 0, "Wrong Crownbreaker charge with only Blade credit")
    check_inventory(unit, { fang, crown, rivet })

    equip(unit, nil)
    local max_hp = unit.max_hitpoints
    local blade_res = unit:resistance_against("blade", false)
    local impact_res = unit:resistance_against("impact", false)
    local fire_res = unit:resistance_against("fire", false)
    local arcane_res = unit:resistance_against("arcane", false)
    local legacy = { "wooden-shield", "bastion-shield", "ward-bead" }
    equip(unit, { slot1 = legacy[1], slot2 = legacy[2], slot3 = legacy[3] })
    local restored = units.create(unit.__cfg)
    effects.refresh(restored)
    check_inventory(restored, legacy)
    assert(restored.max_hitpoints == max_hp + 6 and restored:resistance_against("blade", false) == blade_res + 18
        and restored:resistance_against("impact", false) == impact_res
        and restored:resistance_against("fire", false) == fire_res + 11
        and restored:resistance_against("arcane", false) == arcane_res and effects.turn_recovery(restored) == 0,
        "Reloaded legacy shields and bead did not keep their original effects")
    player.gold = 48
    local spellguard = "cp254-spellguard-shield"
    offer = offer_for(unit, spellguard)
    assert(offer.credit == 0 and offer.net_price == 48 and not offer.available and offer.reason == "inventory_full",
        "Legacy Wooden Shield or Ward Bead credited the new Spellguard recipe")
    ok, reason = shop.apply(unit.id, spellguard)
    assert(not ok and reason == "inventory_full" and player.gold == 48, "A legacy ingredient freed a slot")
    check_inventory(unit, legacy)
    local view = assert(shop.status(unit.id))
    for _, listed in ipairs(view.offers) do
        for _, id in ipairs(legacy) do assert(listed.item.id ~= id, "Offered a retired item: " .. id) end
    end
    assert(view.sale_values[1] == 10 and view.sale_values[2] == 32 and view.sale_values[3] == 7,
        "Legacy resale did not use original prices")
    assert(shop.sell(unit.id, 2, legacy[2]) and player.gold == 80, "Wrong applied resale for legacy Bastion Shield")
    check_inventory(unit, { [1] = legacy[1], [3] = legacy[3] })
    choice = check_shop_choice(unit, spellguard, true, 48, {})
    assert(shop.apply(unit.id, choice) and player.gold == 32, "A legacy item discounted the Spellguard purchase")
    check_inventory(unit, { legacy[1], spellguard, legacy[3] })
end

function tests.recipes(unit, check_inventory, check_shop_choice)
    local player = wesnoth.sides[unit.side]
    local inventory, hp, gold = unit.variables.cp_shop_inventory, unit.hitpoints, player.gold
    local ok, err = pcall(check_recipes, unit, check_inventory, check_shop_choice)
    equip(unit, inventory)
    unit.hitpoints, player.gold = hp, gold
    if not ok then error(err, 0) end
end

local spawned = {}
local fixture_failed = false
local function with_fixture_cleanup(check)
    return function(side, turn)
        if fixture_failed then return end
        local ok, err = pcall(check, side, turn)
        if ok then return end
        fixture_failed = true
        for id in pairs(spawned) do
            local unit = units.get(id)
            if unit then unit:erase() end
        end
        error(err, 0)
    end
end

local function probe(id, type_id, x, y)
    assert(not units.get(x, y), "Occupied shop fixture: " .. id)
    local unit = units.create { type = type_id, id = "shop_test_" .. id, side = 1, random_traits = false }
    if type_id:match("^CP_Hero_") then
        unit.variables.cp_hero = true
        unit.variables.cp_took_damage = true
    else
        unit.variables.cp_lane = "north"
    end
    unit.hitpoints, unit.resting = 10, false
    units.to_map(unit, x, y)
    spawned[unit.id] = true
    return unit
end

local function get(id)
    return assert(units.get("shop_test_" .. id), "Missing shop fixture: " .. id)
end

local function erase(unit)
    spawned[unit.id] = nil
    unit:erase()
end

function tests.seed_control(unit, turn)
    unit.variables.cp_shop_pin_turn = turn
    unit.variables.cp_shop_daze_turn = turn
    unit.variables.cp_shop_slow_turn = turn
    unit.status.slowed = true
end

local function assert_inactive(unit)
    local v = unit.variables
    assert(not (v.cp_shop_pin_turn or v.cp_shop_daze_turn or v.cp_shop_slow_turn or unit.status.slowed),
        "Active shop control remained on " .. unit.id)
end

function tests.assert_no_control(unit)
    assert_inactive(unit)
    local v = unit.variables
    assert(not (v.cp_shop_pin_immune or v.cp_shop_slow_immune or v.cp_shop_control_hit),
        "Shop immunity or staged hit remained on " .. unit.id)
end

local original_halo = "halo/illuminates-aura.png"
local function burn(unit, source)
    unit.variables.cp_burn_turns = 2
    unit.variables.cp_burn_previous_halo = original_halo
    unit.variables.cp_burn_source = source.id
    unit.halo = combat.BURN_HALO
end

local function assert_burn_cleared(unit)
    local v = unit.variables
    assert(not (v.cp_burn_turns or v.cp_burn_source or v.cp_burn_previous_halo) and unit.halo == original_halo,
        "Shop healing did not clear Burn and restore the old halo on " .. unit.id)
end

local function before_refresh(side, turn)
    if side ~= 1 or turn ~= 2 then return end
    local recovery = probe("recovery", "CP_Hero_Vanguard", 16, 24)
    equip(recovery, { slot1 = "cp254-bastion-shield", slot2 = "cp254-field-dressing" })
    recovery.variables.cp_safe_turns = 4

    local item_healer = probe("item_healer", "CP_Hero_Vanguard", 18, 26)
    equip(item_healer, { slot1 = "cp254-banner-buckler", slot2 = "cp254-menders-staff" })
    local restoration = probe("restoration", "CP_Hero_Lightkeeper", 18, 24)
    restoration.variables.cp_upgrade_restoration = 1
    local stacked = probe("stacked", "CP_Hero_Vanguard", 18, 25)
    local items_only = probe("items_only", "CP_SW_Creep_0", 18, 27)
    for _, unit in ipairs { stacked, items_only } do
        burn(unit, item_healer)
        tests.seed_control(unit, turn)
    end
end

local function after_refresh(side, turn)
    if side == 1 and turn == 2 then
        local recovery = get("recovery")
        assert(recovery.hitpoints == 12 and recovery.variables.cp_safe_turns == 0,
            "Bastion must heal after damage while Field Dressing and safe recovery do not")
        local stacked, items_only = get("stacked"), get("items_only")
        assert(stacked.hitpoints == 19, "Banner (3), Mender (4) and Restoration (2) must stack")
        assert(items_only.hitpoints == 17, "Banner and Mender must stack and prevent the recipient's Burn tick")
        for _, unit in ipairs { stacked, items_only } do assert_burn_cleared(unit) end
        for _, unit in ipairs { stacked, items_only } do
            assert_inactive(unit)
            assert(unit.moves == unit.max_moves and unit.attacks_left == unit.max_attacks
                and unit.variables.cp_shop_pin_immune == turn + 1 and unit.variables.cp_shop_slow_immune == turn + 1,
                "A cleanse must preserve this turn's actions and grant immunity through the next turn: " .. unit.id)
        end
        for _, id in ipairs { "item_healer", "restoration", "stacked", "items_only" } do erase(get(id)) end
        recovery.moves, recovery.attacks_left = 0, 0
    elseif side == 1 and turn == 3 then
        local recovery = get("recovery")
        assert(recovery.hitpoints == 16 and recovery.variables.cp_safe_turns == 1,
            "Bastion (2), Field Dressing (1) and first safe recovery (1) must stack")
        -- Continue at the fountain. All sources must add there too.
        local fountain = wesnoth.current.map.special_locations.sw_fountain
        local x, y = wesnoth.paths.find_vacant_hex(fountain[1], fountain[2], recovery)
        assert(wesnoth.map.distance_between(x, y, fountain[1], fountain[2]) <= 2)
        units.extract(recovery)
        units.to_map(recovery, x, y)
        recovery.hitpoints, recovery.variables.cp_safe_turns = 10, 4
    elseif side == 1 and (turn == 4 or turn == 5) then
        local pin, slow = get("pin"), get("slow")
        local destination = wesnoth.map.get_direction(slow.x, slow.y, "s")
        local normal_cost = pin:movement_on(wesnoth.current.map[destination])
        local path, cost = wesnoth.paths.find_path(slow, destination, { ignore_units = true })
        assert(#path == 2, "Slow fixture needs a traversable adjacent hex")
        assert(not pin.variables.cp_shop_daze_turn, "Daze must be consumed by refresh")
        if turn == 4 then
            for _, id in ipairs { "rest_hero", "rest_creep" } do
                assert(get(id).hitpoints == 10, "Standing still restored HP: " .. id)
                erase(get(id))
            end
            assert(get("mended").hitpoints == 20, "The turn-start heal differs from its +10 HP tooltip")
            erase(get("mended"))
            erase(get("mender"))
            local recovery = get("recovery")
            assert(recovery.hitpoints == 31 and recovery.variables.cp_safe_turns == 5,
                "Fountain (10), safe recovery (8), Bastion (2) and Field Dressing (1) must stack")
            -- Next turn: damage stops safe recovery, and an ally heals at the fountain.
            recovery.hitpoints, recovery.variables.cp_took_damage = 10, true
            recovery.moves, recovery.attacks_left = 0, 0
            local x, y = wesnoth.paths.find_vacant_hex(recovery.x, recovery.y, recovery)
            assert(wesnoth.map.distance_between(x, y, recovery.x, recovery.y) == 1)
            local healer = probe("fountain_healer", "CP_Hero_Vanguard", x, y)
            healer.variables.cp_shop_inventory = { slot1 = "cp254-menders-staff" }
            healer.moves, healer.attacks_left = 0, 0
            assert(pin.moves == 1 and pin.attacks_left == pin.max_attacks - 1
                and pin.variables.cp_shop_pin_turn == turn, "Pin and Daze must restrict the target's next turn")
            assert(slow.status.slowed and slow.variables.cp_shop_slow_turn == turn,
                "Shop Slow must stay active through the target's next refresh")
            -- Native Slow changes movement costs, not the available movement points.
            assert(cost == 2 * normal_cost, ("Slow movement cost: expected %d, got %d"):format(2 * normal_cost, cost))
        else
            local recovery = get("recovery")
            assert(recovery.hitpoints == 26 and recovery.variables.cp_safe_turns == 0,
                "Fountain (10), Bastion (2) and Mender's Staff (4) must stack after damage")
            erase(recovery)
            erase(get("fountain_healer"))
            assert_inactive(pin)
            assert_inactive(slow)
            assert(pin.moves == pin.max_moves and pin.attacks_left == pin.max_attacks and cost == normal_cost,
                "Expired controls still restricted the target's actions")
            assert(pin.variables.cp_shop_pin_immune == turn and slow.variables.cp_shop_slow_immune == turn,
                "Pin and Slow immunity did not last into the target's next refresh")
        end
        for _, unit in ipairs { pin, slow } do unit.moves, unit.attacks_left = 0, 0 end
    end
end

local function after_end_turn(side, turn)
    if side == 2 and turn == 3 then
        -- Start from saved post-combat state; combat_forecast.lua applies the actual attack.
        local pin = probe("pin", "CP_Hero_Vanguard", 16, 24)
        local slow = probe("slow", "CP_Hero_Vanguard", 16, 25)
        pin.variables.cp_shop_pin_turn, pin.variables.cp_shop_daze_turn = turn + 1, turn + 1
        slow.variables.cp_shop_slow_turn, slow.status.slowed = turn + 1, true
        -- Both stand still. The damaged hero gets no safe recovery either.
        probe("rest_hero", "CP_Hero_Vanguard", 18, 24).resting = true
        probe("rest_creep", "CP_SW_Creep_0", 18, 26).resting = true
        -- A healer on another side adds to safe recovery on the recipient's turn.
        local mended = probe("mended", "CP_Hero_Vanguard", 20, 26)
        mended.variables.cp_safe_turns, mended.variables.cp_took_damage = 4, nil
        local mender = probe("mender", "CP_Hero_Lightkeeper", 20, 27)
        mender.side = 7
        mender.variables.cp_hero_rework = true
        mender.variables.cp_upgrade_radiant_mend = 1
        local interface = wesnoth.interface
        local displayed, viewing = interface.get_displayed_unit, interface.get_viewing_side
        interface.get_displayed_unit = function() return mended end
        interface.get_viewing_side = function() return 1, true end
        local ok, report = pcall(interface.game_display.unit_status)
        interface.get_displayed_unit, interface.get_viewing_side = displayed, viewing
        assert(ok, report)
        local text = tostring(wml.get_child(report, "element").tooltip)
        assert(text:find("Health regen: +10 HP at the start of its turn", 1, true)
            and text:find("+2 HP: Radiant Mend from adjacent", 1, true), "Wrong recovery preview: " .. text)
    elseif side == 1 and (turn == 4 or turn == 5) then
        local pin, slow = get("pin"), get("slow")
        if turn == 4 then
            assert_inactive(pin)
            assert_inactive(slow)
            assert(pin.variables.cp_shop_pin_immune == turn + 1 and slow.variables.cp_shop_slow_immune == turn + 1,
                "Pin and Slow must expire at side turn end and grant one turn of immunity")
        else
            tests.assert_no_control(pin)
            tests.assert_no_control(slow)
            erase(pin)
            erase(slow)
        end
    end
end

tests.before_refresh = with_fixture_cleanup(before_refresh)
tests.after_refresh = with_fixture_cleanup(after_refresh)
tests.after_end_turn = with_fixture_cleanup(after_end_turn)
return tests
