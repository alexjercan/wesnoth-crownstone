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
local range_names = { melee = core "melee", ranged = core "ranged" }
local damage_names = {}
for _index, entry in ipairs(damage_types) do damage_names[entry[1]] = entry[2] end

local function escape(text)
    return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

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

local function stat(rows, name, value, tip)
    rows[#rows + 1] = tags.row { cell(escape(name), nil, tip), cell(value, nil, tip) }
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
    -- Draft-time bow and lance swaps are part of the untrained rework weapon.
    for object in wml.child_range(wml.get_child(cfg, "modifications") or {}, "object") do
        if object.id == "cp_rework_bow" or object.id == "cp_rework_lance" then
            for effect in wml.child_range(object, "effect") do
                for name, attack in pairs(base) do
                    if not effect.name or effect.name == name then attack.damage = effect.set_damage or attack.damage end
                end
            end
        end
    end
    for attack in wml.child_range(cfg, "attack") do
        local original = base[attack.name]
        local names, tips, seen = {}, {}, {}
        for _index, spec in ipairs(wml.get_child(attack, "specials") or {}) do
            local name, description = spec[2].name, spec[2].description
            if name and tostring(name) ~= "" and not seen[tostring(name)] then
                seen[tostring(name)] = true
                names[#names + 1] = tostring(name)
                tips[#tips + 1] = tostring(name) .. (description and (": " .. tostring(description)) or "")
            end
        end
        rows[#rows + 1] = { attack = attack, names = names, tips = tips,
            damage_bonus = original and attack.damage - original.damage or 0,
            strikes_bonus = original and attack.number - original.number or 0 }
    end
    return rows
end

local function attacks(unit, weapons)
    local rows = {}
    for _index, entry in ipairs(weapons) do
        local a = entry.attack
        local damage = string.format("%d x %d", a.damage, a.number)
        local details = escape(damage_names[a.type] or a.type) .. " / " .. escape(range_names[a.range] or a.range)
        local name = tostring(a.description or a.name)
        local weapon_rows = { row(bold(name) .. "  " .. escape(damage), 28), row(details, 28) }
        if entry.damage_bonus ~= 0 or entry.strikes_bonus ~= 0 then
            weapon_rows[#weapon_rows + 1] = row(vformat(_ "$damage damage / $strikes strikes", {
                damage = delta(entry.damage_bonus), strikes = delta(entry.strikes_bonus),
            }), 29, _ "Difference from the weapon before equipment and learned upgrades.")
        end
        if #entry.names > 0 then
            weapon_rows[#weapon_rows + 1] = row(escape(table.concat(entry.names, ", ")), 28, table.concat(entry.tips, "\n"))
        end
        rows[#rows + 1] = tags.row {
            col(image(a.icon or "attacks/blank-attack.png", 30), { border = "right,bottom", border_size = 7 }),
            col(tags.grid(weapon_rows), { border = "bottom", border_size = 5 }),
        }
    end
    local title = _ "Attacks"
    if #rows == 0 then return section(title, { row(escape(_ "No weapons")) }) end
    local info = {}
    if unit.attacks_left ~= 1 then info[#info + 1] = row(escape(vformat(_ "Attacks left: $n", { n = unit.attacks_left }))) end
    info[#info + 1] = tags.row { col(tags.grid(rows)) }
    info[#info + 1] = row(escape(_ "Matchup effects: see forecast."), 33)
    return section(title, info)
end

local function resistance_table(unit)
    local function resistance_cell(text)
        return col(label(text), { horizontal_alignment = "center", border = "left,right,bottom", border_size = 5 })
    end
    local rows = { tags.row { cell(bold(_ "Damage type")), resistance_cell(bold(_ "Offense")), resistance_cell(bold(_ "Defense")) } }
    for _index, entry in ipairs(damage_types) do
        local kind = tags.grid { tags.row {
            col(image("attacks/" .. entry[3] .. ".png", 17), { border = "right", border_size = 5 }), cell(escape(entry[2])),
        } }
        rows[#rows + 1] = tags.row { col(kind), resistance_cell(delta(unit:resistance_against(entry[1], true), "%")),
            resistance_cell(delta(unit:resistance_against(entry[1], false), "%")) }
    end
    return section(_ "Combat resistances", rows)
end

function inspect.attributes(unit, recovery)
    local heal, cleanse = effects.ally_healing(unit)
    return {
        crit_attack = combat.critical_chance(unit, true), crit_defense = combat.critical_chance(unit, false),
        item_crit = effects.crit_chance(unit), vampirism = effects.vampirism(unit), recovery = recovery, safe_heal = effects.recovery(unit),
        turn_heal = effects.turn_recovery(unit), ally_heal = heal, cleanse = cleanse,
        kill_moves = effects.kill_moves(unit), pin = effects.has_control(unit, "pin"), daze = effects.has_control(unit, "daze"),
    }
end

local function attributes(unit, recovery)
    local a, rows = inspect.attributes(unit, recovery), {}
    if a.crit_attack > 0 or a.crit_defense > 0 then
        local crit = a.crit_attack .. "%"
        if a.crit_attack ~= a.crit_defense then crit = crit .. " / " .. a.crit_defense .. "%" end
        local tip = vformat(_ "Attack / retaliation when different. Equipment contributes $n percentage points before the cap. Random rolls are not in the forecast.", { n = a.item_crit })
        stat(rows, _ "Critical chance", crit, tip)
    end
    if a.vampirism > 0 then
        stat(rows, _ "Lifesteal", a.vampirism .. "%", _ "Only the strongest item lifesteal applies. Works against drainable heroes and creeps.")
    end
    if a.recovery and a.recovery > 0 then
        stat(rows, _ "Self recovery here", a.recovery .. " HP", _ "Current passive and item recovery at this hex, before missing-HP limits. Excludes healing received from allies.")
    end
    if a.safe_heal > 0 then stat(rows, _ "Safe recovery bonus", delta(a.safe_heal) .. " HP", _ "Applies while passive recovery is active.") end
    if a.turn_heal > 0 then stat(rows, _ "Recovery each turn", delta(a.turn_heal) .. " HP") end
    if a.ally_heal > 0 then
        stat(rows, _ "Item healing to allies", delta(a.ally_heal) .. " HP", a.cleanse
            and _ "Heals adjacent allied heroes and creeps at the start of their turn, and cleanses them of all negative effects."
            or _ "Heals adjacent allied heroes and creeps at the start of their turn.")
    end
    for _index, target in ipairs { { "enemy_hero", _ "Initiation vs. heroes" }, { "enemy_creep", _ "Initiation vs. creeps" },
        { "default", _ "Initiation vs. structures" } } do
        local damage = effects.initiated_damage(unit, target[1])
        if damage ~= 0 then stat(rows, target[2], delta(damage), _ "Item damage per strike when initiating. Included in the matchup forecast.") end
    end
    if a.kill_moves > 0 then stat(rows, _ "Item move budget on kill", tostring(a.kill_moves)) end
    if a.pin then stat(rows, _ "Pin on attack", escape(_ "First hit"), _ "Limits movement. See the item tooltip for immunity and timing.") end
    if a.daze then stat(rows, _ "Daze on attack", escape(_ "First hit"), _ "See the item tooltip for eligible targets and timing.") end
    if #rows > 0 then return section(_ "Combat attributes", rows) end
end

local function modifiers(unit, values, sources, viewer)
    local rows = {}
    local major, other = shop_status.read(unit, viewer, true)
    for _index, group in ipairs { major, other } do
        for _index, entry in ipairs(group) do rows[#rows + 1] = row(escape(entry.text), 33) end
    end
    local vars = unit.variables
    local function active(text, fields)
        rows[#rows + 1] = row(escape(fields and vformat(text, fields) or text), 33)
    end
    if unit.status.poisoned then active(_ "Poisoned") end
    if unit.status.petrified then active(_ "Petrified") end
    if unit.status.slowed and not vars.cp_shop_slow_turn then active(_ "Slowed") end
    if vars.cp_temporary_hp then active(_ "Temporary HP: $n left.", { n = vars.cp_temporary_hp }) end
    if vars.cp_frozen_crossing then
        active(_ "Frozen Crossing: Up to $n fewer movement points.", { n = vars.cp_frozen_crossing })
    end
    local cold = 0
    for mark in wml.child_range(vars.cp_cold_snap or {}, "mark") do cold = math.max(cold, mark.damage) end
    if cold > 0 then active(_ "Cold Snap: Hits by the Frostcaller's allies deal +$n cold damage to this unit.", { n = cold }) end
    if vars.cp_burn_turns and vars.cp_burn_turns > 0 then
        active(_ "Burning: $n ticks left.", { n = vars.cp_burn_turns })
    end
    if vars.cp_guiding_side and not wesnoth.sides.is_enemy(viewer, vars.cp_guiding_side) then
        active(_ "Guiding Light: The next strike by another allied hero uses the accuracy bonus and spends the mark, hit or miss.")
    end
    -- Readiness depends on concealed enemies too. Give the rule, not the state.
    if unit.side == viewer and vars.cp_hero_rework and unit.type == "CP_Hero_Javelineer"
        and progression.rank(unit, "pinpoint_throw") > 0 then
        active(_ "Pinpoint Throw: If no enemy is adjacent at turn start, the first throw when you attack gains accuracy.")
    end
    local notes = aura_view.notes(unit, values)
    for i, text in ipairs(notes) do notes[i] = tostring(text) end
    notes = table.concat(notes, "\n")
    local lines, origins = aura_view.lines(unit, values, sources)
    for i, text in ipairs(lines) do
        local name, effect = tostring(text):match("^([^:]+):%s*(.*)$")
        rows[#rows + 1] = row(name and (bold(name) .. ": " .. escape(effect)) or escape(text), 33, notes)
        local names, seen = {}, {}
        for _index, id in pairs(origins[i] or {}) do
            local source = wesnoth.units.get(id)
            if aura_view.visible(source, viewer) and not seen[id] then
                seen[id] = true
                local individual = tostring(source.name or "")
                names[#names + 1] = individual ~= "" and individual or tostring(wesnoth.unit_types[source.type].name)
            end
        end
        if #names > 0 then rows[#rows + 1] = row(escape(vformat(_ "Source: $name", { name = table.concat(names, ", ") })), 33) end
    end
    if #rows == 0 then rows[1] = row(escape(_ "None from visible sources."), 33) end
    return section(_ "Active modifiers", rows)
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

local function card(icon, name, effect, tip, group, width, limit)
    local contents = tags.grid { tags.row {
        col(image(icon, 22), { border = "right", border_size = 5 }), cell(name, width - 4, tip),
    } }
    local rows = { tags.row { col(contents, { vertical_alignment = "top", border = "top,left,right", border_size = 5 }) } }
    if effect then
        local detail = '<span size="small">' .. escape(summary(effect, limit)) .. '</span>'
        rows[#rows + 1] = tags.row { grow_factor = 1, col(label(detail, width, tip),
            { vertical_alignment = "top", border = "bottom,left,right", border_size = 5 }) }
    end
    return col(tags.panel { linked_group = group, definition = "box_display_no_blur_no_border", tags.grid(rows) },
        { grow_factor = 1, horizontal_grow = true, vertical_grow = true, border = "right", border_size = 5 })
end

local function card_section(title, cells)
    return tags.grid { row(bold(title)), tags.row { col(tags.grid { tags.row(cells) }, { horizontal_grow = true }) } }
end

local function learned(unit)
    local catalog = unit.variables.cp_hero_rework and progression.rework_catalog or progression.catalog
    local hero = catalog[unit.type]
    local cells = {}
    for _index, branch in ipairs(hero and hero.branches or {}) do
        local n = progression.rank(unit, branch.id)
        if n > 0 then
            local desc = branch.ranks[n] and branch.ranks[n].description
            local name = vformat(_ "$skill $rank", { skill = branch.title, rank = n })
            cells[#cells + 1] = card(branch.icon or "attacks/blank-attack.png", bold(name), desc, desc, nil, 15, 52)
        end
    end
    if #cells == 0 then return section(_ "Learned skills", { row(escape(_ "No skills learned yet.")) }) end
    return card_section(_ "Learned skills", cells)
end

local function inventory(unit, shop)
    local slots, cells = shop.inventory(unit), {}
    for i = 1, shop.capacity do
        local item = shop.item(slots[i])
        local description = item and item.effect_text:gsub(" pp", "%%") or nil
        local tip = description or _ "Empty slot"
        if item and not item.stack_duplicates then tip = tip .. "\n" .. tostring(_ "Bonuses from duplicate copies do not stack.") end
        cells[i] = card(item and item.image or "misc/blank-hex.png", item and bold(item.name) or tint("--", "#999999"),
            description, tip, "inventory_slot", 28, 99)
    end
    return card_section(_ "Inventory", cells)
end

function inspect.show(unit, shop, recovery)
    local viewer = wesnoth.interface.get_viewing_side()
    if not aura_view.visible(unit, viewer) then return end
    local cfg = unit.__cfg
    local values, sources = aura_view.values(unit, viewer)
    local hero = unit.variables.cp_hero
    local active = { block(modifiers(unit, values, sources, viewer)) }
    local combat_attributes = hero and attributes(unit, recovery)
    if combat_attributes then table.insert(active, 1, block(combat_attributes)) end
    local body = { block(overview(unit, cfg)), block(tags.grid { tags.row {
        col(attacks(unit, inspect.weapons(unit, cfg)), { vertical_alignment = "top", border = "right", border_size = 12 }),
        col(tags.grid(active), { vertical_alignment = "top", border = "right", border_size = 12 }),
        col(resistance_table(aura_view.resistance_unit(unit, values)), { vertical_alignment = "top" }),
    } }) }
    if hero then
        body[#body + 1] = tags.row { col(learned(unit), { horizontal_grow = true, border = "bottom", border_size = 9 }) }
        body[#body + 1] = tags.row { col(inventory(unit, shop), { horizontal_grow = true }) }
    end
    gui.show_dialog {
        maximum_width = "(min(850, screen_width - 24))", maximum_height = "(screen_height - 24)",
        tags.linked_group { id = "inventory_slot", fixed_width = true, fixed_height = true },
        tags.tooltip { id = "tooltip_large" }, tags.helptip { id = "tooltip_large" },
        tags.grid {
            row(bold(_ "Inspect Unit")),
            tags.row { col(tags.spacer { width = "(min(820, screen_width - 54))", height = 1 }) },
            tags.row { col(tags.scrollbar_panel {
                horizontal_scrollbar_mode = "initial_auto", vertical_scrollbar_mode = "initial_auto",
                tags.definition(body),
            }, { horizontal_grow = true, vertical_grow = true }) },
            tags.row { col(tags.button { id = "ok", label = _ "Close" }, {
                horizontal_alignment = "right", border = "top", border_size = 8,
            }) },
        },
    }
end

return inspect
