--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local vformat = stringx.vformat
local dialog_path = "~add-ons/wesnoth-crownstone/gui/fountain_shop.cfg"
local shop_ui = {}

local color = {
    mint = "#a4e7cd", muted = "#aab9b5", gold = "#e8bc78", blocked = "#ff9595",
    Defense = "#9bc6fa", Attack = "#e8bc78", Utility = "#9ce7c9",
}
local category_names = { Defense = _ "Defense", Attack = _ "Attack", Utility = _ "Utility" }
local reasons = {
    insufficient_gold = _ "Not enough gold",
    inventory_full = _ "Inventory full",
}

local function escape(text)
    return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function tint(text, shade)
    return ('<span color="%s">%s</span>'):format(shade, escape(text))
end

local function gold(amount)
    return vformat(_ "$amount gold", { amount = amount })
end

local function price(offer, balance)
    return tint(gold(offer.net_price), offer.net_price <= balance and color.gold or color.blocked)
end

local function effect_lines(text)
    -- Use the live catalog wording. Split listed bonuses, but keep qualifiers
    -- such as ", or +3 when initiating..." attached to their bonus.
    local clauses = text:gsub(" pp", "%%"):gsub("; ", ";\n"):gsub("%. ", ".\n"):gsub(" and (%+%d)", "\n%1")
    local bonuses, prose = {}, {}
    for clause in clauses:gmatch("[^\n]+") do
        if clause:match("^[+%d]") or clause:match("^Recover %+") then
            bonuses[#bonuses + 1] = tint(clause:gsub("[.;]$", ""), color.mint)
        else
            prose[#prose + 1] = escape(clause)
        end
    end
    if #prose > 0 then
        if #bonuses > 0 then bonuses[#bonuses + 1] = "" end
        bonuses[#bonuses + 1] = table.concat(prose, " ")
    end
    return bonuses
end

local function details(offer, items, owned)
    local item = offer.item
    local lines = effect_lines(item.effect_text)
    if not item.stack_duplicates then
        lines[#lines + 1] = tint(_ "Bonuses from duplicate copies do not stack.", color.muted)
    end
    if item.recipe or offer.credit > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = tint(vformat(_ "Full price: $price", { price = gold(offer.full_price) }), color.muted)
        lines[#lines + 1] = tint(vformat(_ "Ingredient credit: $price", { price = gold(offer.credit) }), color.mint)
    end
    if #offer.consumed > 0 then
        lines[#lines + 1] = '<b>' .. escape(_ "Ingredients to consume:") .. '</b>'
        for i = 1, #offer.consumed do
            local entry = offer.consumed[i]
            lines[#lines + 1] = escape(vformat(_ "Slot $slot: $item", {
                slot = entry.slot, item = items[entry.id].name,
            }))
        end
    end
    if item.recipe then
        lines[#lines + 1] = '<b>' .. escape(_ "Recipe") .. '</b>'
        for i = 1, #item.recipe.ingredients do
            local ingredient = item.recipe.ingredients[i]
            local count = math.min(owned[ingredient.id] or 0, ingredient.count)
            local text = vformat(_ "$name  ($owned/$needed)", {
                name = items[ingredient.id].name, owned = count, needed = ingredient.count,
            })
            lines[#lines + 1] = tint(text, count > 0 and color.mint or color.muted)
        end
    end
    return table.concat(lines, "\n")
end

-- Rendering only. shop.interact owns synchronized validation and execution.
function shop_ui.choose(view)
    if not view.offers[1] then return nil end
    local cfg = wml.get_child(wml.load(dialog_path), "resolution")
    local items, owned = {}, {}
    for _, offer in ipairs(view.offers) do items[offer.item.id] = offer.item end

    local selected
    local function preshow(dialog)
        dialog.gold.label = tint(gold(view.gold), color.gold)
        for i = 1, 3 do
            local id = view.slots[i]
            local item = view.slot_items[i]
            if item then
                owned[id] = (owned[id] or 0) + 1
            end
            local prefix = "slot_" .. i
            dialog[prefix .. "_icon"].label = (item and item.image or "misc/blank-hex.png") .. "~SCALE(36,36)"
            dialog[prefix .. "_name"].label = item and item.name or (id and _ "Unknown item" or _ "Empty")
            local payout = view.sale_values[i]
            local sell = dialog[prefix .. "_sell"]
            sell.label = payout and vformat(_ "Sell: $price", { price = gold(payout) }) or _ "Sell"
            sell.enabled = payout ~= nil
            sell.visible = payout and "visible" or "hidden"
        end
        for _, offer in ipairs(view.offers) do
            local row = dialog.catalog:add_item()
            row.item_icon.label = offer.item.image .. "~SCALE(34,34)"
            row.item_name.label = offer.item.name
            row.item_cost.label = price(offer, view.gold)
        end
        local function preview()
            local offer = view.offers[dialog.catalog.selected_index]
            if not offer then
                dialog.accept_offer.enabled = false
                return
            end
            local item = offer.item
            dialog.preview_icon.label = item.image .. "~SCALE(48,48)"
            dialog.preview_name.label = '<span size="large" weight="bold">' .. escape(item.name) .. '</span>\n'
                .. tint(category_names[item.category], color[item.category])
            dialog.preview_cost.label = price(offer, view.gold)
            dialog.availability.label = offer.available and ""
                or tint(reasons[offer.reason] or _ "Unavailable", color.blocked)
            dialog.details.label = details(offer, items, owned)
            dialog.accept_offer.enabled = offer.available
        end
        dialog.catalog.on_modified = preview
        dialog.catalog.selected_index = 1
        dialog.catalog:focus()
        preview()
    end
    local result = gui.show_dialog(cfg, preshow, function(dialog)
        selected = view.offers[dialog.catalog.selected_index]
    end)
    if result == 1 and selected and selected.available then
        return { action = "buy", item_id = selected.item.id }
    end
    -- Return values 11-13 are the three inventory buttons, not catalog rows.
    local slot = result - 10
    if slot >= 1 and slot <= 3 and view.sale_values[slot] then
        return { action = "sell", slot = slot, item_id = view.slots[slot] }
    end
    return nil
end

return shop_ui
