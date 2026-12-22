--! #textdomain wesnoth-crownstone-pass

-- Temporary HP and Blessed March.
--
-- Each temporary HP source keeps its own pool and expires on its own. The unit
-- gets the sum of the pools. Damage drains Reserve Orders first, then Shield
-- Lock. Unit HP and maximum HP include that buffer, so losing it never changes
-- ordinary HP.
local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local tags = wml.tag
local traits = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
local scoreboard = wesnoth.require("~add-ons/wesnoth-crownstone/lua/scoreboard.lua")
local preserve = wesnoth.require("~add-ons/wesnoth-crownstone/lua/unit_state.lua")
local support = {}
local OBJECT = "cp_temporary_hp"
local LOCK, RESERVE = "cp_shield_lock_hp", "cp_reserve_hp"

local function buffer(unit) return unit.variables.cp_temporary_hp or 0 end

function support.ordinary_max(unit)
    return unit.max_hitpoints - buffer(unit)
end

-- LOST is the damage that the unit's HP already includes.
local function update(unit, lost)
    local vars, before = unit.variables, buffer(unit)
    local after = (vars[LOCK] or 0) + (vars[RESERVE] or 0)
    if after == before then return end
    local hp = unit.hitpoints + after - before + math.min(lost or 0, before)
    preserve(unit, function()
        if before > 0 then unit:remove_modifications({ id = OBJECT }, "object") end
        if after > 0 then
            unit:add_modification("object", { id = OBJECT, silent = true,
                tags.effect { apply_to = "hitpoints", increase_total = after } })
        end
    end)
    vars.cp_temporary_hp = after > 0 and after or nil
    unit.hitpoints = math.max(1, math.min(hp, unit.max_hitpoints))
end

local function set_pool(unit, pool, amount)
    unit.variables[pool] = amount > 0 and amount or nil
    if pool == RESERVE and amount <= 0 then
        unit.variables.cp_reserve_source = nil
        unit.variables.cp_reserve_side = nil
    end
end

-- Call after DAMAGE has reduced the unit's HP. Reserve Orders absorbs first,
-- and its General gets support credit when it does.
function support.spend(unit, damage)
    if unit.hitpoints <= 0 or damage <= 0 or buffer(unit) == 0 then return end
    local left = damage
    for _, pool in ipairs { RESERVE, LOCK } do
        local amount = unit.variables[pool] or 0
        if left > 0 and amount > 0 then
            if pool == RESERVE then
                local source = wesnoth.units.get(unit.variables.cp_reserve_source or "")
                if source then scoreboard.support(source, unit) end
            end
            local used = math.min(amount, left)
            set_pool(unit, pool, amount - used)
            left = left - used
        end
    end
    update(unit, damage)
end

function support.clear(unit)
    set_pool(unit, LOCK, 0)
    set_pool(unit, RESERVE, 0)
    update(unit)
end

-- Return the temporary HP gained.
function support.shield_lock(unit)
    local rank = traits.rank(unit, "shield_lock")
    if rank == 0 or unit.hitpoints <= 0 then return 0 end
    local before = buffer(unit)
    local gain = math.max(1, support.ordinary_max(unit) * 2 * rank // 100)
    set_pool(unit, LOCK, (unit.variables[LOCK] or 0) + gain)
    update(unit)
    return buffer(unit) - before
end

function support.expire(side)
    for _, unit in ipairs(wesnoth.units.find_on_map {}) do
        if unit.side == side and unit.variables[LOCK] then
            set_pool(unit, LOCK, 0)
            update(unit)
        end
        if unit.variables.cp_reserve_side == side then
            set_pool(unit, RESERVE, 0)
            update(unit)
        end
    end
end

local function adjacent_allies(source)
    local list = {}
    for _, unit in ipairs(wesnoth.units.find_on_map { tags.filter_adjacent { id = source.id } }) do
        if (unit.variables.cp_hero or unit.variables.cp_lane) and unit.hitpoints > 0
            and not wesnoth.sides.is_enemy(source.side, unit.side) then list[#list + 1] = unit end
    end
    return list
end

-- Reserve Orders, at the start of the General's turn.
function support.start(side)
    for _, source in ipairs(wesnoth.units.find_on_map { side = side, type = "CP_Hero_General" }) do
        local rank = traits.rank(source, "reserve_orders")
        if rank > 0 and source.hitpoints > 0 then
            local amount = math.max(1, support.ordinary_max(source) * 3 * rank // 100)
            for _, unit in ipairs(adjacent_allies(source)) do
                if amount > (unit.variables[RESERVE] or 0) then
                    set_pool(unit, RESERVE, amount)
                    unit.variables.cp_reserve_source = source.id
                    unit.variables.cp_reserve_side = side
                    update(unit)
                end
            end
        end
    end
end

-- After the General's or the recipient's turn, an ally that is not adjacent to
-- the General loses the unused temporary HP.
function support.end_turn(side)
    for _, unit in ipairs(wesnoth.units.find_on_map {}) do
        local vars = unit.variables
        if vars[RESERVE] and (unit.side == side or vars.cp_reserve_side == side) then
            local source = wesnoth.units.get(vars.cp_reserve_source or "")
            if not source or wesnoth.map.distance_between(unit.x, unit.y, source.x, source.y) ~= 1 then
                set_pool(unit, RESERVE, 0)
                update(unit)
            end
        end
    end
end

-- Blessed March. The bonus can exceed maximum movement for this turn.
function support.moves(side)
    local caption = tostring(_ "Blessed March: +%d MP")
    for _, unit in ipairs(wesnoth.units.find_on_map { side = side, canrecruit = true }) do
        local moves = 0
        for _, source in ipairs(wesnoth.units.find_on_map { type = "CP_Hero_Lightkeeper",
            tags.filter_adjacent { id = unit.id } }) do
            if source.hitpoints > 0 and not wesnoth.sides.is_enemy(source.side, side) then
                moves = math.max(moves, traits.rank(source, "blessed_march"))
            end
        end
        if unit.variables.cp_hero and moves > 0 then
            unit.moves = unit.moves + moves
            local viewer, full = wesnoth.interface.get_viewing_side()
            if full or not wesnoth.sides[viewer] or (not wesnoth.sides.is_enemy(viewer, unit.side)
                and unit:matches { tags.filter_vision { side = viewer, visible = true } }) then
                wesnoth.interface.float_label(unit.x, unit.y, string.format(caption, moves), "135,215,255")
            end
        end
    end
end

return support
