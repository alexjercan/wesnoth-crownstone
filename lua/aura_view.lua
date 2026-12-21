--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local root = "~add-ons/wesnoth-crownstone/lua/"
local traits = wesnoth.require(root .. "hero_traits.lua")
local auras = wesnoth.require(root .. "combat_auras.lua")
local tags = wml.tag
local vformat = stringx.vformat
local view = {}

function view.terrain_visible(viewer, x, y)
    local sides = wesnoth.sides
    return viewer and sides[viewer] and wesnoth.current.map:on_board(x, y)
        and not sides.is_shrouded(viewer, x, y) and not sides.is_fogged(viewer, x, y)
end

function view.visible(unit, viewer)
    return unit and not unit.hidden and unit.hitpoints > 0 and view.terrain_visible(viewer, unit.x, unit.y)
        and unit:matches { tags.filter_vision { side = viewer, visible = true } }
end

function view.values(unit, viewer)
    if not view.visible(unit, viewer) then return nil end
    if not (unit.variables.cp_hero or unit.variables.cp_lane) then return nil end
    return traits.auras(unit, function(source) return view.visible(source, viewer) end)
end

-- Use native resistance stacking, caps, and personal abilities. WFL ability
-- formulas read their teacher from the map, so snapshot vars on an off-map
-- clone would not work. Replace only the clone's Crownstone aura ability adds.
function view.resistance_unit(unit, values)
    for object in wml.child_range(wml.get_child(unit.__cfg, "modifications") or {}, "object") do
        if object.id == auras.OBJECT then
            local copy = wesnoth.units.clone(unit)
            copy:remove_modifications { id = auras.OBJECT }
            local safe = { id = "cp_inspect_resistance" }
            local adds = values and {
                cp_rework_physical = values.formation + values.guard + values.rime,
                cp_rework_magical = values.formation + values.beacon - (unit.variables.cp_searing_heat or 0),
            } or {}
            for effect in wml.child_range(object, "effect") do
                if effect.apply_to == "new_ability" then
                    local abilities = wml.get_child(effect, "abilities")
                    for ability in wml.child_range(abilities, "resistance") do
                        ability.add = adds[ability.id] or 0
                    end
                    safe[#safe + 1] = tags.effect(effect)
                end
            end
            copy:add_modification("object", safe)
            return copy
        end
    end
    return unit
end

local LINES = {
    { "leadership", _ "Leadership: +$n% weapon damage per strike." },
    { "fortune", _ "Good Fortune: +$n% hit chance per strike." },
    { "dread", _ "Winter Dread: -$n% weapon damage per strike." },
    { "blind", _ "Blinding Light: -$n% hit chance per strike." },
    { "guard", _ "Guard Aura: +$n% blade, pierce and impact resistance." },
    { "rime", _ "Rime Armor: +$n% blade, pierce and impact resistance." },
    { "formation", _ "Formation: +$n% resistance to all damage." },
    { "beacon", _ "Beacon: +$n% fire, cold and arcane resistance." },
    { "intercept", _ "Intercept: The Vanguard takes $n% of the damage when an enemy hero attacks this hero." },
}

-- Return the texts, the source IDs, and the aura field of each line.
function view.lines(unit, values, sources)
    local lines, origins, fields = {}, {}, {}
    for _, entry in ipairs(values and LINES or {}) do
        local field, value = entry[1], values[entry[1]]
        if value > 0 and (field ~= "intercept" or unit.variables.cp_hero) then
            lines[#lines + 1] = vformat(entry[2], { n = value })
            fields[#lines] = field
            origins[#lines] = sources and sources[field]
        end
    end
    return lines, origins, fields
end

function view.notes(unit, values)
    local notes = { _ "Visible sources only. Values apply at this hex. Use the combat forecast for a matchup." }
    if not values then return notes end
    notes[#notes + 1] = _ "The strongest source of each effect applies."
    if values.fortune > 0 then notes[#notes + 1] = _ "Good Fortune cannot raise hit chance above 90%." end
    if values.blind > 0 then notes[#notes + 1] = _ "Blinding Light cannot lower hit chance below 20%." end
    return notes
end

return view
