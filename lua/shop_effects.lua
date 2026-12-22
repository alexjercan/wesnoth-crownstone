--! #textdomain wesnoth-crownstone-pass

-- Item bonuses. Passive ones are one engine object. Crits, control, Harvest
-- Cleave and healing are read by the combat and turn code.
local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local root = "~add-ons/wesnoth-crownstone/lua/"
local shop = wesnoth.dofile(root .. "shop.lua")
local traits = wesnoth.require(root .. "hero_traits.lua")
local preserve = wesnoth.require(root .. "unit_state.lua")
local tags = wml.tag
local OBJECT = "cp_shop_effects"
local NIGHT = "cp_night_vision"
local MOBILE = "(wml_vars.cp_hero or wml_vars.cp_lane)"
local effects = {}

-- Each owned item with the values of one field. A duplicate copy counts only
-- when the item stacks that field.
local function each(unit, field)
    local slots, seen, slot = shop.inventory(unit), {}, 0
    return function()
        while slot < shop.capacity do
            slot = slot + 1
            local item = shop.item(slots[slot])
            local value = item and item.effects[field]
            if value and (not seen[item.id] or (item.stacks and item.stacks[field])) then
                seen[item.id] = true
                return value, item
            end
        end
    end
end

local function sum(unit, field)
    local total = 0
    for value in each(unit, field) do total = total + value end
    return total
end

-- KIND is "physical" or "magical". An "any" value applies to every weapon.
local function typed(value, kind)
    return (value.any or 0) + (value[kind] or 0)
end

local function typed_sum(unit, field, kind)
    local total = 0
    for value in each(unit, field) do total = total + typed(value, kind) end
    return total
end

-- Self recovery at the start of the turn, with one entry per item name.
function effects.recovery(unit)
    return sum(unit, "hp_regen")
end

