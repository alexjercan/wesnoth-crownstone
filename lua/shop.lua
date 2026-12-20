--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local catalog = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_catalog.lua")
local legacy = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_catalog_legacy.lua")
local CAPACITY = 3
local FOUNTAIN_RADIUS = 2 -- Match the Fountain Shop menu in gameplay.lua.
local shop = { catalog = catalog, capacity = CAPACITY }

-- Keep old saves' equipment and resale values without offering the retired
-- items for purchase or conflating them with same-name replacements.
function shop.item(id)
    return catalog.by_id[id] or legacy.by_id[id]
end

-- A detached, sparse array of item IDs. Iterate from 1 to capacity, not with ipairs.
-- Unit variables are part of the hero's save and respawn snapshot.
function shop.inventory(unit)
    local stored, slots = unit.variables.cp_shop_inventory or {}, {}
    for i = 1, CAPACITY do slots[i] = stored["slot" .. i] end
    return slots
end

local function context(hero_id)
    local side = wesnoth.current.side
    local player = side and side >= 1 and side <= 6 and wesnoth.sides[side]
    if not player or player.controller == "null" then return nil, "wrong_side" end
    local hero = type(hero_id) == "string" and wesnoth.units.get(hero_id)
    if not hero or hero.valid ~= "map" or hero.hitpoints <= 0 or not hero.canrecruit
        or not hero.variables.cp_hero then
        return nil, "no_live_hero"
    end
    if hero.side ~= side then return nil, "wrong_side" end
    local team = player.team_name
    local fountain = (team == "sw" or team == "ne") and wesnoth.current.map.special_locations[team .. "_fountain"]
    if not fountain or wesnoth.map.distance_between(hero.x, hero.y, fountain[1], fountain[2]) > FOUNTAIN_RADIUS then
        return nil, "outside_fountain"
    end
    return hero, player
end

local function full_price(item)
    return item.purchase_gold or item.recipe.total_gold
end

local function sale_value(item)
    return full_price(item) // 2
end

local function store_inventory(hero, slots)
    local stored = {}
    for i = 1, CAPACITY do stored["slot" .. i] = slots[i] end
    hero.variables.cp_shop_inventory = stored
end

-- Quote even blocked offers. Plan against a detached inventory and only use
-- direct ingredients, including any finished items listed in this recipe.
local function plan(item, slots, gold)
    local needed = {}
    if item.recipe then
        for _, ingredient in ipairs(item.recipe.ingredients) do
            needed[ingredient.id] = (needed[ingredient.id] or 0) + ingredient.count
        end
    end
    local result, consumed, first_empty, credit = {}, {}, nil, 0
    for i = 1, CAPACITY do
        local id = slots[i]
        if not id then
            first_empty = first_empty or i
        elseif (needed[id] or 0) > 0 then
            needed[id] = needed[id] - 1
            consumed[#consumed + 1] = { slot = i, id = id }
            credit = credit + full_price(catalog.by_id[id])
        else
            result[i] = id
        end
    end
    local price = full_price(item)
    local quote = {
        item = item, action = "buy", full_price = price, credit = credit,
        net_price = price - credit, consumed = consumed,
    }
    local destination = consumed[1] and consumed[1].slot or first_empty
    if not destination then return quote, nil, "inventory_full" end
    if gold < quote.net_price then return quote, nil, "insufficient_gold" end
    result[destination] = item.id
    return quote, result
end

-- Read-only rendering data for the current side's hero. Offers follow catalog order.
-- Catalog entries are read-only; slots and offer/status tables are detached.
function shop.status(hero_id)
    local hero, player = context(hero_id)
    if not hero then return nil, player end
    local slots, gold, offers, sale_values, slot_items = shop.inventory(hero), player.gold, {}, {}, {}
    for i = 1, CAPACITY do
        local item = shop.item(slots[i])
        if item then sale_values[i], slot_items[i] = sale_value(item), item end
    end
    for i, item in ipairs(catalog.items) do
        local offer, result, reason = plan(item, slots, gold)
        offer.available, offer.reason = result ~= nil, reason
        offers[i] = offer
    end
    return { slots = slots, gold = gold, offers = offers, sale_values = sale_values, slot_items = slot_items }
end

-- Read-only quote for any hero, in or out of the fountain area.
-- Returns the quote and the reason the purchase is blocked, if any.
function shop.quote(unit, item_id)
    local item = type(item_id) == "string" and catalog.by_id[item_id]
    if not item then return nil, "unknown_item" end
    local quote, _, reason = plan(item, shop.inventory(unit), wesnoth.sides[unit.side].gold)
    return quote, reason
end

-- Buy in a synced event. The catalog determines the ingredients and price.
function shop.apply(hero_id, item_id)
    if wesnoth.current.synced_state ~= "synced" then return false, "not_synced" end
    local hero, player = context(hero_id)
    if not hero then return false, player end
    local item = type(item_id) == "string" and catalog.by_id[item_id]
    if not item then return false, "unknown_item" end
    local quote, result, reason = plan(item, shop.inventory(hero), player.gold)
    if not result then return false, reason end

    store_inventory(hero, result)
    player.gold = player.gold - quote.net_price
    wesnoth.wml_actions.disallow_undo {}
    return true
end

-- Sell one slot in a synced event. The expected ID guards a stale slot selection.
function shop.sell(hero_id, slot, expected_id)
    if wesnoth.current.synced_state ~= "synced" then return false, "not_synced" end
    local hero, player = context(hero_id)
    if not hero then return false, player end
    if type(slot) ~= "number" or slot < 1 or slot > CAPACITY or slot % 1 ~= 0 then
        return false, "invalid_slot"
    end
    local slots = shop.inventory(hero)
    local item = type(expected_id) == "string" and shop.item(expected_id)
    if not item or slots[slot] ~= expected_id then return false, "item_mismatch" end

    local payout = sale_value(item)
    slots[slot] = nil
    store_inventory(hero, slots)
    player.gold = player.gold + payout
    wesnoth.wml_actions.disallow_undo {}
    return true
end

function shop.transact(hero_id, choice)
    if choice.action == "buy" then return shop.apply(hero_id, choice.item_id) end
    if choice.action == "sell" then return shop.sell(hero_id, choice.slot, choice.item_id) end
    return false, "cancelled"
end

-- Call from a synced menu event. choose(view) runs on the owner only and returns
-- a selection or nil to cancel. It must not change game state.
function shop.interact(hero_id, choose)
    if wesnoth.current.synced_state ~= "synced" then return false, "not_synced" end
    local hero, player = context(hero_id)
    if not hero then return false, player end
    local side = hero.side
    if player.controller == "ai" then return false, "cancelled" end
    local choice = wesnoth.sync.evaluate_single(_ "Fountain Shop", function()
        local view = shop.status(hero_id)
        return view and choose(view) or {}
    end, function() return {} end, side)
    if wesnoth.current.side ~= side then return false, "wrong_side" end
    local applied, reason = shop.transact(hero_id, choice)
    -- Older replays contain only one selection per opening.
    return applied, reason, choice.keep_open == true
end

return shop
