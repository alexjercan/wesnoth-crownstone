--! #textdomain wesnoth-crownstone-pass

-- Isolated 3-general + 1-Utility inventory slot playtest hooks (todo #449).
-- All gameplay and UI changes are gated on wml.variables.cp_utility_slot_playtest == true,
-- leaving public Crownstone_Pass, old saves, and economy playtest variants untouched.

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local vformat = stringx.vformat

local M = {}

M.BASE_CAPACITY = 3
M.GENERAL_SLOTS = 3
M.UTILITY_SLOT = 4
M.UTILITY_CAPACITY = 4

-- Explicitly tagged Utility-slot-eligible items (9 items).
-- Excludes Bastion Shield and every item with direct hero weapon damage,
-- extra strikes, critical hit chance, offensive accuracy, or offensive hit control.
local UTILITY_SLOT_ITEMS = {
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

function M.is_enabled()
    return wml.variables.cp_utility_slot_playtest == true
end

function M.capacity()
    return M.is_enabled() and M.UTILITY_CAPACITY or M.BASE_CAPACITY
end

function M.is_utility_slot(slot)
    return M.is_enabled() and slot == M.UTILITY_SLOT
end

function M.tag_catalog(catalog)
    for _, item in ipairs(catalog.items) do
        item.utility_slot = UTILITY_SLOT_ITEMS[item.id] == true
    end
    return catalog
end

function M.is_utility_item(item)
    return item ~= nil and item.utility_slot == true
end

function M.slot_accepts(slot, item)
    if type(slot) ~= "number" or slot % 1 ~= 0 or not item then
        return false
    end
    if not M.is_enabled() then
        return slot >= 1 and slot <= M.BASE_CAPACITY
    end
    if slot >= 1 and slot <= M.GENERAL_SLOTS then
        return true
    end
    if slot == M.UTILITY_SLOT then
        return M.is_utility_item(item)
    end
    return false
end

function M.slot_label(slot)
    if not M.is_enabled() then
        return vformat(_ "Slot $slot", { slot = slot })
    end
    if slot == M.UTILITY_SLOT then
        return _ "Utility slot"
    end
    return vformat(_ "General slot $slot", { slot = slot })
end

-- Four-slot quoting and destination selection for the isolated Utility slot playtest:
-- * Consumes direct recipe ingredients across slots 1..4 (general slots first).
-- * Rejects duplicate copies of non-stacking items still present after consumption.
-- * Utility-eligible items prefer slot 4 (Utility) when free, else fall back to a
--   freed or empty general slot (1..3).
-- * Non-Utility items may only land in general slots (1..3), replacing consumed
--   general components even when full, and are rejected if only slot 4 is free.
function M.plan(item, slots, gold, catalog, full_price)
    local needed = {}
    if item.recipe then
        for _, ingredient in ipairs(item.recipe.ingredients) do
            needed[ingredient.id] = (needed[ingredient.id] or 0) + ingredient.count
        end
    end

    local result, consumed, credit = {}, {}, 0
    local first_consumed_general = nil
    for i = 1, M.UTILITY_CAPACITY do
        local id = slots[i]
        if id and (needed[id] or 0) > 0 then
            needed[id] = needed[id] - 1
            consumed[#consumed + 1] = { slot = i, id = id }
            credit = credit + full_price(catalog.by_id[id])
            if i <= M.GENERAL_SLOTS and not first_consumed_general then
                first_consumed_general = i
            end
        elseif id then
            result[i] = id
        end
    end

    local price = full_price(item)
    local utility_eligible = M.is_utility_item(item)
    local quote = {
        item = item,
        action = "buy",
        full_price = price,
        credit = credit,
        net_price = price - credit,
        consumed = consumed,
        utility_eligible = utility_eligible,
    }

    if not item.stack_duplicates then
        for i = 1, M.UTILITY_CAPACITY do
            if result[i] == item.id then
                return quote, nil, "duplicate_item"
            end
        end
    end

    local first_empty_general = nil
    for i = 1, M.GENERAL_SLOTS do
        if not result[i] then
            first_empty_general = i
            break
        end
    end

    local destination = nil
    if utility_eligible then
        if not result[M.UTILITY_SLOT] then
            destination = M.UTILITY_SLOT
        else
            destination = first_consumed_general or first_empty_general
        end
    else
        destination = first_consumed_general or first_empty_general
    end

    quote.destination = destination
    if not destination then
        if not utility_eligible and not result[M.UTILITY_SLOT] then
            return quote, nil, "general_slots_full"
        end
        return quote, nil, "inventory_full"
    end
    if not M.slot_accepts(destination, item) then
        return quote, nil, "invalid_destination"
    end
    if gold < quote.net_price then
        return quote, nil, "insufficient_gold"
    end

    result[destination] = item.id
    return quote, result
end

function M.overlay_y(index, total_items)
    if M.is_enabled() and total_items >= 4 then
        return 16 + 11 * (index - 1)
    end
    return 19 + 12 * (index - 1)
end

return M
