--! #textdomain wesnoth-crownstone-pass

local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")

local function active_hero(x, y)
    local side = wesnoth.current.side
    if (side ~= 1 and side ~= 2) or not x or not y then return end
    local hero = wesnoth.units.get(x, y)
    if hero and hero.side == side and hero.variables.cp_hero and hero.hitpoints > 0 then return hero end
end

function cp_can_grant_test_xp(x, y)
    return active_hero(x, y) ~= nil
end

function wesnoth.wml_actions.cp_test_grant_xp()
    if wesnoth.current.synced_state ~= "synced" then return end
    local ctx = wesnoth.current.event_context
    local hero = active_hero(ctx.x1, ctx.y1)
    if not hero then return end

    local rank, xp = progression.hero_rank(hero), hero.experience
    -- Add only the shortfall. Do not spend overflow on a second rank here.
    hero.experience = math.max(xp, progression.cost(rank))
    progression.advance(hero, 1)
    if progression.hero_rank(hero) == rank then hero.experience = xp end
end