function effects.recovery_sources(unit)
    local list, by_id = {}, {}
    for value, item in each(unit, "hp_regen") do
        local source = by_id[item.id]
        if not source then
            source = { name = item.name, amount = 0 }
            by_id[item.id], list[#list + 1] = source, source
        end
        source.amount = source.amount + value
    end
    return list
end

function effects.ally_healing(unit)
    local hp, cleanse = 0, false
    for value in each(unit, "ally_heal") do
        hp = hp + value.hp
        cleanse = cleanse or value.cleanse == true
    end
    return hp, cleanse
end

function effects.crit_chance(unit, damage_type)
    return typed_sum(unit, "crit", traits.damage_class(damage_type))
end

function effects.vampirism(unit, damage_type)
    local highest, kind = 0, traits.damage_class(damage_type)
    for value in each(unit, "vampirism") do highest = math.max(highest, typed(value, kind)) end
    return highest
end

function effects.creep_damage(unit)
    return sum(unit, "creep_damage")
end

function effects.creep_gold(unit)
    return sum(unit, "creep_gold")
end

-- Percentage of a strike that Harvest Cleave deals.
function effects.harvest_cleave(unit)
    local highest = 0
    for value in each(unit, "harvest_cleave") do highest = math.max(highest, value) end
    return highest
end

function effects.has_control(unit, kind, damage_type)
    for value in each(unit, "control") do
        if value.kind == kind and (not damage_type or value.weapon == traits.damage_class(damage_type)) then return true end
    end
    return false
end

local TYPES = { physical = table.concat(traits.PHYSICAL, ","), magical = table.concat(traits.MAGICAL, ",") }

local function attack_effects(unit, cfg)
    -- Every hero has one weapon, so describe only the bonuses that it can use.
    local damage_type = unit.attacks[1] and unit.attacks[1].type
    if not damage_type then return end
    local kind = traits.damage_class(damage_type)
    local flat, strikes = typed_sum(unit, "weapon_damage", kind), typed_sum(unit, "strikes", kind)
    if flat > 0 or strikes > 0 then
        cfg[#cfg + 1] = tags.effect { apply_to = "attack", type = TYPES[kind], increase_damage = flat, increase_attacks = strikes }
    end
    local specials = {}
    local creep = effects.creep_damage(unit)
    if creep > 0 then
        -- The damage special in combat_auras.lua applies this bonus.
        specials[#specials + 1] = tags.dummy { id = "cp_shop_creep_damage", name = _ "Creep hunter",
            description = stringx.vformat(_ "+$n damage per strike only against creeps.", { n = creep }) }
    end
    local cleave = effects.harvest_cleave(unit)
    if cleave > 0 then
        specials[#specials + 1] = tags.dummy { id = "cp_shop_harvest", name = _ "Harvest Cleave", active_on = "offense",
            description = stringx.vformat(_ "When you attack a creep, each hit also deals $n% damage to creeps in the two hexes next to both you and the target.", { n = cleave }) }
    end
    local vampirism = effects.vampirism(unit, damage_type)
    if vampirism > 0 then
        specials[#specials + 1] = tags.drains {
            id = "cp_shop_vampirism", name = _ "Vampirism", value = vampirism,
            description = stringx.vformat(_ "Heal for $n% of the damage dealt per strike. Works only against heroes and creeps. Only the highest vampirism applies.", { n = vampirism }),
            tags.filter_opponent { formula = MOBILE },
        }
    end
    local crit = effects.crit_chance(unit, damage_type)
    if crit > 0 then
        specials[#specials + 1] = tags.cp_item_crit { id = "cp_item_crit", name = _ "Item critical hit",
            description = stringx.vformat(_ "+$n% critical hit chance per strike. A critical hit deals double damage. Works only against heroes and creeps. The forecast does not include critical hits.", { n = crit }) }
    end
    if effects.has_control(unit, "slow", damage_type) then
        specials[#specials + 1] = tags.slow {
            id = "cp_shop_slow", name = _ "Frostbite", active_on = "offense",
            description = _ "When you initiate combat, each hit halves the target's movement and weapon damage until the end of its next turn. The target is then immune to Slow for one turn. Works only against heroes and creeps.",
            tags.filter_opponent { formula = MOBILE .. " and (not wml_vars.cp_shop_slow_immune)" },
        }
    end
    if effects.has_control(unit, "pin", damage_type) then
        specials[#specials + 1] = tags.dummy { id = "cp_shop_pin", name = _ "Pin", active_on = "offense",
            description = _ "When you initiate combat, each hit limits the target to 1 movement point on its next turn. The target is then immune to Pin for one turn. Works only against heroes and creeps." }
    end
    if effects.has_control(unit, "daze", damage_type) then
        specials[#specials + 1] = tags.dummy { id = "cp_shop_daze", name = _ "Daze", active_on = "offense",
            description = _ "When you initiate combat, each hit prevents the target from initiating combat on its next turn. Works only against heroes and creeps." }
    end
    if specials[1] then
        cfg[#cfg + 1] = tags.effect { apply_to = "attack", type = TYPES[kind],
            tags.set_specials { mode = "append", table.unpack(specials) } }
    end
end

function effects.refresh(unit)
    local cfg = { id = OBJECT }
    local hp = sum(unit, "max_hp")
    if hp > 0 then cfg[#cfg + 1] = tags.effect { apply_to = "hitpoints", increase_total = hp } end
    local resistance, movement = {}, 0
    for value in each(unit, "resistance_pp") do
        for damage_type, pp in pairs(value) do resistance[damage_type] = (resistance[damage_type] or 0) - pp end
    end
    for value in each(unit, "movement_points") do movement = math.max(movement, value) end
    if next(resistance) then
        cfg[#cfg + 1] = tags.effect { apply_to = "resistance", tags.resistance(resistance) }
    end
    if unit.variables.cp_hero then attack_effects(unit, cfg) end
    local vision = sum(unit, "vision_hexes")
    if vision > 0 then cfg[#cfg + 1] = tags.effect { apply_to = "vision", increase = vision } end
    if movement > 0 then
        cfg[#cfg + 1] = tags.effect { apply_to = "movement", increase = movement, apply_to_vision = false }
    end
    local creep = effects.creep_damage(unit)
    unit.variables.cp_creep_damage = creep > 0 and creep or nil

    local previous, night
    for object in wml.child_range(wml.get_child(unit.__cfg, "modifications") or {}, "object") do
        if object.id == OBJECT then previous = true end
        if object.id == NIGHT then night = object end
    end
    if previous or #cfg > 0 then
        local max_moves = unit.max_moves
        preserve(unit, function()
            if previous then unit:remove_modifications { id = OBJECT } end
            -- Apply night after item vision so the engine clamps only the final result.
            if night and vision > 0 then unit:remove_modifications { id = NIGHT } end
            if #cfg > 0 then unit:add_modification("object", cfg) end
            if night and vision > 0 then unit:add_modification("object", night) end
        end)
        if unit.max_moves < max_moves then unit.moves = math.min(unit.moves, unit.max_moves) end
    end
    traits.update_percent_hp(unit)
end

return effects
