--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local core = wesnoth.textdomain("wesnoth")
local tags = wml.tag
local vformat = stringx.vformat
local inspect = {}
local aura_view = wesnoth.require("~add-ons/wesnoth_moba/lua/aura_view.lua")
local shop_status = wesnoth.require("~add-ons/wesnoth_moba/lua/shop_status.lua")

local damage_types = {
    { "blade", core "blade" }, { "pierce", core "pierce" }, { "impact", core "impact" },
    { "fire", core "fire" }, { "cold", core "cold" }, { "arcane", core "arcane" },
}
local range_names = { melee = core "melee", ranged = core "ranged" }

local function escape(text)
    return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function bold(text)
    return "<b>" .. escape(text) .. "</b>"
end

local function column(widget, options)
    local cfg = options or { horizontal_alignment = "left" }
    cfg[#cfg + 1] = widget
    return tags.column(cfg)
end

local function label(text, wrap_at)
    return tags.label {
        label = text, use_markup = true, text_alignment = "left",
        wrap = wrap_at ~= nil, characters_per_line = wrap_at,
    }
end

local function line(text, wrap_at, gap)
    return tags.row { column(label(text, wrap_at), {
        horizontal_alignment = "left", border = "bottom", border_size = gap or 0,
    }) }
end

local function resistance_table(unit)
    local function cell(text)
        return column(label(text), { horizontal_alignment = "left", border = "right", border_size = 12 })
    end
    local grid = { tags.row { cell(bold(_ "Damage type")), cell(bold(_ "Offense")), cell(bold(_ "Defense")) } }
    for _, entry in ipairs(damage_types) do
        -- No opponent or weapon is supplied: this is not a matchup forecast.
        local offense = unit:resistance_against(entry[1], true)
        local defense = unit:resistance_against(entry[1], false)
        grid[#grid + 1] = tags.row { cell(escape(entry[2])), cell(offense .. "%"), cell(defense .. "%") }
    end
    return tags.row { column(tags.grid(grid)) }
end

local function stats(unit, values, viewer)
    local rows = {
        line(escape(vformat(_ "HP: $hp/$max  |  Moves: $moves/$max_moves  |  Vision: $vision", {
            hp = unit.hitpoints, max = unit.max_hitpoints, moves = unit.moves,
            max_moves = unit.max_moves, vision = unit.vision,
        }))),
        line(escape(vformat(_ "Terrain defense here: $defense%", { defense = unit:defense_on(unit.loc) })), nil, 12),
    }
    local major, other = shop_status.read(unit, viewer)
    if #major + #other > 0 then
        rows[#rows + 1] = line(bold(shop_status.title), nil, 4)
        for _, group in ipairs { major, other } do
            for _, entry in ipairs(group) do rows[#rows + 1] = line(escape(entry.text), 42, 3) end
        end
        rows[#rows + 1] = line("", nil, 4)
    end
    rows[#rows + 1] = line(bold(vformat(_ "Base weapons ($left attacks left)", { left = unit.attacks_left })))
    for i = 1, #unit.attacks do
        local weapon = unit.attacks[i]
        local damage_type = weapon.type
        for _, entry in ipairs(damage_types) do
            if entry[1] == damage_type then
                damage_type = entry[2]
                break
            end
        end
        rows[#rows + 1] = line(escape(vformat(_ "$name: $damage x $strikes ($type, $range)", {
            name = weapon.description, damage = weapon.damage, strikes = weapon.number,
            type = damage_type, range = range_names[weapon.range] or weapon.range,
        })), 40)
    end
    if #unit.attacks == 0 then rows[#rows + 1] = line(escape(_ "No weapons")) end
    rows[#rows + 1] = line(escape(_ "Use the attack forecast for conditional bonuses and target effects."), 40, 12)
    rows[#rows + 1] = line(bold(values and _ "Combat resistances (visible auras only)" or _ "Combat resistances"), 42)
    rows[#rows + 1] = resistance_table(aura_view.resistance_unit(unit, values))
    if values then
        local modifiers = aura_view.lines(unit, values)
        rows[#rows + 1] = line(bold(aura_view.title), nil, 4)
        if #modifiers == 0 then rows[#rows + 1] = line(escape(_ "No modifiers from visible sources."), 42) end
        for _, text in ipairs(modifiers) do rows[#rows + 1] = line(escape(text), 42, 3) end
        if #modifiers > 0 then
            for _, text in ipairs(aura_view.notes(unit, values)) do
                rows[#rows + 1] = line(escape(text), 42, 3)
            end
        end
    end
    return tags.grid(rows)
end

local function inventory(unit, shop)
    local rows = {}
    local slots = shop.inventory(unit)
    for i = 1, shop.capacity do
        local item = shop.item(slots[i])
        local text = bold(vformat(_ "$slot. $item", { slot = i, item = item and item.name or _ "Empty" }))
        if item then
            text = text .. '\n<span size="small">' .. escape(item.effect_text:gsub(" pp", "%%"))
            if not item.stack_duplicates then
                text = text .. "\n" .. escape(_ "Bonuses from duplicate copies do not stack.")
            end
            text = text .. "</span>"
        end
        rows[#rows + 1] = tags.row {
            column(tags.image {
                label = (item and item.image or "misc/blank-hex.png") .. "~SCALE(38,38)",
            }, { vertical_alignment = "top", border = "right,bottom", border_size = 6 }),
            column(label(text, 44), {
                horizontal_alignment = "left", vertical_alignment = "top", border = "bottom", border_size = 10,
            }),
        }
    end
    -- Keep the heading across both icon and text columns.
    return tags.grid {
        line(bold(_ "Inventory"), nil, 5),
        tags.row { column(tags.grid(rows)) },
    }
end

function inspect.show(unit, shop)
    local viewer = wesnoth.interface.get_viewing_side()
    if not aura_view.visible(unit, viewer) then return end
    local heading = bold(vformat(_ "Inspect Unit: $unit", { unit = wesnoth.unit_types[unit.type].name }))
    if unit.name and tostring(unit.name) ~= "" then heading = heading .. "\n" .. escape(unit.name) end
    local values = aura_view.values(unit, viewer)
    local body = { column(stats(unit, values, viewer), { vertical_alignment = "top" }) }
    if unit.variables.cp_hero then
        body[#body + 1] = column(inventory(unit, shop), {
            vertical_alignment = "top", border = "left", border_size = 20,
        })
    end
    gui.show_dialog {
        maximum_width = 730, maximum_height = 510,
        tags.tooltip { id = "tooltip_large" }, tags.helptip { id = "tooltip_large" },
        tags.grid {
            line(heading, 62, 12),
            tags.row { column(tags.scrollbar_panel {
                horizontal_scrollbar_mode = "never", vertical_scrollbar_mode = "initial_auto",
                tags.definition { tags.row(body) },
            }, { horizontal_grow = true, vertical_grow = true }) },
            tags.row { column(tags.button { id = "ok", label = _ "Close" }, {
                horizontal_alignment = "right", border = "top", border_size = 10,
            }) },
        },
    }
end

return inspect
