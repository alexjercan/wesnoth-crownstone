local actions = wesnoth.wml_actions
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local shop = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop.lua")
local effects = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local SHIELD = "cp254-wooden-shield"

function actions.cp_test_hero_rework()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side ~= 1 and side ~= 2 then return end
    local hero = assert(wesnoth.units.find_on_map { side = side, canrecruit = true }[1])
    assert(wml.variables.cp_hero_rework == true, "Scenario did not enable the revised hero catalog")
    assert(hero.variables.cp_hero_rework == true, "Draft did not use the revised hero catalog")
    local compact = wesnoth.scenario.id == "Crownstone_Pass_1v1"
    if turn == 1 then
        if compact then
            local map = wesnoth.current.map
            assert(map.playable_width == 25 and map.playable_height == 15, "Wrong compact map")
            for i = 3, 6 do assert(wesnoth.sides[i].controller == "null") end
            for i = 7, 8 do assert(wesnoth.sides[i].controller == "ai") end
        else
            assert(rawget(_G, "cp_can_grant_test_xp") == nil and actions.cp_test_grant_xp == nil,
                "Standard match loaded the compact XP helper")
        end
        wesnoth.require("~add-ons/wesnoth-crownstone/tests/first_turn_shop.lua")(hero)
        assert(progression.hero_rank(hero) == 0 and hero.max_experience == 10)
        local unit_type = wesnoth.unit_types[hero.type]
        assert(hero.__cfg.image == unit_type.image and not wml.get_child(unit_type.__cfg, "variation"))
        for trait in wml.child_range(wml.get_child(hero.__cfg, "modifications"), "trait") do
            assert(trait.id ~= "cp_inherited")
        end
    elseif turn == 2 then
        local armed = hero.attacks_left
        local hp = hero.max_hitpoints
        assert(shop.apply(hero.id, SHIELD))
        effects.refresh(hero)
        assert(hero.max_hitpoints > hp)
        if compact then
            local overflow = side - 1
            hero.experience = side == 1 and 0 or progression.cost(0) + overflow
            assert(cp_can_grant_test_xp(hero.x, hero.y), "XP shortcut rejected the active hero")
            wesnoth.game_events.fire("cp_smoke_grant_xp", hero.x, hero.y)
            assert(progression.hero_rank(hero) == 1 and hero.experience == overflow,
                "XP shortcut did not grant exactly one rank and preserve overflow")
        end
        local xp, current = 0, progression.hero_rank(hero)
        for rank = current, 9 do xp = xp + progression.cost(rank) end
        hero.experience = xp + 1
        progression.advance(hero, 10 - current)
        assert(progression.hero_rank(hero) == 10 and hero.level == 10)
        assert(hero.experience == 1 and hero.max_experience == 30 and hero.attacks_left == armed)
        assert(shop.inventory(hero)[1] == SHIELD and hero.max_hitpoints >= hp + 3)
        if side == 2 then wesnoth.log("warning", "Crownstone hero rework match test passed.") end
    end
end
