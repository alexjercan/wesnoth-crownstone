--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain "wesnoth-crownstone-pass"
local tags, units, actions = wml.tag, wesnoth.units, wesnoth.wml_actions
local traits = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local auras = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/combat_auras.lua")
local scoreboard = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/scoreboard.lua")
local shop_effects = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local control = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_control.lua")
local support = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_rework_support.lua")
local creeps = wesnoth.require("~add-ons/wesnoth-crownstone/lua/creeps.lua")
local rank = traits.rank
-- Objects from earlier versions that added effects only during combat.
local LEGACY_OBJECTS = { "cp_battle_effects", "cp_shock_strike" }
local directions = { "n", "ne", "se", "s", "sw", "nw" }
local combat = {}
local native_combat
-- A strike and all of its callbacks resolve inside one synced attack command.
local pending_strike_heal

local function rounded(value) return math.floor(value + 0.5) end
local function mobile(unit) return unit.variables.cp_hero or unit.variables.cp_lane end
local function distance(a, b) return wesnoth.map.distance_between(a.x, a.y, b.x, b.y) end

-- Remove state that is valid only during one combat. Variables only, unless a
-- legacy object is present: removing an object rebuilds the unit.
function combat.clear_combat_state(unit)
    auras.clear_snapshot(unit)
    unit.variables.cp_shock_chain = nil
    unit.variables.cp_steady_hits = nil
    unit.variables.cp_heavy_footing_used = nil
    unit.variables.cp_riposte_pending = nil
    unit.variables.cp_riposte_damage = nil
    unit.variables.cp_riposte_strikes_left = nil
    unit.variables.cp_guiding_used = nil
    unit.variables.cp_ember_brand_used = nil
    unit.variables.cp_fireburst_brand_used = nil
    unit.variables.cp_backdraft_used = nil
    unit.variables.cp_crossing_hit = nil
    unit.variables.cp_before_attack_moves = nil
    unit.variables.cp_shop_combat_kill = nil
    unit.variables.cp_shop_refund_target = nil
    local legacy = {}
    for object in wml.child_range(wml.get_child(unit.__cfg, "modifications") or {}, "object") do
        for _, id in ipairs(LEGACY_OBJECTS) do
            if object.id == id then legacy[#legacy + 1] = id end
        end
    end
    if not legacy[1] then return end
    local hp, moves, attacks = unit.hitpoints, unit.moves, unit.attacks_left
    local xp, max_xp, level = unit.experience, unit.max_experience, unit.level
    local resting, upkeep, halo = unit.resting, unit.upkeep, unit.halo
    for _, id in ipairs(legacy) do unit:remove_modifications { id = id } end
    unit.hitpoints, unit.moves, unit.attacks_left = hp, moves, attacks
    unit.experience, unit.max_experience, unit.level = xp, max_xp, level
    unit.resting, unit.upkeep, unit.halo = resting, upkeep, halo
    unit.variables.cp_battle_effects = nil
end

local function pair()
    local ctx = wesnoth.current.event_context
    return units.get(ctx.x1, ctx.y1), units.get(ctx.x2, ctx.y2)
end

local function restore_creep_weapon_art(unit)
    if not unit.variables.cp_lane then return end
    local attack = unit.attacks[1]
    -- Older saves can retain the generic attack ID, which cannot match the stock animation.
    if not attack or (attack.name ~= "impact" and attack.name ~= "pierce") then return end
    local weapon = wesnoth.unit_types[unit.type].attacks[1]
    attack.name, attack.description, attack.icon = weapon.name, weapon.description, weapon.icon
end

-- Freeze both combatants' aura values for this combat. The forecast before
-- this point used the same values from live positions.
function actions.cp_pre_attack()
    local attacker, defender = pair()
    if not attacker or not defender then return end
    combat.clear_combat_state(attacker)
    combat.clear_combat_state(defender)
    creeps.restore_level(attacker)
    creeps.restore_level(defender)
    creeps.remove_stock_special(attacker)
    creeps.remove_stock_special(defender)
    restore_creep_weapon_art(attacker)
    restore_creep_weapon_art(defender)
    attacker.variables.cp_before_attack_moves = attacker.moves
    if attacker.variables.cp_hero_rework and rank(attacker, "ghost_step") == 4 then
        attacker.variables.cp_ghost_revealed = true
    end
    auras.snapshot(attacker, traits.auras(attacker))
    auras.snapshot(defender, traits.auras(defender))
end

-- The engine rebuilds the battle context after each event, so the next
-- strike reads the new streak through the Shock special.
local function shock_effect(unit, chain)
    unit.variables.cp_shock_chain = chain > 0 and chain or nil
end

local function event_weapon_index(unit, tag)
    local weapon = wml.get_child(wesnoth.current.event_context, tag)
    if not weapon then return nil end
    for i, attack in ipairs(unit.attacks) do
        if tostring(attack.name) == tostring(weapon.name) then return i end
    end
    for i, attack in ipairs(unit.attacks) do
        if attack.range == weapon.range and attack.type == weapon.type then return i end
    end
end

function actions.cp_record_combat_xp()
    local attacker, defender = pair()
    if attacker and defender then
        native_combat = { attacker.id, defender.id, attacker.level, defender.level }
        if (attacker.variables.cp_hero_rework and rank(attacker, "riposte") > 0)
            or (defender.variables.cp_hero_rework and rank(defender, "riposte") > 0) then
            local a = event_weapon_index(attacker, "weapon")
            local d = event_weapon_index(defender, "second_weapon")
            if a then
                local _, _, aw, dw = wesnoth.simulate_combat(attacker, a, defender, d)
                attacker.variables.cp_riposte_strikes_left = aw.num_blows
                defender.variables.cp_riposte_strikes_left = d and dw.num_blows or 0
            end
        end
    end
end

local function show_native_awards(attacker, defender)
    local started = native_combat
    native_combat = nil
    if not started then return end
    if attacker and attacker.id ~= started[1] then attacker = nil end
    if defender and defender.id ~= started[2] then defender = nil end
    local rate = wesnoth.game_config.combat_experience
    local function show(unit, opponent, level)
        if not unit then return end
        if unit.id == started.event_killer then
            -- harm() paid kill XP. The engine still adds fight XP after attack end.
            unit.experience = unit.experience - rate * level
            return
        end
        -- Wesnoth adds this XP after attack end, before the pre advance event.
        local amount = opponent and opponent.hitpoints <= 0 and progression.kill_xp(opponent.level) or rate * level
        progression.show_xp(unit, amount)
    end
    show(attacker, defender, started[4])
    show(defender, attacker, started[3])
end

local CINDERFIELDS = "cp_cinderfields"
local CINDERFIELD_MARKER = "cp_cinderfield_marker"

local function update_cinderfield_marker(fields, x, y)
    for _, field in ipairs(fields) do
        if field.x == x and field.y == y then
            for _, item in ipairs(wesnoth.interface.get_items(x, y)) do
                if item.name == CINDERFIELD_MARKER then return end
            end
            -- Use an image, not a halo. Wesnoth hides hex item images in viewer fog.
            actions.item { x = x, y = y, name = CINDERFIELD_MARKER, image = "scenery/fire4.png",
                visible_in_fog = false, redraw = false }
            return
        end
    end
    wesnoth.interface.remove_item(x, y, CINDERFIELD_MARKER)
end

local function leave_cinderfield()
    local field = native_combat and native_combat.cinderfield
    if not field then return end
    local fields = wml.array_access.get(CINDERFIELDS)
    fields[#fields + 1] = field
    wml.array_access.set(CINDERFIELDS, fields)
    update_cinderfield_marker(fields, field.x, field.y)
end

-- Wesnoth applies native drain after the hit callbacks. Sample it before
-- the next hit's effects (add back that strike if it hit the previous source).
function combat.finish_strike_healing(victim, damage)
    local pending = pending_strike_heal
    pending_strike_heal = nil
    if not pending then return end
    local source = units.get(pending.id)
    if not source then return end
    local next_strike = victim and victim.id == pending.id and (damage or 0) or 0
    local gained = source.hitpoints + next_strike - pending.hp
    scoreboard.heal(source, gained)
    -- Wesnoth already draws the green drain number during the strike, but
    -- does not play the healed animation or its stock sound for drain.
    if gained > 0 and pending.item_drain and combat.item_feedback_visible(source) then
        actions.sound { name = "heal.wav" }
    end
end

function actions.cp_measure_strike_healing(cfg)
    local source, target = pair()
    if not cfg.initiating then source, target = target, source end
    if source and target and source.variables.cp_hero and source.hitpoints > 0 then
        pending_strike_heal = {
            id = source.id, hp = source.hitpoints,
            item_drain = mobile(target) and not target.status.undrainable and shop_effects.vampirism(source) > 0,
        }
    end
end

function actions.cp_attack_end()
    combat.finish_strike_healing()
    local attacker, defender = pair()
    control.finish(attacker, defender)
    if native_combat and defender and defender.hitpoints > 0 and defender.variables.cp_hero_rework then
        local shield = rank(defender, "shield_lock")
        if shield > 0 and defender.variables.cp_shield_lock_turn ~= wesnoth.current.turn then
            defender.variables.cp_shield_lock_turn = wesnoth.current.turn
            support.grant(defender, 2 * shield, defender.side)
        end
    end
    leave_cinderfield()
    show_native_awards(attacker, defender)
    if defender then combat.clear_combat_state(defender) end
    if not attacker then return end
    local saved = attacker.variables.cp_before_attack_moves
    local combat_kill = attacker.variables.cp_shop_combat_kill
    local revised = attacker.variables.cp_hero_rework
    if defender then defender.variables.cp_pinpoint_ready = nil end
    attacker.variables.cp_pinpoint_ready = nil
    combat.clear_combat_state(attacker)
    if not saved or attacker.hitpoints <= 0 then return end
    local primary_kill = defender and defender.hitpoints <= 0
    if revised and primary_kill then attacker.variables.cp_rework_native_target = defender.id end
    local kite, footwork = rank(attacker, "kite"), rank(attacker, "fleet_footwork")
    if kite > 0 then
        attacker.moves = revised and math.min(attacker.max_moves, kite) or saved + kite
    elseif footwork > 0 and primary_kill then
        attacker.moves = footwork
    end
    local kill_moves = shop_effects.kill_moves(attacker)
    -- Kite fixes its own movement budget instead of stacking with the item.
    if kill_moves > 0 and not (revised and kite > 0) then
        if primary_kill then
            -- A native kill fires die after attack end. Let Momentum take priority.
            attacker.variables.cp_shop_refund_target = defender.id
        elseif combat_kill == "item" then
            attacker.moves = math.min(attacker.max_moves, kill_moves)
        end
    end
    combat.cap_frozen_moves(attacker)
    control.cap_pin_moves(attacker, saved)
end

function combat.shop_kill(killer, victim, used_momentum)
    if killer.variables.cp_shop_refund_target == victim.id then
        killer.variables.cp_shop_refund_target = nil
        local kill_moves = shop_effects.kill_moves(killer)
        if kill_moves > 0 and not used_momentum then
            killer.moves = math.min(killer.max_moves, kill_moves)
        end
    elseif killer.variables.cp_before_attack_moves and shop_effects.kill_moves(killer) > 0 then
        -- A Lua critical hit or secondary hit can kill before attack end.
        if used_momentum then killer.variables.cp_shop_combat_kill = "momentum"
        elseif not killer.variables.cp_shop_combat_kill then killer.variables.cp_shop_combat_kill = "item" end
    end
end

-- Low flames at the feet. See images/effects/generate_effects.py.
local BURN_HALO = "effects/burn-flame-1.png:140,effects/burn-flame-2.png:140,effects/burn-flame-3.png:140"
-- Saved games from earlier versions can still show this halo.
local LEGACY_BURN_HALO = "halo/fire-aura.png~SCALE(62,62)"
combat.BURN_HALO = BURN_HALO

-- The side whose view the animations must respect, or nil for full vision.
local function viewer()
    local side, full = wesnoth.interface.get_viewing_side()
    if full or not side or side <= 0 then return nil end
    return side
end

local function sees(side, unit)
    return not side or unit:matches { tags.filter_vision { side = side, visible = true } }
end

function combat.item_feedback_visible(unit)
    local side = wesnoth.interface.get_viewing_side()
    if unit.hidden then return false end
    if not side or side <= 0 then return true end
    return not wesnoth.sides.is_shrouded(side, unit.x, unit.y) and sees(side, unit)
end

-- Return whether the side may see the unit react, and the origin that the
-- side may see. A fogged or shrouded origin, or a hidden unit on it, gives no
-- origin, so a flight cannot show where a hidden attacker stands.
function combat.visual_origin(side, unit, origin)
    if not sees(side, unit) then return false end
    if not origin or not side then return true, origin end
    if wesnoth.sides.is_fogged(side, origin.x, origin.y) or wesnoth.sides.is_shrouded(side, origin.x, origin.y) then
        return true
    end
    local emitter = units.get(origin.x, origin.y)
    if emitter and not sees(side, emitter) then return true end
    return true, origin
end

function combat.clear_burn(unit)
    local previous = unit.variables.cp_burn_previous_halo
    if previous ~= nil and (unit.halo == BURN_HALO or unit.halo == LEGACY_BURN_HALO) then unit.halo = previous end
    unit.variables.cp_burn_previous_halo = nil
    unit.variables.cp_burn_turns = nil
    unit.variables.cp_burn_source = nil
    unit.variables.cp_burn_damage = nil
end

local function apply_burn(target, source, turns, damage)
    if target.variables.cp_burn_previous_halo == nil then
        target.variables.cp_burn_previous_halo = target.halo or ""
    end
    target.halo = BURN_HALO
    target.variables.cp_burn_turns = turns or rank(source, "ember_trail") + 1
    target.variables.cp_burn_damage = damage
    target.variables.cp_burn_source = source.id
end

local DAMAGE_COLOR = { 255, 104, 79 }

local function damage_feedback(flag, color)
    return function(unit, amount)
        if not sees(viewer(), unit) then return end
        local animator = units.create_animator()
        animator:add(unit, flag, "hit", { text = "-" .. amount, color = color, with_bars = true })
        animator:run()
    end
end

local show_burn = damage_feedback("cp_burn_pulse", { 255, 125, 45 })
local show_ember_brand = damage_feedback("cp_burn_pulse", DAMAGE_COLOR)
local show_cinderfield_hit = show_ember_brand
local show_backdraft = damage_feedback("cp_backdraft_hit", DAMAGE_COLOR)
local show_cold_snap = damage_feedback("cp_cold_snap_hit", DAMAGE_COLOR)

local STAIN = "effects/critical-stain.png"
local STAIN_KEY = "cp_critical_stains"

function combat.expire_stains(turn)
    local stains = wml.array_access.get(STAIN_KEY)
    if not stains[1] then return end
    local remaining = {}
    for _, mark in ipairs(stains) do
        if mark.expires <= turn then
            actions.remove_item { x = mark.x, y = mark.y, image = STAIN }
        else
            remaining[#remaining + 1] = mark
        end
    end
    wml.array_access.set(STAIN_KEY, remaining)
end

local DAMAGE_COLOR = { 255, 104, 79 }

local function show_martial_pulse(unit, flag, text, color)
    if not sees(viewer(), unit) then return end
    local animator = units.create_animator()
    animator:add(unit, flag, "hit", { text = text, color = color, with_bars = true })
    animator:run()
end

local function show_critical(target, number, revised, item_only)
    if target.race == "human" then
        local stains = wml.array_access.get(STAIN_KEY)
        local mark
        for _, entry in ipairs(stains) do
            if entry.x == target.x and entry.y == target.y then mark = entry; break end
        end
        if not mark then
            mark = { x = target.x, y = target.y }
            stains[#stains + 1] = mark
            actions.item { x = target.x, y = target.y, image = STAIN, visible_in_fog = false, redraw = false }
        end
        mark.expires = wesnoth.current.turn + 3
        wml.array_access.set(STAIN_KEY, stains)
    end

    if item_only then
        if not combat.item_feedback_visible(target) then return end
    elseif not sees(viewer(), target) then return end
    local caption = revised and not number and _ "Critical!" or _ "Critical x2!"
    -- The native strike number is already on screen. Show only extra HP lost.
    local label = number and (item_only and string.format(tostring(_ "-%d bonus"), number)
        or revised and string.format(tostring(_ "-%d extra"), number) or "-" .. number)
    if target.hitpoints > 0 and mobile(target) then
        local animator = units.create_animator()
        animator:add(target, "cp_critical_pulse", "hit", { text = caption, color = DAMAGE_COLOR, with_bars = true })
        animator:run()
        if label then
            animator = units.create_animator()
            animator:add(target, "cp_critical_extra", "hit", { text = label, color = DAMAGE_COLOR, with_bars = true })
            animator:run()
        end
    else
        if (revised or item_only) and label then caption = tostring(caption) .. "\n" .. label end
        actions.floating_text { x = target.x, y = target.y, text = caption, color = "255,104,79" }
    end
end

local function harm(unit, amount, source, absent_source_id, show_hit)
    if not unit or unit.hitpoints <= 0 or amount <= 0 or unit.status.invulnerable then return end
    local actual = math.min(unit.hitpoints, amount)
    scoreboard.damage(source, unit, actual, absent_source_id)
    -- Keep the target on the map while the number plays, even on a kill.
    if show_hit then show_hit(unit, actual) end
    -- The stored source ID belongs to a hero: only Burn and Cinderfield
    -- provide one, so their delayed damage still counts after the caster dies.
    if unit.variables.cp_hero and (absent_source_id or (source and source.variables.cp_hero)) then
        unit.variables.cp_took_damage = true
    end
    if unit.hitpoints > amount then
        unit.hitpoints = unit.hitpoints - amount
        support.spend(unit, amount)
    else
        local hero_source = source and source.variables.cp_hero
        if hero_source then
            creeps.restore_level(unit)
            local amount = progression.kill_xp(unit.level)
            source.experience = source.experience + amount
            progression.show_xp(source, amount)
            if native_combat and ((native_combat[1] == source.id and native_combat[2] == unit.id)
                or (native_combat[2] == source.id and native_combat[1] == unit.id)) then
                native_combat.event_killer = source.id
            end
        end
        local cfg = { id = unit.id, fire_event = true }
        if source then cfg[#cfg + 1] = tags.secondary_unit { id = source.id } end
        actions.kill(cfg)
        -- When a combat is active, its native advancement check runs after all strikes.
        if hero_source and not native_combat and units.get(source.id) then progression.advance(source) end
    end
end

function actions.cp_consume_cinderfield()
    local ctx = wesnoth.current.event_context
    local unit = units.get(ctx.x1, ctx.y1)
    if not unit or not mobile(unit) or unit.status.invulnerable then actions.allow_undo {}; return end
    local fields = wml.array_access.get(CINDERFIELDS)
    local index
    for i, field in ipairs(fields) do
        if unit.x == field.x and unit.y == field.y and wesnoth.sides.is_enemy(unit.side, field.side)
            and (not index or field.damage > fields[index].damage) then index = i end
    end
    if not index then actions.allow_undo {}; return end
    local field = table.remove(fields, index)
    wml.array_access.set(CINDERFIELDS, fields)
    update_cinderfield_marker(fields, field.x, field.y)
    actions.disallow_undo {}
    local amount = rounded(field.damage * (100 - unit:resistance_against("fire", false)) / 100)
    harm(unit, amount, units.get(field.source), field.source, show_cinderfield_hit)
end

local function cold_marks(unit)
    local value = unit.variables.cp_cold_snap
    if not value then return {} end
    local marks = {}
    for mark in wml.child_range(value, "mark") do marks[#marks + 1] = mark end
    return marks
end

local function save_cold_marks(unit, marks)
    local value = {}
    for _, mark in ipairs(marks) do value[#value + 1] = tags.mark(mark) end
    unit.variables.cp_cold_snap = #value > 0 and value or nil
end

local function clear_guiding(unit)
    unit.variables.cp_guiding_source = nil
    unit.variables.cp_guiding_side = nil
    unit.variables.cp_guiding_bonus = nil
end

local function clear_frozen_crossing(unit)
    unit.variables.cp_frozen_crossing = nil
    unit.variables.cp_frozen_move_limit = nil
    unit.variables.cp_frozen_moves_lost = nil
end

function combat.clear_rework_debuffs(unit)
    clear_frozen_crossing(unit)
    unit.variables.cp_cold_snap = nil
    clear_guiding(unit)
end

function combat.refresh_rework_control(side)
    local fields = wml.array_access.get(CINDERFIELDS)
    local remaining = {}
    for _, field in ipairs(fields) do if field.side ~= side then remaining[#remaining + 1] = field end end
    if #remaining ~= #fields then wml.array_access.set(CINDERFIELDS, remaining) end
    for _, field in ipairs(fields) do update_cinderfield_marker(remaining, field.x, field.y) end
    for _, unit in ipairs(units.find_on_map {}) do
        if unit.variables.cp_cold_snap then
            local keep = {}
            for _, mark in ipairs(cold_marks(unit)) do
                if mark.side ~= side then keep[#keep + 1] = mark end
            end
            save_cold_marks(unit, keep)
        end
        if unit.variables.cp_guiding_side == side then clear_guiding(unit) end
        if unit.side == side and unit.variables.cp_hero_rework and rank(unit, "pinpoint_throw") > 0 then
            local threatened = false
            for _, nearby in ipairs(units.find_on_map { tags.filter_adjacent { id = unit.id } }) do
                if wesnoth.sides.is_enemy(side, nearby.side) then threatened = true; break end
            end
            unit.variables.cp_pinpoint_ready = not threatened or nil
        end
    end
end

function combat.apply_frozen_moves(side)
    for _, unit in ipairs(units.find_on_map { side = side }) do
        local frozen = unit.variables.cp_frozen_crossing
        if frozen and not unit.variables.cp_frozen_move_limit then
            local limit = math.max(1, unit.moves - frozen)
            unit.variables.cp_frozen_move_limit = limit
            unit.variables.cp_frozen_moves_lost = math.max(0, unit.moves - limit)
            unit.moves = math.min(unit.moves, limit)
        end
    end
end

function combat.cap_frozen_moves(unit)
    local limit = unit.variables.cp_frozen_move_limit
    if limit then unit.moves = math.min(unit.moves, limit) end
end

function combat.end_rework_control(side)
    for _, unit in ipairs(units.find_on_map { side = side }) do
        clear_frozen_crossing(unit)
        unit.variables.cp_pinpoint_ready = nil
    end
end

function combat.rework_strike(source, victim, hit, initiating)
    if not source or not victim then return end
    if initiating then
        source.variables.cp_pinpoint_ready = nil
        if hit and victim.variables.cp_hero_rework and rank(victim, "heavy_footing") > 0 then
            local weapon = wml.get_child(wesnoth.current.event_context, "weapon")
            if weapon and (weapon.type == "blade" or weapon.type == "pierce" or weapon.type == "impact") then
                victim.variables.cp_heavy_footing_used = true
            end
        end
    end
    local guiding_side = victim.variables.cp_guiding_side
    if guiding_side and source.variables.cp_hero and source.id ~= victim.variables.cp_guiding_source
        and not wesnoth.sides.is_enemy(source.side, guiding_side) then clear_guiding(victim) end
    if hit and initiating and source.variables.cp_hero_rework and mobile(victim)
        and victim.hitpoints > 0 and not source.variables.cp_guiding_used then
        local guiding = rank(source, "guiding_light")
        if guiding > 0 then
            source.variables.cp_guiding_used = true
            if guiding * 5 >= (victim.variables.cp_guiding_bonus or 0) then
                victim.variables.cp_guiding_side = source.side
                victim.variables.cp_guiding_source = source.id
                victim.variables.cp_guiding_bonus = guiding * 5
                local side = viewer()
                if (not side or not wesnoth.sides.is_enemy(side, source.side)) and sees(side, victim) then
                    wesnoth.interface.float_label(victim.x, victim.y, _ "Guiding Light: Marked", "255,220,130")
                end
            end
        end
    end
    local function earn(unit)
        unit.variables.cp_riposte_damage = (unit.variables.cp_riposte_damage or 0) + rank(unit, "riposte")
        if (unit.variables.cp_riposte_strikes_left or 0) > 0 then
            show_martial_pulse(unit, "cp_riposte_ready", _ "Riposte!", { 170, 223, 255 })
        end
    end
    local left = source.variables.cp_riposte_strikes_left
    if left == nil then return end
    source.variables.cp_riposte_strikes_left = math.max(0, left - 1)
    if victim.variables.cp_riposte_pending then
        if not hit then earn(victim) end
        victim.variables.cp_riposte_pending = nil
    end
    if hit and source.variables.cp_hero_rework and rank(source, "riposte") > 0 then
        if (victim.variables.cp_riposte_strikes_left or 0) == 0 then
            earn(source)
        else
            source.variables.cp_riposte_pending = true
        end
    end
end

function combat.direct_rework_hit(source, victim, damage, initiating, weapon_type)
    if not source or not victim or not damage then return end
    if source.variables.cp_hero_rework and initiating and native_combat and source.id == native_combat[1]
        and source.variables.cp_cinder_turn ~= wesnoth.current.turn then
        local cinder = rank(source, "cinderfield")
        if cinder > 0 then
            native_combat.cinderfield = { side = source.side, source = source.id,
                damage = 2 * cinder, x = victim.x, y = victim.y }
            source.variables.cp_cinder_turn = wesnoth.current.turn
        end
    end
    if not mobile(victim) or victim.hitpoints <= 0 then return end
    local marks = cold_marks(victim)
    local strongest
    for _, mark in ipairs(marks) do
        if source.id ~= mark.source and not wesnoth.sides.is_enemy(source.side, mark.side)
            and (not strongest or mark.damage > strongest.damage
                or (mark.damage == strongest.damage and mark.source < strongest.source)) then
            strongest = mark
        end
    end
    if strongest then
        local amount = rounded(strongest.damage * (100 - victim:resistance_against("cold", not initiating)) / 100)
        harm(victim, amount, source, nil, show_cold_snap)
        if not victim.valid or victim.hitpoints <= 0 then return end
    end
    if not source.variables.cp_hero_rework or weapon_type ~= "cold" then return end
    if initiating then
        local crossing = rank(source, "frozen_crossing")
        if crossing > 0 and not source.variables.cp_crossing_hit then
            source.variables.cp_crossing_hit = true
            if not victim.variables.cp_frozen_crossing then victim.variables.cp_frozen_crossing = crossing end
        end
    end
    local cold = rank(source, "cold_snap")
    if cold > 0 then
        local index = #marks + 1
        for i, mark in ipairs(marks) do
            if mark.source == source.id then index = i; break end
        end
        marks[index] = { source = source.id, side = source.side, damage = cold }
        save_cold_marks(victim, marks)
    end
end

function combat.burn_turn(side)
    local cleansed = {}
    for _, unit in ipairs(units.find_on_map { side = side }) do
        local duration = unit.variables.cp_burn_turns
        if duration and duration > 0 then
            local _, cleanse = traits.restoration(unit, side)
            if cleanse then duration = 0 else duration = duration - 1 end
            local source_id = unit.variables.cp_burn_source
            local source = source_id and units.get(source_id)
            -- Only Ember Brand stores explicit damage; legacy burns use 2.
            local brand_damage = unit.variables.cp_burn_damage
            if duration > 0 then unit.variables.cp_burn_turns = duration else combat.clear_burn(unit) end
            if cleanse then
                cleansed[unit.id] = true
            else
                harm(unit, brand_damage or 2, source, source_id, brand_damage and show_ember_brand or show_burn)
            end
        end
    end
    return cleansed
end

local function self_heal(hero, amount)
    local before = hero.hitpoints
    hero.hitpoints = math.min(hero.max_hitpoints, before + amount)
    local gained = hero.hitpoints - before
    scoreboard.heal(hero, gained)
    return gained
end

local function show_second_wind(unit, gained)
    if gained <= 0 or not sees(viewer(), unit) then return end
    local animator = units.create_animator()
    animator:add(unit, "healed", "hit", { value = gained, text = "+" .. gained, color = { 0, 255, 0 },
        with_bars = true })
    animator:run()
end

function combat.momentum(killer, victim)
    if not killer or killer.side ~= wesnoth.current.side or not mobile(victim)
        or killer.hitpoints <= 0 then return end
    local purchased = rank(killer, "momentum")
    local turn = wesnoth.current.turn
    local revised = killer.variables.cp_hero_rework
    if revised then
        local native = killer.variables.cp_rework_native_target == victim.id
        if native then killer.variables.cp_rework_native_target = nil end
        if not native and killer.variables.cp_before_attack_moves == nil then return end
        local second_wind = rank(killer, "second_wind")
        if second_wind > 0 and killer.variables.cp_second_wind_turn ~= turn then
            killer.variables.cp_second_wind_turn = turn
            show_second_wind(killer, self_heal(killer, 2 * second_wind))
        end
    end
    if purchased == 0 then return end
    local used = killer.variables.cp_momentum_turn == turn and killer.variables.cp_momentum_used or 0
    if used >= (revised and purchased or math.min(purchased, 4)) then return end
    used = used + 1
    killer.variables.cp_momentum_turn, killer.variables.cp_momentum_used = turn, used
    killer.moves = purchased == 5 and killer.max_moves or math.max(1, killer.max_moves // 2 ^ used)
    killer.attacks_left = 1
    return revised and purchased or nil, true
end

local function enemies(source)
    local result = {}
    for _, unit in ipairs(units.find_on_map {}) do
        if mobile(unit) and unit.hitpoints > 0 and not unit.status.invulnerable
            and wesnoth.sides.is_enemy(source.side, unit.side) then result[#result + 1] = unit end
    end
    table.sort(result, function(a, b) return a.x == b.x and a.y < b.y or a.x < b.x end)
    return result
end

-- Pixel offset of one hex step at zoom 1.
local HEX_PIXELS = {
    n = { 0, -72 }, ne = { 54, -36 }, se = { 54, 36 }, s = { 0, 72 }, sw = { -54, 36 }, nw = { -54, -36 },
}
-- Paths from the struck unit back to the origin. The index is the animation
-- value in units/00_pulse_animations.cfg: 1-6 one step, 7-12 two steps in a
-- line, 13-18 one step and then the next direction clockwise.
local FLIGHTS = {}
for i, dir in ipairs(directions) do
    FLIGHTS[i] = { dir }
    FLIGHTS[6 + i] = { dir, dir }
    FLIGHTS[12 + i] = { dir, directions[i % 6 + 1] }
end
combat.FLIGHTS = FLIGHTS

-- Return the pixel offset from the struck hex to the origin of a flight.
function combat.flight_offset(value)
    local x, y = 0, 0
    for _, dir in ipairs(FLIGHTS[value]) do x, y = x + HEX_PIXELS[dir][1], y + HEX_PIXELS[dir][2] end
    return x, y
end

-- Return the flight value from ORIGIN to UNIT, or nil if it is too far.
function combat.flight_value(unit, origin, limit)
    for value = 1, limit or #FLIGHTS do
        local x, y = unit.x, unit.y
        for _, dir in ipairs(FLIGHTS[value]) do
            local loc = wesnoth.map.get_direction(x, y, dir)
            x, y = loc.x or loc[1], loc.y or loc[2]
        end
        if x == origin.x and y == origin.y then return value end
    end
end

local function damage_label(unit, amount)
    return { text = "-" .. math.min(unit.hitpoints, amount), color = DAMAGE_COLOR, with_bars = true }
end

-- Show all secondary hits of one strike in one animator run. This only reads
-- state: splash() applies the damage afterwards in the original order.
-- STYLE.hit is the reaction, STYLE.flight a projectile from the source,
-- STYLE.source the attacker's motion and STYLE.core a burst on the target.
local function show_hits(source, target, hits, style)
    local side, shown = viewer(), {}
    local animator, any = units.create_animator(), false
    for i, hit in ipairs(hits) do
        local unit, amount = hit.unit, hit.amount
        shown[i] = math.min(unit.hitpoints, amount)
        local visible, origin = combat.visual_origin(side, unit, style.flight and source or nil)
        if amount > 0 and visible then
            local cfg = damage_label(unit, amount)
            local flag = style.hit
            if origin and (not style.source_flanks or distance(source, unit) > 1) then
                cfg.value = combat.flight_value(unit, origin)
                if cfg.value then flag = style.flight end
            end
            animator:add(unit, flag, "hit", cfg)
            any = true
        end
    end
    if (any or style.source_flanks) and style.source and source.hitpoints > 0 and sees(side, source) then
        animator:add(source, style.source, "hit", {})
        any = true
    end
    if not any then return shown end
    if style.core and target.hitpoints > 0 and sees(side, target) then animator:add(target, style.core, "hit", {}) end
    animator:run()
    return shown
end

local function splash(source, target, damage, type_id, reach, style, extra, on_surviving_hit)
    local target_id = target.id
    local function amount(unit, scale)
        return rounded((damage * scale + (extra or 0)) * (100 - unit:resistance_against(type_id, false)) / 100)
    end
    local hits = {}
    for _, unit in ipairs(enemies(source)) do
        if unit.id ~= target_id then
            local scale = reach(unit)
            if scale and scale > 0 then hits[#hits + 1] = { unit = unit, scale = scale, amount = amount(unit, scale) } end
        end
    end
    local batch = hits
    if style.actual then
        -- Batch through the first possible kill. Later targets may lose a
        -- resistance aura when that kill resolves; do not preview their HP loss.
        batch = {}
        for _, hit in ipairs(hits) do
            batch[#batch + 1] = hit
            if hit.amount >= hit.unit.hitpoints then break end
        end
    end
    local shown = show_hits(source, target, batch, style)
    local damaged = false
    for i, hit in ipairs(hits) do
        local unit = hit.unit
        if unit.valid then
            -- An aura source that died earlier in this loop can change the amount.
            local fresh = amount(unit, hit.scale)
            local inflicted = math.min(unit.hitpoints, fresh)
            if style.actual and not shown[i] then
                show_hits(source, target, { { unit = unit, amount = fresh } },
                    { hit = style.hit, flight = style.flight, source_flanks = style.source_flanks })
            elseif fresh > 0 and inflicted ~= shown[i] and unit.hitpoints > 0 and combat.visual_origin(viewer(), unit) then
                actions.floating_text { x = unit.x, y = unit.y, text = "-" .. inflicted, color = "255,104,79" }
            end
            if inflicted > 0 and not unit.status.invulnerable then
                damaged = true
                harm(unit, fresh, source)
                if on_surviving_hit and unit.valid and unit.hitpoints > 0 then on_surviving_hit(unit) end
            end
        end
    end
    return damaged
end

local function show_hop(unit, origin, amount)
    if amount <= 0 then return end
    local visible, seen = combat.visual_origin(viewer(), unit, origin)
    if not visible then return end
    local cfg = damage_label(unit, amount)
    cfg.value = seen and combat.flight_value(unit, seen, 6)
    local animator = units.create_animator()
    animator:add(unit, cfg.value and "cp_chain_hop" or "cp_cleave_impact", "hit", cfg)
    animator:run()
end

-- Each hop depends on the previous kill, so the hops stay one at a time.
local function chain(source, target, damage, hops)
    local previous = { x = target.x, y = target.y }
    local revised = source.variables.cp_hero_rework
    for _ = 1, hops do
        local next_unit, candidates = nil, {}
        for _, unit in ipairs(enemies(source)) do
            if distance(previous, unit) == 1 then
                if revised then
                    candidates[#candidates + 1] = unit
                else
                    next_unit = unit
                    break
                end
            end
        end
        if revised and #candidates > 0 then next_unit = candidates[#candidates == 1 and 1 or mathx.random(#candidates)] end
        if not next_unit then return end
        local raw = revised and damage / 2 or damage
        local amount = rounded(raw * (100 - next_unit:resistance_against("pierce", false)) / 100)
        show_hop(next_unit, previous, amount)
        previous = { x = next_unit.x, y = next_unit.y }
        harm(next_unit, amount, source)
    end
end

local FAN = { hit = "cp_cleave_impact", flight = "cp_fan_flight", source = "cp_fan_release", actual = true }
local REVISED_FAN = { hit = FAN.hit, flight = FAN.flight, source = "cp_fan_spread", actual = true, source_flanks = true }
local SWEEP = { hit = "cp_sweep_hit", source = "cp_cleave_arc", actual = true }
local FIREBURST = { hit = "cp_fireburst_hit", core = "cp_fireburst_core" }
local AFTERSHOCK = { hit = "cp_aftershock_hit" }

local function forward_flanks(source, target)
    local direction = wesnoth.map.get_relative_dir(source.x, source.y, target.x, target.y)
    for i, current in ipairs(directions) do
        if current == direction then return directions[(i - 2) % 6 + 1], current, directions[i % 6 + 1] end
    end
end

local function revised_fan(source, target, raw, level)
    local left, front, right = forward_flanks(source, target)
    local ring = {}
    if left and level == 5 then
        local function mark(first, second)
            local step = wesnoth.map.get_direction(source.x, source.y, first)
            local tile = wesnoth.map.get_direction(step.x, step.y, second)
            ring[tile.x .. ":" .. tile.y] = true
        end
        mark(left, left)
        mark(left, front)
        mark(front, front)
        mark(right, front)
        mark(right, right)
    end
    splash(source, target, raw, "pierce", function(unit)
        if distance(source, unit) == 1 then
            local direction = wesnoth.map.get_relative_dir(source.x, source.y, unit.x, unit.y)
            if direction == left or direction == right then return math.min(level, 4) / 4 end
        elseif ring[unit.x .. ":" .. unit.y] then
            return 0.5
        end
    end, REVISED_FAN)
end

local function fan(source, target, damage, level)
    local allowed = {}
    local facing = wesnoth.map.get_relative_dir(source.x, source.y, target.x, target.y)
    for i, dir in ipairs(directions) do
        if dir == facing then
            allowed[dir] = true
            allowed[directions[(i - 2) % 6 + 1]] = true
            allowed[directions[i % 6 + 1]] = true
            break
        end
    end
    splash(source, target, damage, "pierce", function(unit)
        local d = distance(source, unit)
        if d == 1 and level >= 4 then return 1 end
        if d <= (level == 5 and 2 or 1)
            and allowed[wesnoth.map.get_relative_dir(source.x, source.y, unit.x, unit.y)] then
            return ({ 0.5, 0.75, 1, 1, 1 })[level]
        end
    end, FAN)
end

local function missed_javelin_fan(source, target)
    if not source or not target or source.type ~= "CP_Hero_Javelineer" or not source.variables.cp_hero_rework then return end
    local level = rank(source, "javelin_fan")
    if level == 0 then return end
    local a = event_weapon_index(source, "weapon")
    if not a or source.attacks[a].name ~= "javelin" then return end
    local d = event_weapon_index(target, "second_weapon")
    local _, _, weapon = wesnoth.simulate_combat(source, a, target, d)
    local resistance = target:resistance_against("pierce", false)
    local raw = resistance < 100 and weapon.damage * 100 / (100 - resistance) or source.attacks[a].damage
    revised_fan(source, target, raw, level)
end

function actions.cp_offensive_miss()
    local attacker, defender = pair()
    missed_javelin_fan(attacker, defender)
    combat.rework_strike(attacker, defender, false, true)
    if attacker then
        shock_effect(attacker, 0)
        attacker.variables.cp_steady_hits = nil
    end
end

function actions.cp_defensive_miss()
    local attacker, defender = pair()
    combat.rework_strike(defender, attacker, false, false)
    if defender and defender.variables.cp_hero_rework then
        shock_effect(defender, 0)
        defender.variables.cp_steady_hits = nil
    end
end

function combat.critical_chance(source, initiating)
    local level = source.type == "CP_Hero_Duelist" and rank(source, "critical_strike") or 0
    local rework = source.variables.cp_hero_rework
    if level == 5 and not rework then return initiating and 100 or 0, level, rework end
    local chance = shop_effects.crit_chance(source) + ((rework or initiating) and 10 * level or 0)
    return math.min(100, chance), level, rework
end

local function critical_hit(source, target, damage, initiating)
    if not source or not target or not source.variables.cp_hero or not damage or damage <= 0
        or target.status.invulnerable then return end
    local chance, level, rework = combat.critical_chance(source, initiating)
    if level == 5 and not rework then
        if initiating then show_critical(target) end
        return
    end
    local native_lethal = target.hitpoints <= 0
    -- Revised Critical Strike rolls even when the native strike already kills.
    -- Keep native kill handling and do not apply or credit the damage again.
    if native_lethal and not (rework and level > 0) then return end
    if chance == 0 or mathx.random(100) > chance then return end
    local revised_crit = rework and level > 0
    if native_lethal then
        show_critical(target, nil, revised_crit)
        return
    end
    if target.hitpoints <= damage then
        local retreat = initiating and rank(source, "fleet_footwork") or 0
        if retreat > 0 then source.moves = retreat end
        -- A kill inside the hit event skips the engine's pending drain heal.
        -- The native strike was nonlethal, so the damage here is not overkill.
        if mobile(target) and not target.status.undrainable then
            local heal = damage * shop_effects.vampirism(source) // 100
            if heal > 0 then
                local gained = self_heal(source, heal)
                -- The engine drew the drain number before the hit callback.
                if gained > 0 and combat.item_feedback_visible(source) then actions.sound { name = "heal.wav" } end
            end
        end
    end
    show_critical(target, math.min(target.hitpoints, damage), revised_crit, level == 0)
    harm(target, damage, source)
end

local function apply_ember_brand(source, target, rank)
    apply_burn(target, source, rank == 1 and 1 or 2, math.max(3, rank + 1))
end

local function ember_brand(source, target)
    local brand = rank(source, "ember_brand")
    if brand == 0 or source.variables.cp_ember_brand_used or not mobile(target) then return end
    source.variables.cp_ember_brand_used = true
    if target.hitpoints > 0 then
        apply_ember_brand(source, target, brand)
    end
end

function combat.retaliation_hit(source, target, damage, range)
    if source and source.variables.cp_hero_rework then
        if rank(source, "steady_aim") > 0 then
            source.variables.cp_steady_hits = (source.variables.cp_steady_hits or 0) + 1
        end
        if rank(source, "shock") > 0 then shock_effect(source, (source.variables.cp_shock_chain or 0) + 1) end
        if source.type == "CP_Hero_Pyromancer" and target and (damage or 0) > 0 then ember_brand(source, target) end
    end
    if range == "ranged" and source and target and source.variables.cp_hero_rework and (damage or 0) > 0
        and target.hitpoints > 0 and not source.variables.cp_backdraft_used then
        local backdraft = rank(source, "backdraft")
        if backdraft > 0 then
            source.variables.cp_backdraft_used = true
            local amount = rounded(2 * backdraft * (100 - target:resistance_against("fire", true)) / 100)
            harm(target, amount, source, nil, show_backdraft)
        end
    end
    if target and target.valid then critical_hit(source, target, damage, false) end
end

function actions.cp_offensive_hit()
    local source, target = pair()
    local damage = tonumber(wml.variables.damage_inflicted)
    if not source or not target or not source.variables.cp_hero then return end
    control.hit(source, target, shop_effects.has_control)
    if not damage or damage <= 0 then
        missed_javelin_fan(source, target)
        return
    end
    local weapon = source.attacks[1]
    local defense = target:resistance_against(weapon.type, false)
    local raw = defense < 100 and damage * 100 / (100 - defense) or weapon.damage
    local source_type = source.type
    local revised = source.variables.cp_hero_rework
    if source_type == "CP_Hero_Vanguard" and revised then
        local ground = rank(source, "hold_ground")
        if ground > 0 and source.variables.cp_hold_ground_turn ~= wesnoth.current.turn then
            source.variables.cp_hold_ground_turn = wesnoth.current.turn
            local before = source.variables.cp_temporary_hp or 0
            support.grant(source, 2 * ground, source.side)
            local gained = (source.variables.cp_temporary_hp or 0) - before
            if gained > 0 then
                show_martial_pulse(source, "cp_hold_ground_gain",
                    string.format(tostring(_ "+%d temporary HP"), gained), { 170, 223, 255 })
            end
        end
        local level = rank(source, "sweeping_spear")
        local left, _, right = forward_flanks(source, target)
        splash(source, target, raw, "pierce", function(unit)
            if distance(source, unit) ~= 1 then return end
            local direction = wesnoth.map.get_relative_dir(source.x, source.y, unit.x, unit.y)
            if direction == left or direction == right then return ({ .25, .4, .6, .8, .8 })[level] end
            if level == 5 then return .5 end
        end, SWEEP)
    elseif source_type == "CP_Hero_Vanguard" then
        local level = rank(source, "sweeping_spear")
        splash(source, target, raw, "pierce", function(unit)
            local d = distance(source, unit)
            if d == 1 then return ({ 0.1, 0.25, 0.5, 1, 1 })[level] end
            if d == 2 and level == 5 then return 0.5 end
        end, SWEEP)
    elseif source_type == "CP_Hero_Archer" then
        local level = rank(source, "chain_arrow")
        chain(source, target, raw, level == 5 and 10 or level)
        if revised and rank(source, "steady_aim") > 0 then
            source.variables.cp_steady_hits = (source.variables.cp_steady_hits or 0) + 1
        end
    elseif source_type == "CP_Hero_Pyromancer" then
        if revised then
            ember_brand(source, target)
        elseif target.hitpoints > 0 and mobile(target) then
            apply_burn(target, source)
        end
        local scale = (revised and { .2, .3, .4, .5, .65 } or { .1, .25, .5, 1, 2 })[rank(source, "fireburst")]
        local strike = wml.get_child(wesnoth.current.event_context, "weapon")
        if scale and (not revised or (strike and strike.type == "fire")) then
            local brand = revised and rank(source, "ember_brand") or 0
            local brand_splash
            if brand > 0 and not source.variables.cp_fireburst_brand_used then
                brand_splash = function(unit) apply_ember_brand(source, unit, brand) end
            end
            local damaged = splash(source, target, raw, "fire",
                function(unit) if distance(target, unit) == 1 then return scale end end, FIREBURST, nil, brand_splash)
            if damaged and brand_splash then source.variables.cp_fireburst_brand_used = true end
        end
    elseif source_type == "CP_Hero_Shieldbearer" then
        local level = rank(source, "aftershock")
        local scales = ({ { 0.25 }, { 0.5 }, { 0.5, 0.25 }, { 0.5, 0.25, 0.125 }, { 1, 0.5, 0.25 } })[level]
        local shock = rank(source, "shock")
        local streak = source.variables.cp_shock_chain or 0
        local rider = revised and shock > 0 and streak > 0 and (shock >= 3 and 2 or 1) or 0
        if scales then
            if rider > 0 then
                -- Resolve the same strike without Shock. Subtracting the special's
                -- raw bonus from the landed damage would mix pre- and post-resistance values.
                local a = event_weapon_index(source, "weapon") or 1
                local d = event_weapon_index(target, "second_weapon")
                shock_effect(source, 0)
                local _, _, unboosted = wesnoth.simulate_combat(source, a, target, d)
                shock_effect(source, streak)
                raw = defense < 100 and unboosted.damage * 100 / (100 - defense) or weapon.damage
            end
            splash(source, target, raw, "impact", function(unit)
                return scales[math.min(distance(source, unit), distance(target, unit))]
            end, AFTERSHOCK, rider)
        end
        if shock > 0 then shock_effect(source, streak + 1) end
    elseif source_type == "CP_Hero_Javelineer" then
        local level = rank(source, "javelin_fan")
        if level > 0 then (revised and revised_fan or fan)(source, target, raw, level) end
    end
    local strike = wml.get_child(wesnoth.current.event_context, "weapon")
    if target.valid then combat.direct_rework_hit(source, target, damage, true, strike and strike.type) end
    if target.valid then critical_hit(source, target, damage, true) end
end

return combat
