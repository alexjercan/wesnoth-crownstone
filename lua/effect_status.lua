--! #textdomain wesnoth-crownstone-pass

-- Icons for the effects that heroes put on a unit: auras, control, and marks.
-- Health effects are in health_status.lua. Items have their own row.
local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local root = "~add-ons/wesnoth-crownstone/lua/"
local aura_view = wesnoth.require(root .. "aura_view.lua")
local shop_status = wesnoth.require(root .. "shop_status.lua")
local tags = wml.tag
local vformat = stringx.vformat
local status = {}

local PER_ROW, SIZE = 3, 14
local LONG_VALUE = 5 -- A longer HP or XP value, such as 98/100, covers the first place in its row.
local HELPS, HARMS = "60,170,70", "205,50,45"

-- An aura field for retaliation shares the icon of its attack field.
local AURAS = {
    leadership = { "icons/helmet_crested.png" },
    fortune = { "icons/ring_gold.png" },
    guard = { "icons/shield_steel.png" },
    resistance = { "icons/shield_steel.png" },
    formation = { "icons/shield_tower.png" },
    beacon = { "attacks/sword-holy.png" },
    rime = { "icons/breastplate.png~CS(-20,10,70)" },
    intercept = { "attacks/heater-shield.png" },
    frost_ward = { "icons/silver_buckler.png~CS(-20,10,70)" },
    sanctuary = { "icons/silver_buckler.png" },
    dread = { "attacks/iceball.png", true },
    blind = { "attacks/lightbeam.png", true },
}

local function framed(image, harmful)
    local inner = SIZE - 2
    local base = "attacks/blank-attack.png~SCALE(%d,%d)~BLEND(%s,1.0)"
    return string.format(base, SIZE, SIZE, harmful and HARMS or HELPS)
        .. "~BLIT(" .. string.format(base, inner, inner, "0,0,0") .. ",1,1)"
        .. string.format("~BLIT(%s~SCALE(%d,%d),1,1)", image, inner, inner)
end

-- Use the text before the first colon as the title.
local function format(text)
    text = tostring(text)
    local name, effect = text:match("^([^:\n]+):%s*(.*)$")
    return name and ("<b>" .. name .. "</b>\n" .. effect) or text
end

-- Return { image, harmful, tooltip } entries. Harmful effects come first.
function status.read(unit, viewer)
    local entries = {}
    if not aura_view.visible(unit, viewer) then return entries end
    local vars = unit.variables
    if not (vars.cp_hero or vars.cp_lane) then return entries end
    local function add(image, harmful, text)
        entries[#entries + 1] = { image = image, harmful = harmful, tooltip = format(text) }
    end
    for _index, entry in ipairs((shop_status.read(unit, viewer, true))) do
        add(entry.image, true, entry.text)
    end
    if unit.status.slowed and not vars.cp_shop_slow_turn then
        add("misc/slowed.png", true, _ "Slowed: Movement and weapon damage are halved.")
    end
    if unit.status.poisoned then add("misc/poisoned.png", true, _ "Poisoned: No safe recovery.") end
    if vars.cp_frozen_crossing then
        add("attacks/staff-necromantic.png", true,
            vformat(_ "Frozen Crossing: Up to $n fewer movement points.", { n = vars.cp_frozen_crossing }))
    end
    local cold = 0
    for mark in wml.child_range(vars.cp_cold_snap or {}, "mark") do cold = math.max(cold, mark.damage) end
    if cold > 0 then
        add("attacks/lightning.png", true, vformat(
            _ "Cold Snap: Hits by the Frostcaller's allies deal +$n cold damage to this unit. Cold resistance changes this damage.", { n = cold }))
    end
    if vars.cp_guiding_side and not wesnoth.sides.is_enemy(viewer, vars.cp_guiding_side) then
        add("attacks/faerie-fire.png", true, vformat(
            _ "Guiding Light: The next strike by another allied hero gains +$n% hit chance and spends the mark, hit or miss.",
            { n = vars.cp_guiding_bonus or 0 }))
    end
    local values, sources = aura_view.values(unit, viewer)
    local lines, origins, fields = aura_view.lines(unit, values, sources)
    local shared, helpful = {}, {}
    for i, text in ipairs(lines) do
        local image, harmful = table.unpack(AURAS[fields[i]])
        local tooltip = format(tostring(text):gsub(" pp", "%%"))
        local source = wesnoth.units.get(origins[i][1] or origins[i][2] or "")
        if source and aura_view.visible(source, viewer) then
            tooltip = tooltip .. "\n" .. tostring(vformat(_ "Source: $name", { name = wesnoth.unit_types[source.type].name }))
        end
        local group = shared[image]
        if group then
            group.tooltip = group.tooltip .. "\n" .. tooltip
        else
            group = { image = image, harmful = harmful, tooltip = tooltip }
            shared[image] = group
            local list = harmful and entries or helpful
            list[#list + 1] = group
        end
    end
    for _index, entry in ipairs(helpful) do entries[#entries + 1] = entry end
    return entries
end

-- Report elements for two rows, aligned to the right. The first is next to the
-- HP value and the second is next to the XP value.
function status.elements(unit, viewer)
    local entries, result = status.read(unit, viewer), {}
    local rows, limit = {}, 0
    for i, value in ipairs { unit.hitpoints .. "/" .. unit.max_hitpoints, unit.experience .. "/" .. unit.max_experience } do
        rows[i] = #value > LONG_VALUE and PER_ROW - 1 or PER_ROW
        limit = limit + rows[i]
    end
    local icons = {}
    for i = 1, math.min(#entries, #entries > limit and limit - 1 or limit) do
        icons[i] = { image = framed(entries[i].image, entries[i].harmful), tooltip = entries[i].tooltip }
    end
    if #entries > limit then
        local rest = {}
        for i = limit, #entries do rest[#rest + 1] = entries[i].tooltip end
        icons[limit] = { image = "misc/icon-ellipsis.png~SCALE(" .. SIZE .. "," .. SIZE .. ")", tooltip = table.concat(rest, "\n\n") }
    end
    local first = 1
    for _index, places in ipairs(rows) do
        local last = math.min(first + places - 1, #icons)
        if last < first then break end
        -- A report starts a new line only after text that ends with a line break.
        if first > 1 then result[#result + 1] = tags.element { text = " \n" } end
        local empty = PER_ROW - (last - first + 1)
        if empty > 0 then
            result[#result + 1] = tags.element { image = string.format("misc/blank-hex.png~SCALE(%d,%d)", SIZE * empty, SIZE) }
        end
        for i = first, last do result[#result + 1] = tags.element(icons[i]) end
        first = last + 1
    end
    return result
end

return status
