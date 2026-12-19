local actions = wesnoth.wml_actions
local progression = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_progression.lua")
local shop = wesnoth.dofile("~add-ons/wesnoth_moba/lua/shop.lua")
local effects = wesnoth.dofile("~add-ons/wesnoth_moba/lua/shop_effects.lua")
local SHIELD = "cp254-wooden-shield"

function actions.cp_test_hero_rework()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side ~= 1 and side ~= 2 then return end
    local hero = assert(wesnoth.units.find_on_map { side = side, canrecruit = true }[1])
    assert(wml.variables.cp_hero_rework == true, "Standard scenario did not enable the revised hero catalog")
    assert(hero.variables.cp_hero_rework == true, "Draft did not use the revised hero catalog")
    if turn == 1 then
        assert(hero.attacks_left == 0 and hero.moves == 0, "Rework changed draft turn restrictions")
        assert(progression.hero_rank(hero) == 0 and hero.max_experience == 10)
        assert(hero.variation == "cp_rework_0")
        for trait in wml.child_range(wml.get_child(hero.__cfg, "modifications"), "trait") do
            assert(trait.id ~= "cp_inherited")
        end
    elseif turn == 2 then
        local armed = hero.attacks_left
        local hp = hero.max_hitpoints
        assert(shop.apply(hero.id, SHIELD))
        effects.refresh(hero)
        assert(hero.max_hitpoints > hp)
        local xp = 0
        for rank = 0, 9 do xp = xp + progression.cost(rank) end
        hero.experience = xp + 1
        progression.advance(hero, 10)
        assert(progression.hero_rank(hero) == 10 and hero.level == 2 and hero.variation == "cp_rework_10")
        assert(hero.experience == 1 and hero.max_experience == 30 and hero.attacks_left == armed)
        assert(shop.inventory(hero)[1] == SHIELD and hero.max_hitpoints >= hp + 3)
        if side == 2 then wesnoth.log("warning", "Crownstone hero rework match test passed.") end
    end
end
