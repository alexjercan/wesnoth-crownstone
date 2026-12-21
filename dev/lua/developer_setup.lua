--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local root = "~add-ons/wesnoth-crownstone/"
local shop = wesnoth.dofile(root .. "lua/shop.lua")
local effects = wesnoth.dofile(root .. "lua/shop_effects.lua")
local progression = wesnoth.dofile(root .. "lua/hero_progression.lua")
local choose = wesnoth.dofile(root .. "dev/lua/developer_setup_dialog.lua")
local actions, units = wesnoth.wml_actions, wesnoth.units
local arena = { { 12, 7 }, { 12, 8 } }
local setup = {}

local function live_hero(unit, side)
    return unit and unit.valid == "map" and unit.side == side and unit.canrecruit
        and unit.variables.cp_hero and unit.hitpoints > 0 and not unit.status.petrified
end

local function context(x, y)
    local side = wesnoth.current.side
    if wesnoth.scenario.id ~= "Crownstone_Pass_1v1" or wesnoth.current.turn < 2
        or (side ~= 1 and side ~= 2) or not x or not y then return end
    local player = wesnoth.sides[side]
    -- This scenario is only launched as local hotseat. Never accept AI or remote input.
    if not player.is_local or player.controller ~= "human" then return end
    local hero = units.get(x, y)
    if live_hero(hero, side) then return hero, player end
end

local function integer(value, low, high)
    return type(value) == "number" and value >= low and value <= high and value % 1 == 0
end

local function rival(hero)
    local other_side = 3 - hero.side
    local player = wesnoth.sides[other_side]
    if not player.is_local or player.controller ~= "human" or not wesnoth.sides.is_enemy(other_side, hero.side) then return end
    local other = units.find_on_map { side = other_side, canrecruit = true }
    if #other == 1 and live_hero(other[1], other_side) then return other[1] end
end

local function stage(hero, choice)
    local opponent = rival(hero)
    if not opponent then return false, _ "The other side needs a live local hero." end
    local side = hero.side
    local heroes = { [side] = hero, [opponent.side] = opponent }
    local hp = { [side] = choice.hero_hp, [opponent.side] = choice.rival_hp }
    for i, hex in ipairs(arena) do
        if not integer(hp[i], 1, heroes[i].max_hitpoints) then
            return false, _ "Set each hero's HP between 1 and its current maximum."
        end
        local occupant = units.get(table.unpack(hex))
        if occupant and occupant.id ~= hero.id and occupant.id ~= opponent.id then
            return false, _ "A duel hex is occupied."
        end
    end
    -- Remove both first so this also works when the duelists have swapped hexes.
    for _, unit in ipairs(heroes) do units.extract(unit) end
    for i, unit in ipairs(heroes) do
        unit.hitpoints, unit.resting = hp[i], false
        unit:to_map(arena[i][1], arena[i][2], false)
    end
    hero = heroes[side]
    hero.attacks_left = math.max(hero.attacks_left, 1)
    return true
end

function cp_can_open_developer_setup(x, y)
    return context(x, y) ~= nil
end

-- The dialog supplies data, not authority. Recheck the event hex and unit ID
-- after the synced choice, and do not mutate anything on rejected commands.
function setup.apply(x, y, hero_id, choice)
    if wesnoth.current.synced_state ~= "synced" then return false end
    local hero, player = context(x, y)
    if not hero or hero.id ~= hero_id or type(choice) ~= "table" then return false end
    local action = choice.action
    if action == "gold" and integer(choice.amount, 0, 99999) then
        player.gold = choice.amount
    elseif (action == "equip" or action == "clear") and integer(choice.slot, 1, shop.capacity) then
        local item_id = choice.item_id
        if action == "equip" and (type(item_id) ~= "string" or not shop.catalog.by_id[item_id]) then
            return false, _ "Choose an item from the current catalog."
        end
        local slots, stored = shop.inventory(hero), {}
        slots[choice.slot] = action == "equip" and item_id or nil
        for i = 1, shop.capacity do stored["slot" .. i] = slots[i] end
        hero.variables.cp_shop_inventory = stored
        effects.refresh(hero)
    elseif action == "xp" and integer(choice.amount, 1, 1000) and progression.hero_rank(hero) < 20 then
        hero.experience = hero.experience + choice.amount
        progression.advance(hero)
    elseif action == "duel" then
        local ok, reason = stage(hero, choice)
        if not ok then return false, reason end
    else
        return false, _ "Invalid setup value, or the hero is at the maximum level."
    end
    actions.disallow_undo {}
    return true
end

function actions.cp_open_developer_setup()
    if wesnoth.current.synced_state ~= "synced" then return end
    local ctx = wesnoth.current.event_context
    local hero = context(ctx.x1, ctx.y1)
    if not hero then return end
    local id = hero.id
    local choice = wesnoth.sync.evaluate_single(_ "Developer Setup", function()
        return choose(hero, rival(hero), shop) or {}
    end, function() return {} end, hero.side)
    if not choice.action then return end
    local ok, reason = setup.apply(ctx.x1, ctx.y1, id, choice)
    if ok then
        local x, y = wesnoth.interface.get_hovered_hex()
        if x then wesnoth.interface.highlight_hex(x, y) end
        actions.redraw { clear_shroud = choice.action == "duel" }
    elseif reason and wesnoth.sides[wesnoth.current.side].is_local then
        gui.show_prompt(_ "Developer Setup", reason, "ok", true)
    end
end

return setup
