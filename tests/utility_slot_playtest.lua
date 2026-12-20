-- Headless engine and replay verification for the isolated 3-general + 1-Utility slot
-- Crownstone Pass playtest (todo #449).

local actions = wesnoth.wml_actions
local shop = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop.lua")
local effects = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local shop_status = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop_status.lua")
local aura_view = wesnoth.require("~add-ons/wesnoth-crownstone/lua/aura_view.lua")
local scoreboard = wesnoth.require("~add-ons/wesnoth-crownstone/lua/scoreboard.lua")
local utility = wesnoth.require("~add-ons/wesnoth-crownstone/dev/lua/utility_slot_playtest.lua")

local EXPECTED_UTILITY_IDS = {
    ["cp254-marching-boots"] = true,
    ["cp254-wayfinder-boots"] = true,
    ["cp254-ironclad-greaves"] = true,
    ["cp254-field-dressing"] = true,
    ["cp254-oak-staff"] = true,
    ["cp254-siphon-vial"] = true,
    ["cp254-banner-buckler"] = true,
    ["cp254-menders-staff"] = true,
    ["cp254-hunters-bow"] = true,
}

local EXPECTED_PRICES = {
    ["cp254-marching-boots"] = 20,
    ["cp254-wooden-shield"] = 20,
    ["cp254-blade"] = 24,
    ["cp254-hunters-bow"] = 20,
    ["cp254-oak-staff"] = 20,
    ["cp254-iron-rivet"] = 10,
    ["cp254-padded-vest"] = 16,
    ["cp254-ward-bead"] = 10,
    ["cp254-keen-fang"] = 22,
    ["cp254-siphon-vial"] = 22,
    ["cp254-field-dressing"] = 10,
    ["cp254-wayfinder-boots"] = 46,
    ["cp254-ironclad-greaves"] = 52,
    ["cp254-bulwark-shield"] = 42,
    ["cp254-spellguard-shield"] = 48,
    ["cp254-bastion-shield"] = 56,
    ["cp254-banner-buckler"] = 50,
    ["cp254-breaker-blade"] = 56,
    ["cp254-duelists-edge"] = 66,
    ["cp254-crimson-blade"] = 66,
    ["cp254-twinfang-blade"] = 72,
    ["cp254-crownbreaker"] = 120,
    ["cp254-siege-bow"] = 50,
    ["cp254-harrier-bow"] = 60,
    ["cp254-frostbite-bow"] = 58,
    ["cp254-menders-staff"] = 50,
    ["cp254-soulleech-staff"] = 64,
    ["cp254-snare-staff"] = 54,
}

local function mark(name)
    wesnoth.log("warning", "CP_UTIL_TEST|" .. name, false)
end

local function full_price(item)
    return item.purchase_gold or item.recipe.total_gold
end

local function offer_for(hero, id)
    local view = assert(shop.status(hero.id), "Expected shop.status for " .. hero.id)
    for _, offer in ipairs(view.offers) do
        if offer.item.id == id then return offer, view end
    end
    error("Missing offer for " .. id)
end

local function assert_slots(hero, s1, s2, s3, s4, label)
    local inv = shop.inventory(hero)
    assert(inv[1] == s1 and inv[2] == s2 and inv[3] == s3 and inv[4] == s4,
        string.format("%s: got [%s, %s, %s, %s], want [%s, %s, %s, %s]",
            label, tostring(inv[1]), tostring(inv[2]), tostring(inv[3]), tostring(inv[4]),
            tostring(s1), tostring(s2), tostring(s3), tostring(s4)))
end

local function clear_inventory(hero)
    hero.variables.cp_shop_inventory = nil
    effects.refresh(hero)
end

local function check_catalog_and_tagging()
    assert(utility.is_enabled(), "cp_utility_slot_playtest must be enabled")
    assert(shop.capacity == 4, "Expected shop.capacity == 4, got " .. tostring(shop.capacity))

    local tagged_count = 0
    for _, item in ipairs(shop.catalog.items) do
        local expected = EXPECTED_UTILITY_IDS[item.id] == true
        assert(item.utility_slot == expected,
            "Wrong utility_slot tag for " .. item.id .. ": " .. tostring(item.utility_slot))
        assert(full_price(item) == EXPECTED_PRICES[item.id],
            "Price changed for " .. item.id .. ": " .. tostring(full_price(item)))
        if item.utility_slot then
            tagged_count = tagged_count + 1
            local fx = item.effects or {}
            assert(not fx.weapon_damage_per_strike, "Utility item has weapon damage: " .. item.id)
            assert(not fx.strikes_per_combat, "Utility item has extra strikes: " .. item.id)
            assert(not fx.critical_hit_chance_pp, "Utility item has crit: " .. item.id)
            assert(not fx.initiated_hit_chance, "Utility item has offensive accuracy: " .. item.id)
            assert(not fx.initiated_hit_control, "Utility item has hit control: " .. item.id)
            assert(not (fx.initiated_combat_damage_per_strike and fx.initiated_combat_damage_per_strike.enemy_hero),
                "Utility item has hero initiation damage: " .. item.id)
        end
    end
    assert(tagged_count == 9, "Expected exactly 9 utility-eligible items, got " .. tagged_count)
    assert(shop.catalog.by_id["cp254-bastion-shield"].utility_slot == false, "Bastion Shield must be excluded")
    local mender = shop.catalog.by_id["cp254-menders-staff"]
    assert(mender.effects.adjacent_ally_healing.hp == 4 and mender.effects.adjacent_ally_healing.cleanse_burn == true,
        "Mender's Staff cleanse behavior must stay unchanged")
    mark("catalog_tagging_and_prices")
end

local function check_quoting_and_rules(hero)
    local player = wesnoth.sides[hero.side]
    local saved_gold = player.gold
    clear_inventory(hero)

    -- 1. Empty inventory: Utility-eligible item prefers slot 4.
    player.gold = 200
    local offer, view = offer_for(hero, "cp254-marching-boots")
    assert(view.utility_slot_enabled == true and view.capacity == 4, "View missing utility metadata")
    assert(offer.available and offer.destination == 4 and offer.utility_eligible,
        "Marching Boots should prefer Utility slot 4")
    assert(shop.apply(hero.id, "cp254-marching-boots"))
    assert_slots(hero, nil, nil, nil, "cp254-marching-boots", "prefer_utility_slot")

    -- 2. Duplicate non-stacking item rejected even when general slots are free.
    offer = offer_for(hero, "cp254-marching-boots")
    assert(not offer.available and offer.reason == "duplicate_item",
        "Duplicate Marching Boots should be rejected with duplicate_item, got " .. tostring(offer.reason))
    local ok, reason = shop.apply(hero.id, "cp254-marching-boots")
    assert(not ok and reason == "duplicate_item", "shop.apply accepted duplicate Marching Boots")

    -- 3. Utility items allowed in general slots when slot 4 is occupied; stacking item allowed twice.
    offer = offer_for(hero, "cp254-field-dressing")
    assert(offer.available and offer.destination == 1, "Field Dressing should fall back to General slot 1")
    assert(shop.apply(hero.id, "cp254-field-dressing"))
    assert(shop.apply(hero.id, "cp254-field-dressing"))
    assert_slots(hero, "cp254-field-dressing", "cp254-field-dressing", nil, "cp254-marching-boots",
        "utility_in_general_and_stacking")

    -- 4. Crafting Wayfinder Boots consumes slot 1 Field Dressing + slot 4 Marching Boots,
    --    and lands in slot 4 (preferred Utility destination), leaving slot 2 Field Dressing.
    offer = offer_for(hero, "cp254-wayfinder-boots")
    assert(offer.available and offer.credit == 30 and offer.net_price == 16 and offer.destination == 4,
        "Wayfinder Boots quote/destination wrong")
    assert(shop.apply(hero.id, "cp254-wayfinder-boots"))
    assert_slots(hero, nil, "cp254-field-dressing", nil, "cp254-wayfinder-boots", "craft_into_utility_slot")

    -- 5. General slots full, Utility slot empty: reject non-Utility, allow Utility, allow crafting into general slot.
    clear_inventory(hero)
    player.gold = 300
    assert(shop.apply(hero.id, "cp254-blade"))
    assert(shop.apply(hero.id, "cp254-wooden-shield"))
    assert(shop.apply(hero.id, "cp254-keen-fang"))
    assert_slots(hero, "cp254-blade", "cp254-wooden-shield", "cp254-keen-fang", nil, "three_general_full")

    offer = offer_for(hero, "cp254-padded-vest")
    assert(not offer.available and offer.reason == "general_slots_full",
        "Non-utility item must be rejected when general slots are full, got " .. tostring(offer.reason))
    ok, reason = shop.apply(hero.id, "cp254-padded-vest")
    assert(not ok and reason == "general_slots_full")

    offer = offer_for(hero, "cp254-bastion-shield")
    assert(offer.available and offer.destination == 2 and offer.credit == 20 and offer.net_price == 36,
        "Bastion Shield should replace Wooden Shield in general slot 2")

    offer = offer_for(hero, "cp254-hunters-bow")
    assert(offer.available and offer.destination == 4, "Hunter's Bow should land in empty Utility slot 4")
    assert(shop.apply(hero.id, "cp254-hunters-bow"))
    assert_slots(hero, "cp254-blade", "cp254-wooden-shield", "cp254-keen-fang", "cp254-hunters-bow", "four_full")

    -- 6. All 4 full: Siege Bow consumes Hunter's Bow (slot 4) ONLY -> cannot land in slot 4 -> REJECTED!
    offer = offer_for(hero, "cp254-siege-bow")
    assert(not offer.available and offer.reason == "general_slots_full" and offer.credit == 20,
        "Siege Bow consuming only slot 4 must be rejected with general_slots_full, got " .. tostring(offer.reason))
    ok, reason = shop.apply(hero.id, "cp254-siege-bow")
    assert(not ok and reason == "general_slots_full")

    -- 7. Sell slot 3 (Keen Fang) and buy Iron Rivet, now Siege Bow consumes slot 3 + slot 4 -> lands in slot 3!
    assert(shop.sell(hero.id, 3, "cp254-keen-fang"))
    assert(shop.apply(hero.id, "cp254-iron-rivet"))
    offer = offer_for(hero, "cp254-siege-bow")
    assert(offer.available and offer.destination == 3 and offer.credit == 30 and offer.net_price == 20,
        "Siege Bow consuming slot 3 + slot 4 should land in slot 3")
    assert(shop.apply(hero.id, "cp254-siege-bow"))
    assert_slots(hero, "cp254-blade", "cp254-wooden-shield", "cp254-siege-bow", nil, "craft_from_utility_to_general")

    -- 8. Craft Mender's Staff in slot 4 when general slots 1..3 are full.
    assert(shop.apply(hero.id, "cp254-oak-staff"))
    assert_slots(hero, "cp254-blade", "cp254-wooden-shield", "cp254-siege-bow", "cp254-oak-staff", "oak_in_4")
    offer = offer_for(hero, "cp254-menders-staff")
    assert(offer.available and offer.destination == 4 and offer.credit == 20 and offer.net_price == 30,
        "Mender's Staff should replace Oak Staff in slot 4 even when general slots are full")
    assert(shop.apply(hero.id, "cp254-menders-staff"))
    assert_slots(hero, "cp254-blade", "cp254-wooden-shield", "cp254-siege-bow", "cp254-menders-staff", "mender_in_4")

    -- 9. Resale & stale guards on slot 4, plus out-of-range slot rejection.
    local gold_before = player.gold
    ok, reason = shop.sell(hero.id, 4, "cp254-oak-staff")
    assert(not ok and reason == "item_mismatch" and player.gold == gold_before, "Stale ID guard failed on slot 4")
    ok, reason = shop.sell(hero.id, 5, "cp254-menders-staff")
    assert(not ok and reason == "invalid_slot", "Slot 5 should be rejected")
    ok, reason = shop.sell(hero.id, 0, "cp254-menders-staff")
    assert(not ok and reason == "invalid_slot", "Slot 0 should be rejected")
    assert(shop.sell(hero.id, 4, "cp254-menders-staff") and player.gold == gold_before + 25,
        "Slot 4 resale value wrong")
    assert_slots(hero, "cp254-blade", "cp254-wooden-shield", "cp254-siege-bow", nil, "after_sell_slot_4")

    -- 10. Read-only inventory detachment.
    local detached = shop.inventory(hero)
    detached[4] = "cp254-blade"
    detached[1] = nil
    assert_slots(hero, "cp254-blade", "cp254-wooden-shield", "cp254-siege-bow", nil, "readonly_inventory")

    -- 11. Crimson Blade consumes Blade (slot 1) + Siphon Vial (slot 4) -> lands in slot 1, frees slot 4.
    assert(shop.apply(hero.id, "cp254-siphon-vial"))
    offer = offer_for(hero, "cp254-crimson-blade")
    assert(offer.available and offer.destination == 1 and offer.credit == 46 and offer.net_price == 20,
        "Crimson Blade should land in slot 1 and free slot 4")
    assert(shop.apply(hero.id, "cp254-crimson-blade"))
    assert_slots(hero, "cp254-crimson-blade", "cp254-wooden-shield", "cp254-siege-bow", nil, "crimson_from_1_and_4")

    clear_inventory(hero)
    player.gold = saved_gold
    mark("four_slot_quoting_rules_and_guards")
end

local function count_blits(unit)
    local mods = wml.get_child(unit.__cfg, "modifications") or {}
    for obj in wml.child_range(mods, "object") do
        if obj.id == "cp_shop_effects" then
            for eff in wml.child_range(obj, "effect") do
                if eff.apply_to == "overlay" and eff.add then
                    local count = 0
                    for _ in eff.add:gmatch("~BLIT%(") do count = count + 1 end
                    return count, eff.add
                end
            end
        end
    end
    return 0, ""
end

local function check_effects_overlay_and_reload(hero)
    local player = wesnoth.sides[hero.side]
    local saved_gold = player.gold
    clear_inventory(hero)

    local base_hp = hero.max_hitpoints
    local base_moves = hero.max_moves
    local base_vision = hero.vision
    local base_blade_res = hero:resistance_against("blade", false)
    local base_fire_res = hero:resistance_against("fire", false)
    local base_dmg = hero.attacks[1].damage

    player.gold = 300
    assert(shop.apply(hero.id, "cp254-blade"))           -- slot 1: +2 dmg
    assert(shop.apply(hero.id, "cp254-wooden-shield"))   -- slot 2: +10% phys, +3 max HP
    assert(shop.apply(hero.id, "cp254-keen-fang"))       -- slot 3: +10% crit
    assert(shop.apply(hero.id, "cp254-wayfinder-boots")) -- slot 4: +1 MP, +2 vision, +2 safe recovery
    effects.refresh(hero)

    assert(hero.attacks[1].damage == base_dmg + 2, "Slot 1 Blade damage missing")
    assert(hero.max_hitpoints == base_hp + 3, "Slot 2 Wooden Shield max HP missing")
    assert(hero:resistance_against("blade", false) == base_blade_res + 10, "Slot 2 physical res missing")
    assert(effects.crit_chance(hero) == 10, "Slot 3 Keen Fang crit missing")
    assert(hero.max_moves == base_moves + 1, "Slot 4 Wayfinder Boots movement missing")
    assert(hero.vision == base_vision + 2, "Slot 4 Wayfinder Boots vision missing")
    assert(effects.recovery(hero) == 2, "Slot 4 Wayfinder Boots safe recovery missing")

    local blits, overlay_str = count_blits(hero)
    assert(blits == 4, "Expected 4 map overlay badges, got " .. blits)
    assert(overlay_str:find(",60,16)") and overlay_str:find(",60,49)"),
        "Expected 4-slot compact overlay y-coordinates (16..49), got " .. overlay_str)

    -- Boots movement cap across general + utility slots.
    assert(shop.sell(hero.id, 3, "cp254-keen-fang"))
    assert(shop.apply(hero.id, "cp254-ironclad-greaves"))
    effects.refresh(hero)
    assert_slots(hero, "cp254-blade", "cp254-wooden-shield", "cp254-ironclad-greaves", "cp254-wayfinder-boots",
        "two_boots_across_general_and_utility")
    assert(hero.max_moves == base_moves + 1, "Boots movement cap violated across slots 3 and 4")
    assert(hero.vision == base_vision + 3, "Boots vision should still stack across distinct boots")

    -- Save/reload round-trip with 4 equipped items.
    local reloaded = wesnoth.units.create(hero.__cfg)
    effects.refresh(reloaded)
    assert_slots(reloaded, "cp254-blade", "cp254-wooden-shield", "cp254-ironclad-greaves", "cp254-wayfinder-boots",
        "reloaded_4_slots")
    assert(reloaded.max_moves == base_moves + 1 and reloaded.vision == base_vision + 3
        and reloaded.max_hitpoints == base_hp + 3 and reloaded.attacks[1].damage == base_dmg + 2,
        "Reloaded 4-slot hero lost effects")

    -- Swap slot 4 to Mender's Staff and check effects + sell removal.
    assert(shop.sell(hero.id, 4, "cp254-wayfinder-boots"))
    assert(shop.apply(hero.id, "cp254-menders-staff"))
    effects.refresh(hero)
    assert(hero:resistance_against("fire", false) == base_fire_res + 6, "Slot 4 Mender's Staff magic res missing")
    assert(hero.max_hitpoints == base_hp + 7, "Slot 4 Mender's Staff max HP missing")
    local ally_hp, cleanse = effects.ally_healing(hero)
    assert(ally_hp == 4 and cleanse == true, "Slot 4 Mender's Staff ally heal/cleanse missing")

    assert(shop.sell(hero.id, 4, "cp254-menders-staff"))
    effects.refresh(hero)
    assert(hero:resistance_against("fire", false) == base_fire_res, "Selling slot 4 did not remove magic res")
    assert(hero.max_hitpoints == base_hp + 3, "Selling slot 4 did not remove max HP")
    ally_hp, cleanse = effects.ally_healing(hero)
    assert(ally_hp == 0 and cleanse == false, "Selling slot 4 did not remove ally healing")

    clear_inventory(hero)
    player.gold = saved_gold
    mark("effects_overlay_and_save_reload")
end

local function check_fog_and_privacy(hero1, hero2)
    local player2 = wesnoth.sides[hero2.side]
    local saved_gold = player2.gold
    player2.gold = 200
    -- Equip 4 items on enemy hero2 (across the map, hidden in fog from side 1).
    hero2.variables.cp_shop_inventory = {
        slot1 = "cp254-blade",
        slot2 = "cp254-wooden-shield",
        slot3 = "cp254-keen-fang",
        slot4 = "cp254-menders-staff",
    }
    effects.refresh(hero2)

    assert(not aura_view.visible(hero2, 1), "Enemy hero at NE fountain should be fog-hidden from side 1")
    local major, other = shop_status.read(hero2, 1, false)
    assert(#major == 0 and #other == 0, "shop_status leaked fogged enemy 4th-slot effects")

    -- Owner (side 1) sees own 4th-slot shop_status effects; enemy (side 2) does not.
    hero1.variables.cp_shop_inventory = { slot4 = "cp254-menders-staff" }
    effects.refresh(hero1)
    local own_major, own_other = shop_status.read(hero1, 1, false)
    assert(#own_other > 0, "Owner should see own 4th-slot shop_status effects")
    local enemy_major, enemy_other = shop_status.read(hero1, 2, false)
    assert(#enemy_major == 0 and #enemy_other == 0, "shop_status leaked side 1 4th-slot effects to fogged side 2")
    clear_inventory(hero1)

    clear_inventory(hero2)
    player2.gold = saved_gold
    mark("fog_and_privacy")
end

local function prepare_respawn_and_mender(hero1)
    local fountain = wesnoth.current.map.special_locations.sw_fountain
    hero1:teleport(fountain[1], fountain[2], false, false, false)
    local player1 = wesnoth.sides[hero1.side]
    player1.gold = 300
    assert(shop.apply(hero1.id, "cp254-blade"))
    assert(shop.apply(hero1.id, "cp254-wooden-shield"))
    assert(shop.apply(hero1.id, "cp254-keen-fang"))
    assert(shop.apply(hero1.id, "cp254-menders-staff"))
    effects.refresh(hero1)
    assert_slots(hero1, "cp254-blade", "cp254-wooden-shield", "cp254-keen-fang", "cp254-menders-staff",
        "before_death_4_slots")

    -- Kill hero1 so it enters respawn queue; respawn_turn = turn + 2 (turn 1 -> respawns on turn 3).
    local killer = wesnoth.units.find_on_map { side = 2, canrecruit = true }[1]
    wesnoth.wml_actions.kill { id = hero1.id, animate = false, fire_event = true,
        wml.tag.secondary_unit { id = killer.id } }
    assert(wml.variables["cp_respawn_1.turn"] ~= nil, "Hero 1 did not enter respawn queue")
    mark("respawn_queued_with_4_slots")
end

local function verify_respawn_and_scoreboard()
    local hero1 = wesnoth.units.find_on_map { side = 1, canrecruit = true }[1]
    assert(hero1, "Hero 1 did not respawn by turn 3")
    assert_slots(hero1, "cp254-blade", "cp254-wooden-shield", "cp254-keen-fang", "cp254-menders-staff",
        "after_respawn_4_slots")
    local ally_hp, cleanse = effects.ally_healing(hero1)
    assert(ally_hp == 4 and cleanse == true, "Respawned hero lost 4th-slot Mender's Staff effect")
    assert(effects.crit_chance(hero1) == 10, "Respawned hero lost 3rd-slot Keen Fang effect")
    local blits = count_blits(hero1)
    assert(blits == 4, "Respawned hero lost 4-item map overlay")

    -- Verify scoreboard tracks hero1 & hero2 cleanly (including kill/death from respawn test).
    local row1 = assert(scoreboard.player_row(1))
    local row2 = assert(scoreboard.player_row(2))
    assert(row1.deaths == 1 and row2.kills == 1, "Scoreboard K/D mismatch after respawn test")
    local team1 = scoreboard.team_rows(1)
    assert(#team1 == 1 and team1[1].side == 1, "Scoreboard team_rows mismatch")
    mark("respawn_and_scoreboard")
end

function actions.cp_test_utility_slot_playtest()
    local side = wesnoth.current.side
    local turn = wesnoth.current.turn

    if turn == 1 and side == 1 and not wml.variables.cp_util_t1_done then
        wml.variables.cp_util_t1_done = true
        -- Verify draft 30g + baseline economy on Turn 1.
        assert(wesnoth.sides[1].gold == 30, "Expected 30g starting gold, got " .. wesnoth.sides[1].gold)
        assert(wesnoth.sides[2].gold == 30, "Expected 30g starting gold for side 2, got " .. wesnoth.sides[2].gold)
        assert(wml.variables.cp_hero_rework == true, "Expected cp_hero_rework == true")
        mark("draft_30g_baseline")

        check_catalog_and_tagging()
        local hero1 = assert(wesnoth.units.find_on_map { side = 1, canrecruit = true }[1])
        check_quoting_and_rules(hero1)
        check_effects_overlay_and_reload(hero1)
    elseif turn == 2 and side == 1 and not wml.variables.cp_util_t2_done then
        wml.variables.cp_util_t2_done = true
        -- Both sides have drafted by Turn 2; verify baseline 0g/turn passive income.
        assert(wesnoth.sides[1].gold == 30,
            "Expected baseline 0g/turn passive income on Turn 2 (30g), got " .. wesnoth.sides[1].gold)
        mark("baseline_zero_passive_income")

        local hero1 = assert(wesnoth.units.find_on_map { side = 1, canrecruit = true }[1])
        local hero2 = assert(wesnoth.units.find_on_map { side = 2, canrecruit = true }[1])
        assert(hero2.variables.cp_hero == true, "Expected side 2 hero to be drafted by Turn 2")
        check_fog_and_privacy(hero1, hero2)
        prepare_respawn_and_mender(hero1)
    elseif turn == 4 and side == 1 and not wml.variables.cp_util_t4_done then
        wml.variables.cp_util_t4_done = true
        verify_respawn_and_scoreboard()
        mark("ALL_PASSED")
        local ut = rawget(_G, "unit_test")
        if ut and ut.succeed then
            ut.succeed()
        end
    end
end
