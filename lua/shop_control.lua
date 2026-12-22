-- Timed control state lives on the unit so it survives saves and unit rebuilds.
-- Turn numbers refer to the target's side, not the side that landed the hit.
-- Slow, Pin and Searing Heat last through the target's next turn. Slow and Pin
-- then give one turn of immunity to the same effect. Searing Heat and Daze give
-- no immunity.
local control = {}
local status = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop_status.lua")

function control.next_turn(unit)
    local turn = wesnoth.current.turn
    return unit.side > wesnoth.current.side and turn or turn + 1
end

local next_turn = control.next_turn

local function eligible(attacker, defender)
    return attacker and defender and attacker.side == wesnoth.current.side
        and (defender.variables.cp_hero or defender.variables.cp_lane)
        and wesnoth.sides.is_enemy(attacker.side, defender.side)
end

-- Stage a hit before WML effects can remove the defender. The engine applies
-- native Slow after attacker hits, so confirm it only at attack end.
-- has_control(kind) tells whether the weapon of this hit applies the effect.
function control.hit(attacker, defender, has_control)
    if not eligible(attacker, defender) or defender.hitpoints <= 0 then return end
    local vars = defender.variables
    local staged = attacker.variables.cp_shop_control_hit or {}
    staged.target = defender.id
    if not (defender.status.unslowable or vars.cp_shop_slow_immune) and has_control("slow") then staged.slow = true end
    if not vars.cp_shop_pin_immune and has_control("pin") then staged.pin = true end
    if has_control("daze") then staged.daze = true end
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

-- Searing Heat, after a combat with a landed offensive hit. A weaker mark
-- refreshes the duration.
function control.heat(attacker, defender, amount)
    local vars = defender.variables
    if amount <= 0 or not eligible(attacker, defender) or defender.hitpoints <= 0 then return end
    vars.cp_searing_heat = math.max(vars.cp_searing_heat or 0, amount)
    vars.cp_searing_heat_turn = next_turn(defender)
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

function control.cleanse_heat(unit)
    local vars = unit.variables
    if not vars.cp_searing_heat then return end
    vars.cp_searing_heat = nil
    vars.cp_searing_heat_turn = nil
end

function control.clear(unit)
    local vars = unit.variables
    for _, name in ipairs { "cp_shop_control_hit", "cp_shop_slow_turn", "cp_shop_slow_immune", "cp_shop_pin_turn",
        "cp_shop_pin_immune", "cp_shop_daze_turn", "cp_shop_daze_display_turn", "cp_searing_heat",
        "cp_searing_heat_turn", "cp_searing_heat_immune" } do vars[name] = nil end
end

-- Turn refresh runs after Wesnoth renews movement and attacks. Run after
-- the cleanses but before the player or lane AI can act.
function control.refresh(side)
    local turn = wesnoth.current.turn
    for _, unit in ipairs(wesnoth.units.find_on_map { side = side }) do
        local vars = unit.variables
        if vars.cp_shop_pin_turn == turn then unit.moves = math.min(unit.moves, 1) end
        if vars.cp_shop_daze_turn == turn then
            unit.attacks_left = 0
            vars.cp_shop_daze_turn = nil
            -- Keep the explanation for this turn, not the pending penalty.
            vars.cp_shop_daze_display_turn = turn
        end
    end
end

function control.end_turn(side)
    local turn = wesnoth.current.turn
    for _, unit in ipairs(wesnoth.units.find_on_map { side = side }) do
        local vars = unit.variables
        if vars.cp_shop_daze_display_turn == turn then vars.cp_shop_daze_display_turn = nil end
        for _, name in ipairs { "cp_shop_slow", "cp_shop_pin", "cp_searing_heat" } do
            if vars[name .. "_immune"] == turn then vars[name .. "_immune"] = nil end
            -- Wesnoth has already cleared the native Slow flag before this event.
            if vars[name .. "_turn"] == turn then
                vars[name .. "_turn"] = nil
                if name == "cp_searing_heat" then
                    vars.cp_searing_heat = nil
                else
                    vars[name .. "_immune"] = turn + 1
                end
            end
        end
    end
end

return control
