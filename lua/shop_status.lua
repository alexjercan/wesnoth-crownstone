--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local root = "~add-ons/wesnoth-crownstone/lua/"
local aura_view = wesnoth.require(root .. "aura_view.lua")
local effects = wesnoth.require(root .. "shop_effects.lua")
local vformat = stringx.vformat
local status = {}

status.title = _ "Shop effects"
status.summary_image = "icons/potion_green_small.png~SCALE(16,16)"

local function active_turn(unit, turn)
    return unit.side == wesnoth.current.side and turn == wesnoth.current.turn
end

local function add(lines, text, image)
    lines[#lines + 1] = { text = text, image = image }
end

-- Read only the visible unit, its own control state, and its own equipment.
-- Base stats and weapon specials already have their own UI surfaces.
function status.read(unit, viewer, temporary_only)
    local major, other = {}, {}
    if not aura_view.visible(unit, viewer) then return major, other end
    local vars = unit.variables
    if not vars.cp_hero and not vars.cp_lane then return major, other end
    if vars.cp_shop_pin_turn then
        local text = active_turn(unit, vars.cp_shop_pin_turn)
            and _ "Pinned: Limited to 1 movement point this turn."
            or _ "Pinned: Limited to 1 movement point on its next turn."
        add(major, text, "attacks/net.png~SCALE(16,16)")
    end
    if active_turn(unit, vars.cp_shop_daze_display_turn) then
        add(major, _ "Dazed: Lost one attack action this turn.", "misc/stunned-status-icon.png")
    elseif vars.cp_shop_daze_turn then
        add(major, _ "Dazed: Loses one attack action on its next turn.", "misc/stunned-status-icon.png")
    end
    if vars.cp_shop_slow_turn and unit.status.slowed then
        -- The stock report already has the Slow icon. Include it only in Inspect Unit.
        add(major, active_turn(unit, vars.cp_shop_slow_turn)
            and _ "Slowed: Movement and weapon damage are halved until the end of this turn."
            or _ "Slowed: Movement and weapon damage are halved through its next turn.")
    end
    if vars.cp_shop_slow_immune then
        add(other, active_turn(unit, vars.cp_shop_slow_immune)
            and _ "Immune to item Slow until the end of this turn."
            or _ "Immune to item Slow until the end of its next turn.")
    end
    if vars.cp_shop_pin_immune then
        add(other, active_turn(unit, vars.cp_shop_pin_immune)
            and _ "Immune to Pin until the end of this turn."
            or _ "Immune to Pin until the end of its next turn.")
    end
    if vars.cp_hero and not temporary_only then
        local safe = effects.recovery(unit)
        local outside = effects.outside_recovery(unit)
        local heal, cleanse = effects.ally_healing(unit)
        local crit = effects.crit_chance(unit)
        local moves = effects.kill_moves(unit)
        if safe > 0 then add(other, vformat(_ "Safe recovery: Recover $hp more HP when safe recovery applies.", { hp = safe })) end
        if outside > 0 then add(other, vformat(_ "Outside the fountain: Recover $hp HP at the start of its turn.", { hp = outside })) end
        if heal > 0 then
            local text = cleanse
                and _ "At the start of its turn, adjacent allied heroes and creeps recover $hp HP and lose Burn."
                or _ "At the start of its turn, adjacent allied heroes and creeps recover $hp HP."
            add(other, vformat(text, { hp = heal }))
        end
        if crit > 0 then
            add(other, vformat(_ "Item critical hit bonus: +$chance percentage points per strike.", { chance = crit }))
        end
        if moves > 0 then
            add(other, vformat(_ "Set remaining moves to $moves after a kill during this unit's attack, subject to movement limits. Kite and Momentum take priority.", { moves = moves }))
        end
    end
    return major, other
end

-- Synced callers may show this feedback, but visibility only controls local UI.
function status.announce_hit(unit, pin, daze)
    if not (pin or daze) then return end
    if not aura_view.visible(unit, wesnoth.interface.get_viewing_side()) then return end
    local caption = pin and (daze and _ "Pinned, Dazed" or _ "Pinned") or _ "Dazed"
    wesnoth.interface.float_label(unit.x, unit.y, caption, "255,190,115")
end

return status
