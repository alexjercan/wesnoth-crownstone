--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local core = wesnoth.textdomain("wesnoth")
local tags = wml.tag
local vformat = stringx.vformat
local root = "~add-ons/wesnoth-crownstone/lua/"
local aura_view = wesnoth.require(root .. "aura_view.lua")
local shop_status = wesnoth.require(root .. "shop_status.lua")
local effects = wesnoth.require(root .. "shop_effects.lua")
local combat = wesnoth.require(root .. "hero_combat.lua")
local progression = wesnoth.require(root .. "hero_progression.lua")
local inspect = {}

local damage_types = {
    { "blade", core "blade", "sword-human" }, { "pierce", core "pierce", "spear" },
    { "impact", core "impact", "club" }, { "fire", core "fire", "fireball" },
    { "cold", core "cold", "iceball" }, { "arcane", core "arcane", "lightbeam" },
}
-- A name, a representative hex, and its icon. The unit's live defense on the hex
-- includes its skills.
local terrains = {
    { _ "Flat", "Gg", "grass/green" }, { _ "Forest", "Gg^Fds", "forest/deciduous-summer-tile" },
    { _ "Hills", "Hh", "hills/regular" }, { _ "Mountains", "Mm", "mountains/basic-tile" },
    { _ "Village", "Gg^Vh", "village/human-tile" }, { _ "Castle", "Ch", "castle/castle-tile" },
    { _ "Shallow water", "Ww", "water/ford-tile" }, { _ "Sand", "Ds", "sand/desert" },
}
local IMPASSABLE = 99 -- The engine's move cost for a hex that a unit cannot enter.
-- Skill and item cards share this width. Three of them fit an 800 px window.
local CARD_WIDTH, CARDS_PER_ROW, CARD_CHARS, CARD_TEXT = 214, 3, 27, 99
local LEFT_CHARS = 36
local range_names = { melee = core "melee", ranged = core "ranged" }
local damage_names = {}
for _index, entry in ipairs(damage_types) do damage_names[entry[1]] = entry[2] end

local function escape(text)
    return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function capital(text) return (tostring(text):gsub("^%l", string.upper)) end
local function bold(text) return "<b>" .. escape(text) .. "</b>" end
local function tint(text, color) return '<span color="' .. color .. '">' .. escape(text) .. '</span>' end
local function delta(n, suffix)
    local text = string.format("%+d%s", n, suffix or "")
    if n == 0 then return "0" .. (suffix or "") end
    return tint(text, n > 0 and "#a4d49b" or "#ed9990")
end

local function col(widget, cfg)
    cfg = cfg or {}
    if not cfg.horizontal_grow then cfg.horizontal_alignment = cfg.horizontal_alignment or "left" end
    cfg[1] = widget
    return tags.column(cfg)
end

local function label(markup, width, tip)
    return tags.label { label = markup, use_markup = true, text_alignment = "left", tooltip = tip,
        wrap = width ~= nil, characters_per_line = width }
end

local function image(path, size)
    return tags.image { label = path .. "~SCALE(" .. size .. "," .. size .. ")" }
end

local function cell(markup, width, tip)
    return col(label(markup, width, tip), { vertical_alignment = "top", border = "right,bottom", border_size = 5 })
end

local function row(markup, width, tip)
    return tags.row { cell(markup, width, tip) }
end

local function section(title, rows)
    return tags.grid { row(bold(title)), tags.row { col(tags.grid(rows)) } }
end

local function block(widget)
    return tags.row { col(widget, { border = "bottom", border_size = 9 }) }
end

-- A row that keeps a grid at least this wide. WIDTH is a number or a formula.
local function strut(width)
    return tags.row { col(tags.spacer { width = width, height = 1 }) }
end

