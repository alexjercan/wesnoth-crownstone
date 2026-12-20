-- Shop control state lives on the unit so it survives saves and unit rebuilds.
-- Turn numbers refer to the target's side, not the side that landed the hit.
local control = {}
local status = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop_status.lua")

local function next_turn(unit)
    local turn = wesnoth.current.turn
    return unit.side > wesnoth.current.side and turn or turn + 1
end

local function eligible(attacker, defender)
    return attacker and defender and attacker.side == wesnoth.current.side
        and (defender.variables.cp_hero or defender.variables.cp_lane)
        and wesnoth.sides.is_enemy(attacker.side, defender.side)
end

-- Stage a hit before WML effects can remove the defender. The engine applies
-- native Slow after attacker hits, so confirm it only at attack end.
function control.hit(attacker, defender, has_control)
    if not eligible(attacker, defender) or defender.hitpoints <= 0 then return end
    local vars = defender.variables
    local staged = attacker.variables.cp_shop_control_hit or {}
    staged.target = defender.id
    if not (defender.status.slowed or defender.status.unslowable or vars.cp_shop_slow_immune)
        and has_control(attacker, "slow") then
        staged.slow = true
    end
    if not (vars.cp_shop_pin_turn or vars.cp_shop_pin_immune) and has_control(attacker, "pin") then
        staged.pin = true
    end
    if not vars.cp_shop_daze_turn and has_control(attacker, "daze") then staged.daze = true end
    if staged.slow or staged.pin or staged.daze then attacker.variables.cp_shop_control_hit = staged end
end

function control.finish(attacker, defender)
    if not attacker then return end
    local staged = attacker.variables.cp_shop_control_hit
    if not staged then return end
    attacker.variables.cp_shop_control_hit = nil
    if not eligible(attacker, defender) or defender.id ~= staged.target or defender.hitpoints <= 0 then return end
    local vars, turn = defender.variables, next_turn(defender)
    if staged.slow and defender.status.slowed then vars.cp_shop_slow_turn = turn end
    if staged.pin then vars.cp_shop_pin_turn = turn end
    if staged.daze then vars.cp_shop_daze_turn = turn end
    status.announce_hit(defender, staged.pin, staged.daze)
end

-- A movement refund can spend the unused part of the one-point budget, but
-- cannot increase it. Pass the available movement before the refund.
function control.cap_pin_moves(unit, available)
    if unit and unit.side == wesnoth.current.side
        and unit.variables.cp_shop_pin_turn == wesnoth.current.turn then
        unit.moves = math.min(unit.moves, available, 1)
    end
end

function control.cleanse(unit)
    local vars, turn = unit.variables, next_turn(unit)
    if vars.cp_shop_slow_turn then
        unit.status.slowed = false
        vars.cp_shop_slow_turn = nil
        vars.cp_shop_slow_immune = turn
    end
    if vars.cp_shop_pin_turn then
        vars.cp_shop_pin_turn = nil
        vars.cp_shop_pin_immune = turn
    end
    vars.cp_shop_daze_turn = nil
end

function control.clear(unit)
    local vars = unit.variables
    vars.cp_shop_control_hit = nil
    vars.cp_shop_slow_turn = nil
    vars.cp_shop_slow_immune = nil
    vars.cp_shop_pin_turn = nil
    vars.cp_shop_pin_immune = nil
    vars.cp_shop_daze_turn = nil
    vars.cp_shop_daze_display_turn = nil
end

-- Turn refresh runs after Wesnoth renews movement and attacks. Run after
-- shop and Restoration cleanses but before the player or lane AI can act.
function control.refresh(side)
    local turn = wesnoth.current.turn
    for _, unit in ipairs(wesnoth.units.find_on_map { side = side }) do
        local vars = unit.variables
        if vars.cp_shop_pin_turn == turn then unit.moves = math.min(unit.moves, 1) end
        if vars.cp_shop_daze_turn == turn then
            unit.attacks_left = math.max(0, unit.attacks_left - 1)
            vars.cp_shop_daze_turn = nil
            -- Keep the explanation for the spent action, not the pending penalty.
            vars.cp_shop_daze_display_turn = turn
        end
    end
end

function control.end_turn(side)
    local turn = wesnoth.current.turn
    for _, unit in ipairs(wesnoth.units.find_on_map { side = side }) do
        local vars = unit.variables
        if vars.cp_shop_daze_display_turn == turn then vars.cp_shop_daze_display_turn = nil end
        if vars.cp_shop_slow_immune == turn then vars.cp_shop_slow_immune = nil end
        if vars.cp_shop_pin_immune == turn then vars.cp_shop_pin_immune = nil end
        -- Wesnoth has already cleared the native Slow flag before this event.
        if vars.cp_shop_slow_turn == turn then
            vars.cp_shop_slow_turn = nil
            vars.cp_shop_slow_immune = turn + 1
        end
        if vars.cp_shop_pin_turn == turn then
            vars.cp_shop_pin_turn = nil
            vars.cp_shop_pin_immune = turn + 1
        end
    end
end

return control
