--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local root = "~add-ons/wesnoth-crownstone/lua/"
local traits = wesnoth.require(root .. "hero_traits.lua")
local auras = wesnoth.require(root .. "combat_auras.lua")
local tags = wml.tag
local vformat = stringx.vformat
local view = { title = _ "Active combat aura modifiers" }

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
                cp_aura_resistance = values.resistance,
                cp_rework_physical = values.guard + values.rime,
                cp_rework_formation = values.formation,
                cp_rework_beacon = values.beacon,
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

function view.lines(unit, values, sources)
    local lines, origins = {}, {}
    if not values then return lines, origins end
    local active = false
    for _, value in pairs(values) do
        if value > 0 then active = true; break end
    end
    if not active then return lines, origins end
    local function add(field, text, alternate)
        if values[field] <= 0 then return end
        lines[#lines + 1] = vformat(text, { n = values[field] })
        if sources then origins[#lines] = { sources[field], alternate and sources[alternate] } end
    end
    local function roles(attack, retaliation, both, on_attack, on_retaliation)
        if values[attack] == values[retaliation] then add(attack, both, retaliation)
        else
            add(attack, on_attack)
            add(retaliation, on_retaliation)
        end
    end
    if auras.has_object(unit) then
        roles("leadership", "defense_leadership",
            _ "Leadership: +$n% weapon damage on attack and retaliation.",
            _ "Leadership: +$n% weapon damage on attack.",
            _ "Leadership: +$n% weapon damage on retaliation.")
        roles("fortune", "defense_fortune",
            _ "Good Fortune: +$n pp hit chance on attack and retaliation.",
            _ "Good Fortune: +$n pp hit chance on attack.",
            _ "Good Fortune: +$n pp hit chance on retaliation.")
        roles("dread", "defense_dread",
            _ "Winter Dread: -$n% weapon damage on attack and retaliation.",
            _ "Winter Dread: -$n% weapon damage on attack.",
            _ "Winter Dread: -$n% weapon damage on retaliation.")
        roles("blind", "defense_blind",
            _ "Blinding Light: -$n pp hit chance on attack and retaliation.",
            _ "Blinding Light: -$n pp hit chance on attack.",
            _ "Blinding Light: -$n pp hit chance on retaliation.")
        add("resistance", _ "Legacy Formation or Guard: +$n pp resistance to all damage on attack and defense.")
        add("guard", _ "Guard Aura: +$n pp blade, pierce, and impact resistance on attack and defense.")
        add("rime", _ "Rime Armor: +$n pp blade, pierce, and impact resistance on attack and defense.")
        add("formation", _ "Formation: +$n pp resistance to all damage on defense.")
        add("beacon", _ "Beacon: +$n pp fire, cold, and arcane resistance for heroes on defense.")
    end
    add("frost_ward", _ "Frost Ward: -$n% incoming weapon damage on defense against heroes and creeps.")
    add("intercept", _ "Intercept: -$n% incoming weapon damage on defense against heroes and creeps.")
    add("sanctuary", _ "Sanctuary: -$n pp to the opponent's hit chance on attack and defense against heroes and creeps.")
    return lines, origins
end

function view.notes(unit, values)
    local notes = { _ "Visible sources only. Values apply at this hex. Use the combat forecast for a matchup." }
    if not values then return notes end
    notes[#notes + 1] = _ "Use the strongest value per effect and combat role. pp = percentage points."
    if values.fortune > 0 or values.defense_fortune > 0 then
        notes[#notes + 1] = _ "Good Fortune: cap at 90% hit chance without lowering a higher chance."
    end
    if values.blind > 0 or values.defense_blind > 0 or values.sanctuary > 0 then
        notes[#notes + 1] = _ "Use the stronger of Blinding Light and Sanctuary. Their hit chance floor is 20%."
    end
    if values.dread > 0 or values.frost_ward > 0 or values.intercept > 0 then
        notes[#notes + 1] = _ "On attack, use the stronger of Winter Dread and Frost Ward. Intercept is a separate multiplier."
    end
    if values.resistance + values.guard + values.rime + values.formation + values.beacon > 0 then
        local cap = unit.type == "CP_Hero_Shieldbearer" and not unit.variables.cp_hero_rework and 80 or 100
        notes[#notes + 1] = vformat(_ "Different resistance auras add together before the engine cap ($n% for this aura object).", { n = cap })
    end
    return notes
end

-- Use the same viewer-local projection for the sidebar and Inspect Unit.
function view.status(unit, viewer)
    local values = view.values(unit, viewer)
    local lines = view.lines(unit, values)
    if #lines == 0 then return nil end
    local tooltip = { tostring(view.title) }
    for _, text in ipairs(lines) do tooltip[#tooltip + 1] = tostring(text) end
    for _, text in ipairs(view.notes(unit, values)) do tooltip[#tooltip + 1] = tostring(text) end
    return tags.element {
        image = "misc/laurel.png~SCALE(12,12)",
        tooltip = table.concat(tooltip, "\n"),
    }
end

return view
