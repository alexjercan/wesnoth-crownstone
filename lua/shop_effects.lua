--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local shop = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop.lua")
local auras = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/combat_auras.lua")
local traits = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
local tags = wml.tag
local OBJECT = "cp_shop_effects"
local NIGHT = "cp_night_vision"
local MOBILE = "(wml_vars.cp_hero or wml_vars.cp_lane)"
local effects = {}

local function each_effect(unit)
    local slots, seen, slot = shop.inventory(unit), {}, 0
    return function()
        while slot < shop.capacity do
            slot = slot + 1
            local item = shop.item(slots[slot])
            if item and (item.stack_duplicates or not seen[item.id]) then
                seen[item.id] = true
                return item.effects, item
            end
        end
    end
end

local function sum(unit, field, target)
    local total = 0
    for entry in each_effect(unit) do
        local value = entry[field]
        if value then total = total + (target and (value[target] or value.default) or value) end
    end
    return total
end

function effects.recovery(unit)
    return sum(unit, "safe_recovery_hp_per_turn")
end

function effects.turn_recovery(unit)
    return sum(unit, "turn_start_hp")
end

-- One entry per item name, so that stacked copies show their total once.
local function item_sources(unit, field)
    local list, by_id = {}, {}
    for entry, item in each_effect(unit) do
        if (entry[field] or 0) > 0 then
            local source = by_id[item.id]
            if not source then
                source = { name = item.name, amount = 0 }
                by_id[item.id], list[#list + 1] = source, source
            end
            source.amount = source.amount + entry[field]
        end
    end
    return list
end

function effects.recovery_sources(unit)
    return item_sources(unit, "safe_recovery_hp_per_turn")
end

function effects.turn_recovery_sources(unit)
    return item_sources(unit, "turn_start_hp")
end

function effects.ally_healing(unit)
    local hp, cleanse = 0, false
    for entry in each_effect(unit) do
        if entry.adjacent_ally_healing then
            hp = hp + entry.adjacent_ally_healing.hp
            cleanse = cleanse or entry.adjacent_ally_healing.cleanse_burn == true
        end
    end
    return hp, cleanse
end

function effects.crit_chance(unit)
    return sum(unit, "critical_hit_chance_pp")
end

function effects.vampirism(unit)
    local highest = 0
    for entry in each_effect(unit) do highest = math.max(highest, entry.vampirism_pct or 0) end
    return highest
end

function effects.kill_moves(unit)
    return sum(unit, "post_combat_moves_on_kill")
end

function effects.has_control(unit, kind)
    for entry in each_effect(unit) do
        if entry.initiated_hit_control == kind then return true end
    end
    return false
end

function effects.initiated_damage(unit, target)
    return sum(unit, "initiated_combat_damage_per_strike", target)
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
    return effects.initiated_damage(unit, target)
end

local function equipment_overlay(unit)
    local slots = shop.inventory(unit)
    local parts = { "misc/blank-hex.png" }
    for slot = 1, shop.capacity do
        local item = shop.item(slots[slot])
        if item then
            -- Stack filled slots along the right edge, clear of the unit bars.
            local y = 19 + 12 * (#parts - 1)
            parts[#parts + 1] = string.format("~BLIT(%s~SCALE(10,10),60,%d)", item.image, y)
        end
    end
    if #parts > 1 then return table.concat(parts) end
end

local function attack_effects(unit, cfg)
    local flat = sum(unit, "weapon_damage_per_strike")
    local strikes = sum(unit, "strikes_per_combat")
    if flat > 0 or strikes > 0 then
        cfg[#cfg + 1] = tags.effect { apply_to = "attack", increase_damage = flat, increase_attacks = strikes }
    end
    local specials = {}
    -- The unit panel lists every named special, so one effect must have one name.
    -- A named dummy describes the unnamed specials that do the work.
    local function describe(id, name, lines)
        specials[#specials + 1] = tags.dummy { id = id, name = name, active_on = "offense",
            description = table.concat(lines, "\n") }
    end
    -- Use native specials so the same rules run in the forecast and each strike.
    local damage_lines = {}
    for _index, target in ipairs {
        { "enemy_hero", "wml_vars.cp_hero", _ "+$n damage per strike against heroes when initiating combat." },
        { "enemy_creep", "wml_vars.cp_lane and (not wml_vars.cp_hero)", _ "+$n damage per strike against creeps when initiating combat." },
        { "default", "not " .. MOBILE, _ "+$n damage per strike against structures when initiating combat." },
    } do
        local add = effects.initiated_damage(unit, target[1])
        if add > 0 then
            specials[#specials + 1] = tags.damage {
                id = "cp_shop_damage", add = add, active_on = "offense",
                tags.filter_opponent { formula = target[2] },
            }
            damage_lines[#damage_lines + 1] = tostring(stringx.vformat(target[3], { n = add }))
        end
    end
    if damage_lines[1] then describe("cp_shop_damage_note", _ "Item damage", damage_lines) end
    local vampirism, accuracy = effects.vampirism(unit), nil
    for entry in each_effect(unit) do accuracy = accuracy or entry.initiated_hit_chance end
    if vampirism > 0 then
        specials[#specials + 1] = tags.drains {
            id = "cp_shop_vampirism", name = _ "Vampirism", value = vampirism,
            description = _ "Heal for part of the damage dealt per strike against heroes and creeps. Only the highest vampirism applies.",
            tags.filter_opponent { formula = MOBILE },
        }
    end
    if accuracy then
        for _index, forest in ipairs { false, true } do
            local location = tags.filter_location { terrain = traits.woodcraft_terrain }
            local filter = forest and location or tags["not"] { location }
            specials[#specials + 1] = tags.chance_to_hit {
                id = "cp_shop_accuracy", active_on = "offense",
                add = auras.shop_accuracy_formula(accuracy.bonus_pp, accuracy.ceiling_pct, forest),
                tags.filter_opponent { filter },
            }
        end
        describe("cp_shop_accuracy_note", _ "Harrier", { tostring(_ "When initiating combat, gain up to 5 percentage points of hit chance, up to 90%. Does not lower higher hit chance.") })
    end
    local crit = effects.crit_chance(unit)
    if crit > 0 then
        local description = unit.variables.cp_hero_rework
            and _ "Critical hits deal double damage. The forecast does not include critical hit rolls. With Killing Frenzy, item critical chance adds to the 50% chance on each hit."
            or _ "Critical hits deal double damage. The forecast does not include critical hit rolls. Killing Frenzy disables these rolls."
        description = tostring(stringx.vformat(_ "+$n% critical hit chance per strike from all items.", { n = crit }))
            .. "\n" .. tostring(description)
        specials[#specials + 1] = tags.cp_item_crit { id = "cp_item_crit", name = _ "Item critical hit", description = description }
    end
    if effects.has_control(unit, "slow") then
        specials[#specials + 1] = tags.slow {
            id = "cp_shop_slow", name = _ "Frostbite", active_on = "offense",
            description = _ "Hits apply Slow when initiating combat against heroes and creeps. The target gains Slow immunity for one turn after Slow ends.",
            tags.filter_opponent { formula = MOBILE .. " and (not wml_vars.cp_shop_slow_immune)" },
        }
    end
    if specials[1] then
        cfg[#cfg + 1] = tags.effect { apply_to = "attack", tags.set_specials { mode = "append", table.unpack(specials) } }
    end
end

function effects.refresh(unit)
    local cfg = { id = OBJECT }
    local overlay = equipment_overlay(unit)
    if overlay then cfg[#cfg + 1] = tags.effect { apply_to = "overlay", add = overlay } end
    local hp = sum(unit, "max_hp")
    if hp > 0 then cfg[#cfg + 1] = tags.effect { apply_to = "hitpoints", increase_total = hp } end
    local resistance, boots, legacy_movement = {}, 0, 0
    for entry, item in each_effect(unit) do
        for damage_type, pp in pairs(entry.resistance_pp or {}) do
            resistance[damage_type] = (resistance[damage_type] or 0) - pp
        end
        if item.id:match("^cp254%-") then
            boots = math.max(boots, entry.movement_points or 0)
        else
            legacy_movement = legacy_movement + (entry.movement_points or 0)
        end
    end
    if next(resistance) then
        cfg[#cfg + 1] = tags.effect { apply_to = "resistance", tags.resistance(resistance) }
    end
    if unit.variables.cp_hero then attack_effects(unit, cfg) end
    local vision, movement = sum(unit, "vision_hexes"), boots + legacy_movement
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
