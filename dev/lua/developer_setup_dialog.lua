--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local t = wml.tag
local title = _ "Developer Setup"

local function menu(prompt, options)
    local entries = {}
    for i, option in ipairs(options) do
        entries[i] = type(option) == "table" and option or { label = option }
    end
    entries[#options + 1] = { label = _ "Cancel" }
    local index = gui.show_narration({ title = title, message = prompt }, entries)
    if index and options[index] then return index end
end

local function numbers(fields)
    local grid = {}
    for i, field in ipairs(fields) do
        grid[#grid + 1] = t.row {
            t.column { border = "all", border_size = 6, horizontal_alignment = "left", t.label { label = field.label } },
            t.column { border = "all", border_size = 6, t.text_box { id = "value" .. i } },
        }
    end
    grid[#grid + 1] = t.row {
        t.column { t.button { id = "ok", label = _ "Apply", return_value = -1 } },
        t.column { t.button { id = "cancel", label = _ "Cancel", return_value = -2 } },
    }
    local values = {}
    local result = gui.show_dialog({
        t.tooltip { id = "tooltip_large" }, t.helptip { id = "tooltip_large" }, t.grid(grid),
    }, function(dialog)
        for i, field in ipairs(fields) do dialog["value" .. i].text = tostring(field.value) end
        dialog.value1:focus()
    end, function(dialog)
        for i in ipairs(fields) do values[i] = tonumber(dialog["value" .. i].text) end
    end)
    if result == -1 then return values end
end

return function(hero, opponent, shop)
    local options = { _ "Set Gold", _ "Equip Catalog Item", _ "Clear Equipment Slot", _ "Grant XP", _ "Stage Duel" }
    local action = menu(_ "Choose a setup action", options)
    if action == 1 then
        local values = numbers { { label = _ "Gold (0-99999)", value = wesnoth.sides[hero.side].gold } }
        if values then return { action = "gold", amount = values[1] } end
    elseif action == 2 or action == 3 then
        local slots, names = shop.inventory(hero), {}
        for i = 1, shop.capacity do
            local item = shop.item(slots[i])
            names[i] = string.format(tostring(_ "Slot %d: %s"), i, item and item.name or _ "Empty")
        end
        local slot = menu(_ "Choose an equipment slot", names)
        if not slot then return end
        if action == 3 then return { action = "clear", slot = slot } end
        local items = {}
        for i, item in ipairs(shop.catalog.items) do items[i] = { label = item.name, image = item.image } end
        local item = shop.catalog.items[menu(_ "Choose a catalog item", items)]
        if item then return { action = "equip", slot = slot, item_id = item.id } end
    elseif action == 4 then
        local values = numbers { { label = _ "XP to add (1-1000)", value = 10 } }
        if values then return { action = "xp", amount = values[1] } end
    elseif action == 5 then
        if not opponent then
            gui.show_prompt(title, _ "The other side needs a live local hero.", "ok", true)
            return
        end
        local values = numbers {
            { label = string.format(tostring(_ "Your HP (1-%d)"), hero.max_hitpoints), value = hero.max_hitpoints },
            { label = string.format(tostring(_ "Rival HP (1-%d)"), opponent.max_hitpoints), value = opponent.max_hitpoints },
        }
        if values then return { action = "duel", hero_hp = values[1], rival_hp = values[2] } end
    end
end
