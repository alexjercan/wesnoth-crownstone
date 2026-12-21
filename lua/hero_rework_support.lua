--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local tags = wml.tag
local traits = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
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

local function health_without_buffer(unit)
    local buffer = unit.variables.cp_temporary_hp or 0
    return unit.hitpoints - buffer, unit.max_hitpoints - buffer
end

local function more_wounded(unit, other)
    if not other then return true end
    local hp, max_hp = health_without_buffer(unit)
    local other_hp, other_max_hp = health_without_buffer(other)
    local a, b = hp * other_max_hp, other_hp * max_hp
    return a < b or (a == b and unit.id < other.id)
end

local function general_targets(source, rally)
    local reserve_target, rally_target, nearest
    for _, unit in ipairs(wesnoth.units.find_on_map { tags.filter_location {
        x = source.x, y = source.y, radius = math.max(1, rally),
    } }) do
        local hero = unit.variables.cp_hero
        if (hero or unit.variables.cp_lane) and unit.id ~= source.id and unit.hitpoints > 0
            and not wesnoth.sides.is_enemy(source.side, unit.side) then
            local distance = wesnoth.map.distance_between(source.x, source.y, unit.x, unit.y)
            if hero and distance == 1 and more_wounded(unit, reserve_target) then reserve_target = unit end
            if distance <= rally and (not nearest or distance < nearest
                or (distance == nearest and unit.id < rally_target.id)) then
                rally_target, nearest = unit, distance
            end
        end
    end
    return reserve_target, rally_target
end

function support.expire(side)
    for _, unit in ipairs(wesnoth.units.find_on_map {}) do
        if unit.variables.cp_temporary_hp_side == side then support.clear(unit) end
    end
end

function support.start(side)
    for _, source in ipairs(wesnoth.units.find_on_map { side = side, canrecruit = true }) do
        if source.variables.cp_hero_rework and source.hitpoints > 0 and source.type == "CP_Hero_General" then
            local reserve = traits.rank(source, "reserve_orders")
            local rally = traits.rank(source, "grand_rally")
            local reserve_target, rally_target = general_targets(source, rally)
            if reserve_target and reserve > 0 then support.grant(reserve_target, 2 * reserve, side) end
            if rally_target then support.grant(rally_target, 2, side) end
        end
    end
end

local function below_half(unit)
    return unit.variables.cp_hero and unit.hitpoints > 0 and unit.hitpoints * 2 < unit.max_hitpoints
end

-- Call at the start of the unit's turn, before its healing. Each Lightkeeper helps
-- once per turn number, and only the adjacent allied hero with the lowest HP.
function support.rescue(unit, healers)
    if not below_half(unit) then return end
    for _, entry in ipairs(healers) do
        local source, turn = entry.source, wesnoth.current.turn
        local rank = source.variables.cp_hero_rework and source.type == "CP_Hero_Lightkeeper"
            and traits.rank(source, "rescue_beacon") or 0
        if rank > 0 and source.variables.cp_rescue_turn ~= turn then
            local lowest = unit
            for _, other in ipairs(wesnoth.units.find_on_map { tags.filter_adjacent { id = source.id } }) do
                if below_half(other) and not wesnoth.sides.is_enemy(source.side, other.side)
                    and (other.hitpoints < lowest.hitpoints
                        or (other.hitpoints == lowest.hitpoints and other.id < lowest.id)) then
                    lowest = other
                end
            end
            if lowest.id == unit.id then
                source.variables.cp_rescue_turn = turn
                unit.variables.cp_rescue_moves = math.max(unit.variables.cp_rescue_moves or 0, rank)
            end
        end
    end
end

function support.moves(side)
    local caption = tostring(_ "Rescue Beacon: +%d MP")
    for _, unit in ipairs(wesnoth.units.find_on_map { side = side, canrecruit = true }) do
        local moves = unit.variables.cp_rescue_moves
        if moves then
            unit.moves = unit.moves + moves
            unit.variables.cp_rescue_moves = nil
            local viewer, full = wesnoth.interface.get_viewing_side()
            if full or not wesnoth.sides[viewer] or (not wesnoth.sides.is_enemy(viewer, unit.side)
                and unit:matches { tags.filter_vision { side = viewer, visible = true } }) then
                wesnoth.interface.float_label(unit.x, unit.y,
                    string.format(caption, moves), "135,215,255")
            end
        end
    end
end

return support
