--! #textdomain wesnoth-crownstone-pass

local tags = wml.tag
local traits = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_traits.lua")
local support = {}
local OBJECT = "cp_temporary_hp"

local function set_buffer(unit, remaining, hp)
    local xp, max_xp, level = unit.experience, unit.max_experience, unit.level
    local moves, attacks = unit.moves, unit.attacks_left
    local resting, upkeep, halo = unit.resting, unit.upkeep, unit.halo
    if unit.variables.cp_temporary_hp then unit:remove_modifications({ id = OBJECT }, "object") end
    if remaining > 0 then
        unit:add_modification("object", { id = OBJECT, silent = true,
            tags.effect { apply_to = "hitpoints", increase_total = remaining } })
    end
    unit.variables.cp_temporary_hp = remaining > 0 and remaining or nil
    unit.hitpoints = math.min(hp, unit.max_hitpoints)
    unit.experience, unit.max_experience, unit.level = xp, max_xp, level
    unit.moves, unit.attacks_left = moves, attacks
    unit.resting, unit.upkeep, unit.halo = resting, upkeep, halo
end

function support.grant(unit, amount, side)
    local current = unit.variables.cp_temporary_hp or 0
    if amount <= current or unit.hitpoints <= 0 then return end
    set_buffer(unit, amount, unit.hitpoints + amount - current)
    unit.variables.cp_temporary_hp_side = side
end

function support.spend(unit, damage)
    local remaining = unit.variables.cp_temporary_hp
    if not remaining or unit.hitpoints <= 0 or damage <= 0 then return end
    remaining = math.max(0, remaining - damage)
    set_buffer(unit, remaining, unit.hitpoints)
    if remaining == 0 then unit.variables.cp_temporary_hp_side = nil end
end

function support.clear(unit)
    local remaining = unit.variables.cp_temporary_hp
    if not remaining then return end
    set_buffer(unit, 0, math.max(1, unit.hitpoints - remaining))
    unit.variables.cp_temporary_hp_side = nil
end

local function adjacent_heroes(source)
    local candidates = {}
    for _, unit in ipairs(wesnoth.units.find_on_map { canrecruit = true }) do
        if unit.variables.cp_hero and unit.id ~= source.id and unit.hitpoints > 0
            and not wesnoth.sides.is_enemy(source.side, unit.side)
            and wesnoth.map.distance_between(source.x, source.y, unit.x, unit.y) == 1 then
            candidates[#candidates + 1] = unit
        end
    end
    table.sort(candidates, function(a, b)
        if a.hitpoints ~= b.hitpoints then return a.hitpoints < b.hitpoints end
        return a.id < b.id
    end)
    return candidates
end

function support.expire(side)
    for _, unit in ipairs(wesnoth.units.find_on_map {}) do
        if unit.variables.cp_temporary_hp_side == side then support.clear(unit) end
    end
end

function support.start(side)
    for _, source in ipairs(wesnoth.units.find_on_map { side = side, canrecruit = true }) do
        if source.variables.cp_hero_rework and source.hitpoints > 0 and source.type == "CP_Hero_General" then
            local target = adjacent_heroes(source)[1]
            local hp = math.max(2 * traits.rank(source, "reserve_orders"),
                traits.rank(source, "grand_rally") > 0 and 2 or 0)
            if target and hp > 0 then support.grant(target, hp, side) end
        end
    end
end

function support.rescue_candidate(candidates, source, target)
    if not source or not source.variables.cp_hero_rework or source.type ~= "CP_Hero_Lightkeeper"
        or not target.variables.cp_hero or target.hitpoints <= 0 or target.hitpoints * 2 >= target.max_hitpoints then return end
    local rank = traits.rank(source, "rescue_beacon")
    if rank == 0 then return end
    local previous = candidates[source.id]
    if not previous or target.hitpoints < previous.unit.hitpoints
        or (target.hitpoints == previous.unit.hitpoints and target.id < previous.unit.id) then
        candidates[source.id] = { unit = target, moves = rank }
    end
end

function support.grant_rescues(candidates)
    for _, rescue in pairs(candidates) do
        local vars = rescue.unit.variables
        vars.cp_rescue_moves = math.max(vars.cp_rescue_moves or 0, rescue.moves)
    end
end

function support.moves(side)
    for _, unit in ipairs(wesnoth.units.find_on_map { side = side, canrecruit = true }) do
        local moves = unit.variables.cp_rescue_moves
        if moves then
            unit.moves = unit.moves + moves
            unit.variables.cp_rescue_moves = nil
        end
    end
end

return support