local function overview(unit, cfg)
    local rows = { row(bold(wesnoth.unit_types[unit.type].name), 35) }
    if unit.name and tostring(unit.name) ~= "" then rows[#rows + 1] = row(escape(unit.name), 35) end
    rows[#rows + 1] = row(escape(vformat(_ "Level $n", { n = unit.level })))
    local function overview_cell(text)
        return col(label(text), { border = "right,bottom", border_size = 8 })
    end
    local stats = {
        tags.row { overview_cell(escape(_ "HP")), overview_cell(unit.hitpoints .. " / " .. unit.max_hitpoints),
            overview_cell(escape(_ "Vision")), overview_cell(unit.vision) },
        tags.row { overview_cell(escape(_ "Movement")), overview_cell(unit.moves .. " / " .. unit.max_moves),
            overview_cell(escape(_ "Terrain defense")), overview_cell(unit:defense_on(unit.loc) .. "%") },
    }
    return tags.grid { tags.row {
        col(image((cfg.image or "misc/blank-hex.png") .. "~RC(magenta>" .. wesnoth.sides[unit.side].color .. ")", 64),
            { border = "right", border_size = 10 }),
        col(tags.grid(rows), { border = "right", border_size = 18 }), col(tags.grid(stats)),
    } }
end

-- Compare the engine's live weapon to the unit type's stock weapon. Crownstone
-- hero variations only change art. Do not construct units from a local UI call.
function inspect.weapons(unit, cfg)
    local base, rows = {}, {}
    for attack in wml.child_range(wesnoth.unit_types[unit.type].__cfg, "attack") do base[attack.name] = attack end
    for attack in wml.child_range(cfg, "attack") do
        local original = base[attack.name]
        local names, tips, ids, seen = {}, {}, {}, {}
        for _index, spec in ipairs(wml.get_child(attack, "specials") or {}) do
            local name, description = spec[2].name, spec[2].description
            if name and tostring(name) ~= "" and not seen[tostring(name)] then
                seen[tostring(name)] = true
                names[#names + 1], ids[#ids + 1] = tostring(name), tostring(spec[2].id)
                tips[#tips + 1] = tostring(name) .. (description and (": " .. tostring(description)) or "")
            end
        end
        rows[#rows + 1] = { attack = attack, names = names, tips = tips, ids = ids,
            damage_bonus = original and attack.damage - original.damage or 0,
            strikes_bonus = original and attack.number - original.number or 0 }
    end
    return rows
end

-- One line per attack bonus that works on every weapon of the unit.
local function attack_bonuses(a)
    local rows = {}
    local function add(text, fields, tip) rows[#rows + 1] = row(vformat(text, fields), LEFT_CHARS, tip) end
    if a.creep_damage > 0 then add(_ "$n damage per strike against creeps", { n = delta(a.creep_damage) }) end
    if a.crit > 0 then
        add(_ "$n critical hit chance", { n = delta(a.crit, "%") },
            vformat(_ "Works only against heroes and creeps. Items give $n percentage points. The forecast does not include critical hits.", { n = a.item_crit }))
    end
    if a.vampirism > 0 then
        add(_ "$n vampirism", { n = delta(a.vampirism, "%") }, _ "Only the highest vampirism applies. Works only against heroes and creeps.")
    end
    if a.harvest > 0 then add(_ "Harvest Cleave: $n%", { n = a.harvest }) end
    if a.pin then add(_ "Pin on each hit", {}, _ "Limits movement. See the item tooltip for timing.") end
    if a.daze then add(_ "Daze on each hit", {}, _ "See the item tooltip for eligible targets and timing.") end
    if a.creep_gold > 0 then add(_ "$n gold per creep kill", { n = delta(a.creep_gold) }) end
    return rows
end

-- The bonus lines describe these specials.
local BONUS_SPECIALS = { cp_shop_creep_damage = true, cp_item_crit = true, cp_shop_vampirism = true,
    cp_shop_harvest = true, cp_shop_pin = true, cp_shop_daze = true }

local function attacks(unit, weapons, a)
    local info = {}
    for _index, entry in ipairs(weapons) do
        local attack = entry.attack
        local tip
        if entry.damage_bonus ~= 0 or entry.strikes_bonus ~= 0 then
            tip = vformat(_ "$damage damage and $strikes strikes from equipment and learned skills.", {
                damage = delta(entry.damage_bonus), strikes = delta(entry.strikes_bonus) })
        end
        local lines = {
            row(bold(capital(attack.description or attack.name)) .. string.format("  %d x %d", attack.damage, attack.number), LEFT_CHARS, tip),
            row(escape(capital(damage_names[attack.type] or attack.type)) .. " / "
                .. escape(capital(range_names[attack.range] or attack.range)), LEFT_CHARS),
        }
        local names, tips = {}, {}
        for i, name in ipairs(entry.names) do
            if not (a and BONUS_SPECIALS[entry.ids[i]]) then names[#names + 1], tips[#tips + 1] = name, entry.tips[i] end
        end
        if #names > 0 then lines[#lines + 1] = row(escape(table.concat(names, ", ")), LEFT_CHARS, table.concat(tips, "\n")) end
        -- A hero has one weapon, so its bonuses go directly below it.
        for _index, bonus in ipairs(a and #info == 0 and attack_bonuses(a) or {}) do lines[#lines + 1] = bonus end
        info[#info + 1] = tags.row { col(tags.grid { tags.row {
            col(image(attack.icon or "attacks/blank-attack.png", 30), { vertical_alignment = "top", border = "right,bottom", border_size = 7 }),
            col(tags.grid(lines)),
        } }) }
    end
    local title = #info > 1 and _ "Attacks" or _ "Attack"
    if #info == 0 then return section(title, { row(escape(_ "No weapons")) }) end
    if unit.attacks_left ~= 1 then info[#info + 1] = row(escape(vformat(_ "Attacks left: $n", { n = unit.attacks_left }))) end
    return tags.grid { row(bold(title), nil, _ "Use the attack forecast for the effects of a specific target."),
        tags.row { col(tags.grid(info)) } }
end

-- RECOVERY is nil when the viewer must not see it.
local function recovery_section(a)
    local rows = {}
    local function add(text, n, tip) rows[#rows + 1] = row(vformat(text, { hp = bold(string.format("%+d HP", n)) }), LEFT_CHARS, tip) end
    if a.recovery and a.recovery > 0 then
        add(_ "$hp here", a.recovery, _ "Safe recovery, skills and items at this hex, before the maximum HP limit. Excludes healing from allies.")
    elseif a.recovery then
        rows[1] = row(escape(_ "None here."), LEFT_CHARS)
    end
    if a.item_recovery > 0 then add(_ "$hp each turn from items", a.item_recovery) end
    if a.ally_heal > 0 then
        add(_ "$hp to adjacent allies", a.ally_heal, a.cleanse
            and _ "Heals adjacent allied heroes and creeps at the start of its turn, and removes all negative effects."
            or _ "Heals adjacent allied heroes and creeps at the start of its turn.")
    end
    if #rows > 0 then return section(_ "Recovery", rows) end
end

local function value_cell(text, tip)
    return col(label(text, nil, tip), { horizontal_alignment = "center", border = "left,right,bottom", border_size = 5 })
end

local function kind_cell(path, name)
    return col(tags.grid { tags.row {
        col(image(path, 17), { border = "right,bottom", border_size = 5 }), cell(escape(name)),
    } })
end

function inspect.terrain_defense(unit)
    local result = {}
    for _index, entry in ipairs(terrains) do
        local name, code, icon = table.unpack(entry)
        result[#result + 1] = { name = name, icon = "terrain/" .. icon .. ".png",
            defense = unit:movement_on(code) < IMPASSABLE and unit:defense_on(code) or nil }
    end
    return result
end

local function terrain_table(unit)
    local rows = { tags.row { cell(bold(_ "Terrain")), value_cell(bold(_ "Defense")) } }
    for _index, entry in ipairs(inspect.terrain_defense(unit)) do
        rows[#rows + 1] = tags.row { kind_cell(entry.icon, entry.name), entry.defense and value_cell(entry.defense .. "%")
            or value_cell(tint("--", "#999999"), _ "This unit cannot enter this terrain.") }
    end
    return section(_ "Terrain defense", rows)
end

local function resistance_table(unit)
    local rows = { tags.row { cell(bold(_ "Damage type")), value_cell(bold(_ "Offense")), value_cell(bold(_ "Defense")) } }
    for _index, entry in ipairs(damage_types) do
        rows[#rows + 1] = tags.row { kind_cell("attacks/" .. entry[3] .. ".png", entry[2]),
            value_cell(delta(unit:resistance_against(entry[1], true), "%")),
            value_cell(delta(unit:resistance_against(entry[1], false), "%")) }
    end
    return section(_ "Combat resistances", rows)
end

function inspect.attributes(unit, recovery)
    local heal, cleanse = effects.ally_healing(unit)
    local damage_type = unit.attacks[1].type
    return {
        crit = combat.critical_chance(unit, damage_type), item_crit = effects.crit_chance(unit, damage_type),
        vampirism = effects.vampirism(unit, damage_type), recovery = recovery, item_recovery = effects.recovery(unit),
        ally_heal = heal, cleanse = cleanse, creep_damage = effects.creep_damage(unit), creep_gold = effects.creep_gold(unit),
        harvest = effects.harvest_cleave(unit),
        pin = effects.has_control(unit, "pin", damage_type), daze = effects.has_control(unit, "daze", damage_type),
    }
end

local function modifiers(unit, cfg, values, sources, viewer)
    local rows, shown = {}, {}
    local major, other = shop_status.read(unit, viewer, true)
    for _index, group in ipairs { major, other } do
        for _index, entry in ipairs(group) do rows[#rows + 1] = row(escape(entry.text), LEFT_CHARS) end
    end
    local vars = unit.variables
    local function active(text, fields)
        rows[#rows + 1] = row(escape(fields and vformat(text, fields) or text), LEFT_CHARS)
    end
    if unit.status.poisoned then active(_ "Poisoned") end
    if unit.status.petrified then active(_ "Petrified") end
    if unit.status.slowed and not vars.cp_shop_slow_turn then active(_ "Slowed") end
    if vars.cp_temporary_hp then active(_ "Temporary HP: $n left.", { n = vars.cp_temporary_hp }) end
    if vars.cp_frozen_crossing then
        active(_ "Frozen Crossing: -$n movement until the end of its next turn.", { n = vars.cp_frozen_crossing })
    end
    if vars.cp_searing_heat then
        active(_ "Searing Heat: -$n% arcane, fire and cold resistance until the end of its next turn.", { n = vars.cp_searing_heat })
    end
    if vars.cp_cold_snap then
        active(_ "Cold Snap: Hits by the Frostcaller's allies deal $n% extra cold damage to this unit.", { n = vars.cp_cold_snap })
    end
    if vars.cp_burn_turns and vars.cp_burn_turns > 0 then
        active(_ "Ember Brand: $hp fire damage at the start of its turn. Turns left: $n.", { hp = combat.brand_tick(unit), n = vars.cp_burn_turns })
    end
    if vars.cp_guiding_side and not wesnoth.sides.is_enemy(viewer, vars.cp_guiding_side) then
        active(_ "Guiding Light: Other allied heroes gain +$n% hit chance per strike against this unit.", { n = vars.cp_guiding_bonus or 0 })
    end
    local notes = aura_view.notes(unit, values)
    for i, text in ipairs(notes) do notes[i] = tostring(text) end
    notes = table.concat(notes, "\n")
    local lines, origins = aura_view.lines(unit, values, sources)
    for i, text in ipairs(lines) do
        local name, effect = tostring(text):match("^([^:]+):%s*(.*)$")
        shown[name or ""] = true
        rows[#rows + 1] = row(name and (bold(name) .. ": " .. escape(effect)) or escape(text), LEFT_CHARS, notes)
        local source = wesnoth.units.get(origins[i] or "")
        if aura_view.visible(source, viewer) then
            local name = tostring(source.name or "")
            if name == "" then name = wesnoth.unit_types[source.type].name end
            rows[#rows + 1] = row(escape(vformat(_ "Source: $name", { name = name })), LEFT_CHARS)
        end
    end
    -- The unit's own abilities. The engine hides the ones without a name.
    for _index, ability in ipairs(wml.get_child(cfg, "abilities") or {}) do
        local name = tostring(ability[2].name or "")
        if name ~= "" and not shown[name] then
            shown[name] = true
            rows[#rows + 1] = row(bold(name), LEFT_CHARS, ability[2].description)
        end
    end
    if #rows == 0 then rows[1] = row(escape(_ "None from visible sources."), LEFT_CHARS) end
    return section(_ "Active effects", rows)
end

local function summary(text, max_chars)
    if not text then return nil end
    text = tostring(text):gsub("%s+", " ")
    local last = utf8.offset(text, max_chars - 2)
    if not last then return text end
    if not utf8.offset(text, max_chars + 1) then return text end
    local prefix = text:sub(1, last - 1)
    local words = prefix:match("^(.*)%s+%S*$")
    return (words and #words >= #prefix / 2 and words or prefix):gsub("[%s.,;]+$", "") .. "..."
end

local function card(icon, name, effect, tip, group)
    local title = icon and tags.grid { tags.row {
        col(image(icon, 22), { border = "right", border_size = 5 }), cell(name, CARD_CHARS - 4, tip),
    } } or tags.grid { row(name, CARD_CHARS, tip) }
    local rows = { strut(CARD_WIDTH), tags.row { col(title, { vertical_alignment = "top", border = "top,left,right", border_size = 5 }) } }
    local detail = effect and '<span size="small">' .. escape(summary(effect, CARD_TEXT)) .. '</span>' or ""
    rows[#rows + 1] = tags.row { grow_factor = 1, col(label(detail, CARD_CHARS, tip),
        { vertical_alignment = "top", border = "bottom,left,right", border_size = 5 }) }
    return col(tags.panel { linked_group = group, definition = "box_display_no_blur_no_border", tags.grid(rows) },
        { vertical_grow = true, border = "right,bottom", border_size = 5 })
end

-- Rows of equal cards from the left. Each row of a GUI2 grid needs the same columns.
local function card_section(title, cells)
    local rows = {}
    for first = 1, #cells, CARDS_PER_ROW do
        local columns = {}
        for i = 0, CARDS_PER_ROW - 1 do
            columns[#columns + 1] = cells[first + i] or col(tags.spacer { width = 1, height = 1 })
        end
        rows[#rows + 1] = tags.row(columns)
    end
    return section(title, rows)
end

local function learned(unit)
    local hero = progression.catalog[unit.type]
    local cells = {}
    for _index, branch in ipairs(hero and hero.branches or {}) do
        local n = progression.rank(unit, branch.id)
        if n > 0 then
            local desc = branch.ranks[n] and branch.ranks[n].description
            local name = vformat(_ "$skill $rank", { skill = branch.title, rank = n })
            cells[#cells + 1] = card(branch.icon or "attacks/blank-attack.png", bold(name), desc, desc, "skill_card")
        end
    end
    if #cells == 0 then return section(_ "Learned skills", { row(escape(_ "No skills learned yet.")) }) end
    return card_section(_ "Learned skills", cells)
end

local function inventory(unit, shop)
    local slots, cells = shop.inventory(unit), {}
    for i = 1, shop.capacity do
        local item = shop.item(slots[i])
        local description = item and item.effect_text
        local tip = description or _ "Empty slot"
        if item and item.duplicate_note then tip = tip .. "\n" .. item.duplicate_note end
        cells[i] = card(item and item.image, item and bold(item.name) or tint(_ "Empty slot", "#999999"),
            description, tip, "inventory_slot")
    end
    return card_section(_ "Inventory", cells)
end

function inspect.show(unit, shop, recovery)
    local viewer = wesnoth.interface.get_viewing_side()
    if not aura_view.visible(unit, viewer) then return end
    local cfg = unit.__cfg
    local values, sources = aura_view.values(unit, viewer)
    local hero = unit.variables.cp_hero
    local a = hero and inspect.attributes(unit, recovery) or nil
    -- The columns share the dialog width, and shrink with a small window.
    local function column(share, ...)
        local rows = { strut(string.format("(min(970, screen_width - 84) * %d / 100)", share)) }
        for _index, widget in ipairs { ... } do rows[#rows + 1] = block(widget) end
        return col(tags.grid(rows), { vertical_alignment = "top" })
    end
    local left = { attacks(unit, inspect.weapons(unit, cfg), a) }
    left[#left + 1] = a and recovery_section(a)
    left[#left + 1] = modifiers(unit, cfg, values, sources, viewer)
    local body = { block(overview(unit, cfg)), block(tags.grid { tags.row {
        column(38, table.unpack(left)), column(29, terrain_table(unit)),
        column(32, resistance_table(aura_view.resistance_unit(unit, values))),
    } }) }
    if hero then
        body[#body + 1] = tags.row { col(learned(unit), { horizontal_grow = true, border = "bottom", border_size = 9 }) }
        body[#body + 1] = tags.row { col(inventory(unit, shop), { horizontal_grow = true }) }
    end
    gui.show_dialog {
        maximum_width = "(min(1000, screen_width - 24))", maximum_height = "(screen_height - 24)",
        tags.linked_group { id = "skill_card", fixed_width = true, fixed_height = true },
        tags.linked_group { id = "inventory_slot", fixed_width = true, fixed_height = true },
        tags.tooltip { id = "tooltip_large" }, tags.helptip { id = "tooltip_large" },
        tags.grid {
            row(bold(_ "Inspect Unit")),
            tags.row { col(tags.spacer { width = "(min(970, screen_width - 54))", height = 1 }) },
            tags.row { col(tags.scrollbar_panel {
                horizontal_scrollbar_mode = "never", vertical_scrollbar_mode = "initial_auto",
                tags.definition(body),
            }, { horizontal_grow = true, vertical_grow = true }) },
            tags.row { col(tags.button { id = "ok", label = _ "Close" }, {
                horizontal_alignment = "right", border = "top", border_size = 8,
            }) },
        },
    }
end

return inspect
