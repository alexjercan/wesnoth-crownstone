--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local shop = wesnoth.dofile("~add-ons/wesnoth_moba/lua/shop.lua")
local tags = wml.tag
local OBJECT = "cp_shop_effects"
local NIGHT = "cp_night_vision"
local effects = {}

local function sum(unit, field, target)
    local slots, seen = shop.inventory(unit), {}
    local total = field == "resistance_pp" and {} or 0
    for slot = 1, shop.capacity do
        local item = shop.catalog.by_id[slots[slot]]
        if item and (item.stack_duplicates or not seen[item.id]) then
            seen[item.id] = true
            local value = item.effects[field]
            if value then
                if field == "resistance_pp" then
                    for damage_type, pp in pairs(value) do
                        total[damage_type] = (total[damage_type] or 0) - pp
                    end
                elseif target then
                    total = total + (value[target] or value.default)
                else
                    total = total + value
                end
            end
        end
    end
    return total
end

function effects.recovery(unit)
    return sum(unit, "safe_recovery_hp_per_turn")
end

-- Only the initiating weapon should use this bonus. A matching value replaces
-- the item's default, not the bonuses from other items.
function effects.damage(unit, victim)
    if not unit.variables.cp_hero then return 0 end
    local target = "default"
    if victim and (victim.variables.cp_hero or victim.variables.cp_lane)
        and wesnoth.sides.is_enemy(unit.side, victim.side) then
        target = victim.variables.cp_hero and "enemy_hero" or "enemy_creep"
    end
    return sum(unit, "initiated_combat_damage_per_strike", target)
end

local function equipment_overlay(unit)
    local slots = shop.inventory(unit)
    local parts = { "misc/blank-hex.png" }
    for slot = 1, shop.capacity do
        local item = shop.catalog.by_id[slots[slot]]
        if item then
            -- Stack filled slots along the right edge, clear of the unit bars.
            local y = 19 + 12 * (#parts - 1)
            parts[#parts + 1] = string.format("~BLIT(%s~SCALE(10,10),60,%d)", item.image, y)
        end
    end
    if #parts > 1 then return table.concat(parts) end
end

function effects.refresh(unit)
    local cfg = { id = OBJECT }
    local overlay = equipment_overlay(unit)
    if overlay then cfg[#cfg + 1] = tags.effect { apply_to = "overlay", add = overlay } end
    local hp = sum(unit, "max_hp")
    if hp > 0 then cfg[#cfg + 1] = tags.effect { apply_to = "hitpoints", increase_total = hp } end
    local resistance = sum(unit, "resistance_pp")
    if next(resistance) then
        cfg[#cfg + 1] = tags.effect { apply_to = "resistance", tags.resistance(resistance) }
    end
    -- Initiated-combat damage as engine specials, so the forecast includes it.
    -- Only one opponent filter matches; effects.damage() is the reference rule.
    local damage = {}
    if unit.variables.cp_hero then
        for _index, target in ipairs {
            { "enemy_hero", "wml_vars.cp_hero" },
            { "enemy_creep", "wml_vars.cp_lane and (not wml_vars.cp_hero)" },
            { "default", "not (wml_vars.cp_hero or wml_vars.cp_lane)" },
        } do
            local add = sum(unit, "initiated_combat_damage_per_strike", target[1])
            if add > 0 then
                damage[#damage + 1] = tags.damage { id = "cp_shop_damage", name = _ "Item damage",
                    description = _ "Extra damage per strike from equipped items when this hero initiates combat.",
                    add = add, active_on = "offense", tags.filter_opponent { formula = target[2] } }
            end
        end
    end
    if damage[1] then
        cfg[#cfg + 1] = tags.effect { apply_to = "attack", tags.set_specials { mode = "append", table.unpack(damage) } }
    end
    local vision, movement = sum(unit, "vision_hexes"), sum(unit, "movement_points")
    if vision > 0 then cfg[#cfg + 1] = tags.effect { apply_to = "vision", increase = vision } end
    if movement > 0 then
        cfg[#cfg + 1] = tags.effect { apply_to = "movement", increase = movement, apply_to_vision = false }
    end

    local previous, night
    local modifications = wml.get_child(unit.__cfg, "modifications") or {}
    for object in wml.child_range(modifications, "object") do
        if object.id == OBJECT then previous = true end
        if object.id == NIGHT then night = object end
    end
    if not previous and #cfg == 0 then return end

    -- Restore runtime state after the engine rebuilds the unit from its type
    -- and replays its remaining traits and objects.
    local current_hp, moves, attacks = unit.hitpoints, unit.moves, unit.attacks_left
    local max_moves = unit.max_moves
    local xp, max_xp, level = unit.experience, unit.max_experience, unit.level
    local resting, upkeep, halo = unit.resting, unit.upkeep, unit.halo
    if previous then unit:remove_modifications { id = OBJECT } end
    -- Apply night after item vision so the engine clamps only the final result.
    if night and vision > 0 then unit:remove_modifications { id = NIGHT } end
    if #cfg > 0 then unit:add_modification("object", cfg) end
    if night and vision > 0 then unit:add_modification("object", night) end
    if unit.max_moves < max_moves then moves = math.min(moves, unit.max_moves) end
    unit.hitpoints, unit.moves, unit.attacks_left = math.min(current_hp, unit.max_hitpoints), moves, attacks
    unit.experience, unit.max_experience, unit.level = xp, max_xp, level
    unit.resting, unit.upkeep, unit.halo = resting, upkeep, halo
end

return effects
