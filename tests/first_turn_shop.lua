-- Run on each drafted hero's first turn, at its real spawn point.
local shop = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop.lua")
local effects = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local boots = "cp254-marching-boots"

return function(hero)
    local player = wesnoth.sides[hero.side]
    local moves = hero.max_moves
    assert(wesnoth.current.turn == 1 and player.gold == 30)
    assert(hero.moves == 0 and hero.attacks_left == 0, "Hero can move or attack on turn 1")
    assert(shop.apply(hero.id, boots), "Cannot buy boots at the first-turn spawn")
    effects.refresh(hero)
    assert(shop.inventory(hero)[1] == boots and player.gold == 10 and hero.max_moves == moves + 1)
    assert(hero.moves == 0 and hero.attacks_left == 0, "Buying boots unlocked first-turn movement or combat")
    assert(shop.sell(hero.id, 1, boots), "Cannot sell boots on the first turn")
    effects.refresh(hero)
    assert(not shop.inventory(hero)[1] and player.gold == 20 and hero.max_moves == moves)
    assert(hero.moves == 0 and hero.attacks_left == 0, "Selling boots unlocked first-turn movement or combat")
    player.gold = 30
end
