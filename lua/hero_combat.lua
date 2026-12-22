--! #textdomain wesnoth-crownstone-pass

-- The engine resolves each normal strike. Its damage already includes flat
-- bonuses, percentages, resistance and time of day (see combat_auras.lua).
-- This file adds what the engine cannot do: secondary damage, marks, critical
-- hits, Parry strikes, Intercept, and movement or action refunds.
local _ = wesnoth.textdomain "wesnoth-crownstone-pass"
local tags, units, actions = wml.tag, wesnoth.units, wesnoth.wml_actions
local root = "~add-ons/wesnoth-crownstone/lua/"
local traits = wesnoth.require(root .. "hero_traits.lua")
local progression = wesnoth.require(root .. "hero_progression.lua")
local auras = wesnoth.require(root .. "combat_auras.lua")
local scoreboard = wesnoth.require(root .. "scoreboard.lua")
local shop_effects = wesnoth.require(root .. "shop_effects.lua")
local control = wesnoth.require(root .. "shop_control.lua")
local support = wesnoth.require(root .. "hero_rework_support.lua")
local creeps = wesnoth.require(root .. "creeps.lua")
local rank = traits.rank
local directions = { "n", "ne", "se", "s", "sw", "nw" }
local combat = {}

-- One attack command resolves inside one synced action, so these need no save.
-- fight: the two unit IDs, their weapon indexes and levels, and the Intercept plan.
local fight
-- The attacker's movement before its last attack.
local attack_moves = {}
-- { killer ID, victim ID } of an offensive strike that kills its primary target.
local direct_kill
local pending_strike_heal

local function rounded(value) return math.floor(value + 0.5) end
local function mobile(unit) return unit.variables.cp_hero or unit.variables.cp_lane end
local function distance(a, b) return wesnoth.map.distance_between(a.x, a.y, b.x, b.y) end
local function alive(unit) return unit and unit.valid and unit.hitpoints > 0 end

-- A percentage of a positive amount is at least 1.
local function share(amount, percent)
    if amount <= 0 or percent <= 0 then return 0 end
    return math.max(1, math.floor(amount * percent / 100))
end

local function resisted(amount, resistance)
    if amount <= 0 or resistance >= 100 then return 0 end
    return math.max(1, rounded(amount * (100 - resistance) / 100))
end

-- Remove state that is valid only during one combat.
function combat.clear_combat_state(unit)
    auras.clear_snapshot(unit)
    unit.variables.cp_steady_hits = nil
    unit.variables.cp_heat_target = nil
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
    attack_moves = { id = attacker.id, moves = attacker.moves }
    direct_kill = nil
    auras.snapshot(attacker, traits.auras(attacker))
    -- plan_intercept() splits each strike exactly, so the aura value is not needed.
    local values = traits.auras(defender)
    values.intercept = 0
    auras.snapshot(defender, values)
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

-- The weapon that a unit uses in the current combat, and its index.
local function fight_weapon(unit)
    if not fight then return end
    local index = unit.id == fight.unit[1] and fight.weapon[1] or unit.id == fight.unit[2] and fight.weapon[2]
    return index and unit.attacks[index], index
end

local function time_of_day(unit)
    local bonus = wesnoth.schedule.get_illumination { unit.x, unit.y }.lawful_bonus
    if unit.alignment == "lawful" then return bonus elseif unit.alignment == "chaotic" then return -bonus end
    return 0
end

-- The interceptor of a hero's hit on an adjacent allied hero, and its percentage.
local function interceptor(victim)
    local best, percent = nil, 0
    for _, unit in ipairs(units.find_on_map { type = "CP_Hero_Vanguard", tags.filter_adjacent { id = victim.id } }) do
        local value = 10 * rank(unit, "intercept")
        if unit.hitpoints > 1 and value > percent and not wesnoth.sides.is_enemy(unit.side, victim.side) then
            best, percent = unit, value
        end
    end
    return best, percent
end

local function intercepted(damage, guard, percent)
    return math.min(share(damage, percent), damage, guard.hitpoints - 1)
end

-- Plan the split of the attacker's next strike. The engine must deal only the
-- ally's part, or it could kill an ally who survives the split. The attacker's
-- damage special reads cp_intercept_base and gives exactly that weapon damage.
-- Resistance rounding can make the ally's part unreachable; the plan then stays
-- below it, and the hit event adds the difference.
local function plan_intercept(attacker, defender)
    if not fight or not alive(attacker) then return end
    attacker.variables.cp_intercept_base = nil
    fight.intercept = nil
    if attacker.id ~= fight.unit[1] or not defender or defender.id ~= fight.unit[2] then return end
    if not (alive(attacker) and alive(defender) and attacker.variables.cp_hero and defender.variables.cp_hero) then return end
    local guard, percent = interceptor(defender)
    if not guard then return end
    local function strike_damage()
        local _, _, stats = wesnoth.simulate_combat(attacker, fight.weapon[1], defender, fight.weapon[2])
        return stats.damage
    end
    local full = strike_damage()
    local kept = full - intercepted(full, guard, percent)
    if full <= 0 or kept == full then return end
    local base = 0
    if kept > 0 then
        local plain = auras.weapon_damage(attacker, defender, attacker.attacks[fight.weapon[1]].damage, true, false)
        base = math.min(plain, kept * plain // full + 2)
    end
    attacker.variables.cp_intercept_base = base + 1
    while base > 0 and strike_damage() > kept do
        base = base - 1
        attacker.variables.cp_intercept_base = base + 1
    end
    fight.intercept = { full = full, kept = kept, guard = guard.id, percent = percent }
end

function actions.cp_record_combat_xp()
    local attacker, defender = pair()
    if not attacker or not defender then return end
    fight = {
        unit = { attacker.id, defender.id }, level = { attacker.level, defender.level },
        xp_level = { progression.xp_level(attacker), progression.xp_level(defender) },
        weapon = { event_weapon_index(attacker, "weapon"), event_weapon_index(defender, "second_weapon") },
    }
    plan_intercept(attacker, defender)
end

local function show_native_awards(attacker, defender)
    local started = fight
    fight = nil
    if not started then return end
    if attacker and attacker.id ~= started.unit[1] then attacker = nil end
    if defender and defender.id ~= started.unit[2] then defender = nil end
    local rate = wesnoth.game_config.combat_experience
    local function show(unit, opponent, level, xp_level)
        -- Wesnoth gives no combat XP to a unit that dies in the fight.
        if not alive(unit) then return end
        -- Wesnoth adds XP for the native level after attack end, before the pre
        -- advance event. Correct it now, because a hero's level is not its XP level.
        local killed = opponent and opponent.hitpoints <= 0
        local native = killed and progression.kill_xp(opponent.level) or rate * level
        local amount = killed and progression.kill_xp(progression.xp_level(opponent)) or rate * xp_level
        -- harm() already paid kill XP.
        if unit.id == started.event_killer then amount = 0 end
        unit.experience = unit.experience + amount - native
        progression.show_xp(unit, amount)
    end
    show(attacker, defender, started.level[2], started.xp_level[2])
    show(defender, attacker, started.level[1], started.xp_level[1])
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
            item_drain = mobile(target) and not target.status.undrainable and fight
                and shop_effects.vampirism(source, (fight_weapon(source) or {}).type) > 0,
        }
    end
end

-- Movement after an attack is a refund. It keeps the unspent part of a
-- turn-start bonus above maximum movement, and obeys every movement limit.
local function refund_moves(unit, amount)
    local saved = attack_moves.id == unit.id and attack_moves.moves or 0
    unit.moves = amount + math.max(0, saved - unit.max_moves)
    combat.cap_frozen_moves(unit)
    control.cap_pin_moves(unit, saved)
end

-- Low flames at the feet. See images/effects/generate_effects.py.
local BURN_HALO = "effects/burn-flame-1.png:140,effects/burn-flame-2.png:140,effects/burn-flame-3.png:140"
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
    if previous ~= nil and unit.halo == BURN_HALO then unit.halo = previous end
    unit.variables.cp_burn_previous_halo = nil
    unit.variables.cp_burn_turns = nil
    unit.variables.cp_burn_source = nil
    unit.variables.cp_burn_damage = nil
end

-- Ember Brand stores a tick base from the hit before resistance and without a
-- critical hit. Each tick is fire damage, so the target's fire resistance at
-- tick time reduces it. The strongest base stays, and each qualifying hit
-- refreshes the duration.
local BRAND_PERCENT = { 25, 35, 45, 60 }

local function ember_brand(source, target, launch)
    local level = rank(source, "ember_brand")
    if level == 0 or launch <= 0 or not mobile(target) or not alive(target) then return end
    local vars = target.variables
    local tick, turns = math.max(1, rounded(launch * BRAND_PERCENT[level] / 100)), level == 1 and 1 or 2
    if (vars.cp_burn_turns or 0) == 0 or tick >= (vars.cp_burn_damage or 0) then
        vars.cp_burn_damage, vars.cp_burn_source = tick, source.id
    end
    vars.cp_burn_turns = math.max(vars.cp_burn_turns or 0, turns)
    if vars.cp_burn_previous_halo == nil then vars.cp_burn_previous_halo = target.halo or "" end
    target.halo = BURN_HALO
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
local show_intercept = damage_feedback("cp_cleave_impact", DAMAGE_COLOR)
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

local function show_martial_pulse(unit, flag, text, color)
    if not sees(viewer(), unit) then return end
    local animator = units.create_animator()
    animator:add(unit, flag, "hit", { text = text, color = color, with_bars = true })
    animator:run()
end

local function show_critical(target, extra)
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
    if not sees(viewer(), target) then return end
    local caption = _ "Critical!"
    -- The strike number is already on screen. Show only the extra HP lost.
    local label = extra and string.format(tostring(_ "-%d extra"), extra)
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
        if label then caption = tostring(caption) .. "\n" .. label end
        actions.floating_text { x = target.x, y = target.y, text = caption, color = "255,104,79" }
    end
end

local function harm(unit, amount, source, absent_source_id, show_hit)
    if not alive(unit) or amount <= 0 or unit.status.invulnerable then return end
    local actual = math.min(unit.hitpoints, amount)
    scoreboard.damage(source, unit, actual, absent_source_id)
    -- Keep the target on the map while the number plays, even on a kill.
    if show_hit then show_hit(unit, actual) end
    -- The stored source ID belongs to a hero: only Ember Brand provides one, so its
    -- delayed damage still counts after the caster dies.
    if unit.variables.cp_hero and (absent_source_id or (source and source.variables.cp_hero)) then
        unit.variables.cp_took_damage = true
    end
    if unit.hitpoints > amount then
        unit.hitpoints = unit.hitpoints - amount
        support.spend(unit, amount)
        return
    end
    local hero_source = source and source.variables.cp_hero
    if hero_source then
        creeps.restore_level(unit)
        local xp = progression.kill_xp(progression.xp_level(unit))
        source.experience = source.experience + xp
        progression.show_xp(source, xp)
        if fight and ((fight.unit[1] == source.id and fight.unit[2] == unit.id)
            or (fight.unit[2] == source.id and fight.unit[1] == unit.id)) then
            fight.event_killer = source.id
        end
    end
    local cfg = { id = unit.id, fire_event = true }
    if source then cfg[#cfg + 1] = tags.secondary_unit { id = source.id } end
    actions.kill(cfg)
    -- During a combat, the native advancement check runs after all strikes.
    if hero_source and not fight and units.get(source.id) then progression.advance(source) end
end

local function clear_guiding(unit)
    unit.variables.cp_guiding_source = nil
    unit.variables.cp_guiding_side = nil
    unit.variables.cp_guiding_bonus = nil
end

local function clear_cold_snap(unit)
    unit.variables.cp_cold_snap = nil
    unit.variables.cp_cold_snap_source = nil
    unit.variables.cp_cold_snap_side = nil
end

function combat.clear_rework_debuffs(unit)
    unit.variables.cp_frozen_crossing = nil
    unit.variables.cp_frozen_turn = nil
    unit.variables.cp_frozen_move_limit = nil
    clear_cold_snap(unit)
    clear_guiding(unit)
end

-- Cold Snap and Guiding Light end when the hero that applied them starts a turn.
function combat.start_turn(side)
    for _, unit in ipairs(units.find_on_map {}) do
        if unit.variables.cp_cold_snap_side == side then clear_cold_snap(unit) end
        if unit.variables.cp_guiding_side == side then clear_guiding(unit) end
    end
end

-- Frozen Crossing. Call after turn-start movement bonuses.
function combat.apply_frozen_moves(side)
    for _, unit in ipairs(units.find_on_map { side = side }) do
        local frozen = unit.variables.cp_frozen_crossing
        if frozen then
            local limit = math.max(1, unit.moves - frozen)
            unit.variables.cp_frozen_move_limit = limit
            unit.moves = math.min(unit.moves, limit)
        end
    end
end

function combat.cap_frozen_moves(unit)
    local limit = unit.variables.cp_frozen_move_limit
    if limit then unit.moves = math.min(unit.moves, limit) end
end

function combat.end_turn(side)
    for _, unit in ipairs(units.find_on_map { side = side }) do
        local vars = unit.variables
        vars.cp_frozen_move_limit = nil
        -- A hit during the target's own turn also covers its next turn.
        if vars.cp_frozen_crossing and (vars.cp_frozen_turn or 0) <= wesnoth.current.turn then
            vars.cp_frozen_crossing = nil
            vars.cp_frozen_turn = nil
        end
    end
end

local function freeze(target, moves)
    local vars = target.variables
    vars.cp_frozen_crossing = math.max(vars.cp_frozen_crossing or 0, moves)
    vars.cp_frozen_turn = control.next_turn(target)
    if target.side == wesnoth.current.side then
        local limit = math.max(1, target.max_moves - vars.cp_frozen_crossing)
        vars.cp_frozen_move_limit = math.min(vars.cp_frozen_move_limit or limit, limit)
    end
end

-- The fire damage of one Ember Brand tick now.
function combat.brand_tick(unit)
    local base = unit.variables.cp_burn_damage or 0
    return resisted(base, unit:resistance_against("fire", false))
end

-- Ember Brand ticks at the start of the branded unit's turn. A healer cleanses it at the
-- start of the healer's turn, before this.
function combat.burn_turn(side)
    for _, unit in ipairs(units.find_on_map { side = side }) do
        local duration = unit.variables.cp_burn_turns
        if duration and duration > 0 then
            local source_id = unit.variables.cp_burn_source
            local source = source_id and units.get(source_id)
            local damage = combat.brand_tick(unit)
            if duration == 1 or damage <= 0 then
                combat.clear_burn(unit)
            else
                unit.variables.cp_burn_turns = duration - 1
            end
            if damage > 0 then harm(unit, damage, source, source_id, show_burn) end
        end
    end
end

local function self_heal(hero, amount)
    local before = hero.hitpoints
    hero.hitpoints = math.max(before, math.min(hero.max_hitpoints, before + amount))
    local gained = hero.hitpoints - before
    scoreboard.heal(hero, gained)
    return gained
end

local function show_heal(unit, gained)
    if gained <= 0 or not sees(viewer(), unit) then return end
    local animator = units.create_animator()
    animator:add(unit, "healed", "hit", { value = gained, text = "+" .. gained, color = { 0, 255, 0 },
        with_bars = true })
    animator:run()
end

-- Rider: call on the death of VICTIM. Only an offensive strike that kills its
-- primary target on the killer's own turn qualifies.
-- Returns the Momentum rank after a refund.
function combat.momentum(killer, victim)
    local qualified = direct_kill and killer and direct_kill[1] == killer.id and direct_kill[2] == victim.id
    if not qualified then return end
    direct_kill = nil
    if killer.side ~= wesnoth.current.side or not mobile(victim) or not alive(killer) then return end
    local missing = killer.max_hitpoints - killer.hitpoints
    show_heal(killer, self_heal(killer, share(missing, 5 * rank(killer, "second_wind"))))
    local limit, turn, vars = rank(killer, "momentum"), wesnoth.current.turn, killer.variables
    if limit == 0 then return end
    if vars.cp_momentum_turn ~= turn then
        vars.cp_momentum_turn, vars.cp_momentum_used, vars.cp_momentum_budget = turn, 0, killer.max_moves
    end
    if vars.cp_momentum_used >= limit then return end
    vars.cp_momentum_used = vars.cp_momentum_used + 1
    vars.cp_momentum_budget = math.max(1, (vars.cp_momentum_budget or killer.max_moves) * 8 // 10)
    refund_moves(killer, vars.cp_momentum_budget)
    killer.attacks_left = 1
    return limit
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

-- One landed strike. source and victim are units, victim_id outlives the victim.
-- launch: raw damage before the primary target's resistance, for heroes and creeps.
-- dealt: resolved damage without a critical hit. native: the engine applied it,
-- and will apply its drain after this event.

local function launch_damage(source, victim, weapon, initiating)
    initiating = initiating ~= false
    local tod = (100 + time_of_day(source)) / 100
    if source.status.slowed then tod = tod / 2 end
    return {
        hero = auras.weapon_damage(source, victim, weapon.damage, initiating, false) * tod,
        creep = auras.weapon_damage(source, victim, weapon.damage, initiating, true) * tod,
    }
end

local function launch_for(launch, unit)
    return unit.variables.cp_lane and launch.creep or launch.hero
end

-- The engine drains after the hit event. It cannot when this event removes the victim.
local function pay_drain(strike)
    local source, victim = strike.source, strike.victim
    if strike.drained or not source.variables.cp_hero or not mobile(victim) or victim.status.undrainable then return end
    strike.drained = true
    local heal = shop_effects.vampirism(source, strike.weapon.type) * math.min(strike.dealt, strike.pre_hp) // 100
    if heal <= 0 then return end
    local gained = self_heal(source, heal)
    if strike.native then
        -- The engine drew the drain number before the hit callback.
        if gained > 0 and combat.item_feedback_visible(source) then actions.sound { name = "heal.wav" } end
    else
        show_heal(source, gained)
    end
end

-- Damage to the primary target that belongs to its direct strike.
local function strike_harm(strike, amount, show_hit)
    local source, victim = strike.source, strike.victim
    if not alive(victim) or amount <= 0 or victim.status.invulnerable then return end
    if victim.hitpoints <= amount then
        pay_drain(strike)
        if strike.initiating then direct_kill = { source.id, victim.id } end
    end
    harm(victim, amount, source, nil, show_hit)
end

local function secondary_harm(strike, unit, amount)
    if unit.id == strike.victim_id and unit.hitpoints <= amount then pay_drain(strike) end
    harm(unit, amount, strike.source)
end

local function splash(strike, launch, reach, style, on_surviving_hit)
    local source, target, type_id = strike.source, strike.victim, strike.weapon.type
    local function amount(unit, scale)
        return resisted(launch_for(launch, unit) * scale, unit:resistance_against(type_id, false))
    end
    local hits = {}
    for _, unit in ipairs(enemies(source)) do
        local scale = unit.id ~= strike.victim_id and reach(unit) or 0
        if scale > 0 then hits[#hits + 1] = { unit = unit, scale = scale, amount = amount(unit, scale) } end
    end
    -- Batch through the first possible kill. Later targets may lose a
    -- resistance aura when that kill resolves; do not preview their HP loss.
    local batch = {}
    for _, hit in ipairs(hits) do
        batch[#batch + 1] = hit
        if hit.amount >= hit.unit.hitpoints then break end
    end
    local shown = show_hits(source, target, batch, style)
    for i, hit in ipairs(hits) do
        local unit = hit.unit
        if alive(unit) then
            -- An aura source that died earlier in this loop can change the amount.
            local fresh = amount(unit, hit.scale)
            if not shown[i] then
                show_hits(source, target, { { unit = unit, amount = fresh } },
                    { hit = style.hit, flight = style.flight, source_flanks = style.source_flanks })
            elseif fresh > 0 and math.min(unit.hitpoints, fresh) ~= shown[i] and combat.visual_origin(viewer(), unit) then
                actions.floating_text { x = unit.x, y = unit.y, text = "-" .. math.min(unit.hitpoints, fresh), color = "255,104,79" }
            end
            if fresh > 0 then
                harm(unit, fresh, source)
                if on_surviving_hit and alive(unit) then on_surviving_hit(unit, fresh) end
            end
        end
    end
end

-- Each hop depends on the previous kill, so the hops stay one at a time. Both
-- damage streams lose the same percentage. The victim selects one of them.
local function chain(strike, launch, hops)
    local previous = { x = strike.victim.x, y = strike.victim.y }
    local raw = { hero = launch.hero, creep = launch.creep }
    for _ = 1, hops do
        local candidates = {}
        for _, unit in ipairs(enemies(strike.source)) do
            if distance(previous, unit) == 1 then candidates[#candidates + 1] = unit end
        end
        local unit = candidates[#candidates > 1 and mathx.random(#candidates) or 1]
        if not unit then return end
        for key, value in pairs(raw) do raw[key] = math.max(1, math.floor(value * 70 / 100)) end
        local amount = resisted(launch_for(raw, unit), unit:resistance_against(strike.weapon.type, false))
        show_hop(unit, previous, amount)
        previous = { x = unit.x, y = unit.y }
        secondary_harm(strike, unit, amount)
    end
end

local FAN = { hit = "cp_cleave_impact", flight = "cp_fan_flight", source = "cp_fan_spread", source_flanks = true }
local SWEEP = { hit = "cp_sweep_hit", source = "cp_cleave_arc" }
local HARVEST = { hit = "cp_sweep_hit" }
local FIREBURST = { hit = "cp_fireburst_hit", core = "cp_fireburst_core" }
local AFTERSHOCK = { hit = "cp_aftershock_hit" }

local function forward_flanks(source, target)
    local direction = wesnoth.map.get_relative_dir(source.x, source.y, target.x, target.y)
    for i, current in ipairs(directions) do
        if current == direction then return directions[(i - 2) % 6 + 1], current, directions[i % 6 + 1] end
    end
end

-- "flank", "rear" or nil for a unit next to the attacker.
local function side_of(source, target)
    local left, _, right = forward_flanks(source, target)
    return function(unit)
        if distance(source, unit) ~= 1 then return end
        local direction = wesnoth.map.get_relative_dir(source.x, source.y, unit.x, unit.y)
        return (direction == left or direction == right) and "flank" or "rear"
    end
end

local function fan(strike, launch, level)
    local source, target = strike.source, strike.victim
    local left, front, right = forward_flanks(source, target)
    local place, ring = side_of(source, target), {}
    if left and level == 5 then
        for _, path in ipairs { { left, left }, { left, front }, { front, front }, { right, front }, { right, right } } do
            local step = wesnoth.map.get_direction(source.x, source.y, path[1])
            local tile = wesnoth.map.get_direction(step.x, step.y, path[2])
            ring[tile.x .. ":" .. tile.y] = true
        end
    end
    splash(strike, launch, function(unit)
        if place(unit) == "flank" then return math.min(level, 4) / 4 end
        return ring[unit.x .. ":" .. unit.y] and 0.5
    end, FAN)
end

local AFTERSHOCK_SCALES = { { .25 }, { .5 }, { .5, .25 }, { .5, .25, .125 }, { 1, .5, .25 } }
local FIREBURST_SCALES = { .3, .45, .6, .8, 1 }
local CHAIN_HOPS = { 1, 2, 3, 4, 10 }

-- Secondary damage of an initiating strike. It is not a new strike.
local function offensive_secondary(strike, launch)
    local source, target, unit_type = strike.source, strike.victim, strike.source.type
    local harvest = target.variables.cp_lane and shop_effects.harvest_cleave(source) or 0
    if harvest > 0 then
        local place = side_of(source, target)
        splash(strike, launch, function(unit)
            return unit.variables.cp_lane and place(unit) == "flank" and harvest / 100
        end, HARVEST)
    end
    if unit_type == "CP_Hero_Vanguard" then
        local level = rank(source, "sweeping_spear")
        if level == 0 then return end
        local place = side_of(source, target)
        splash(strike, launch, function(unit)
            local position = place(unit)
            return position == "flank" and math.min(level, 4) / 4 or position == "rear" and level == 5 and 0.5
        end, SWEEP)
    elseif unit_type == "CP_Hero_Archer" then
        chain(strike, launch, CHAIN_HOPS[rank(source, "chain_arrow")] or 0)
    elseif unit_type == "CP_Hero_Pyromancer" then
        local scale = FIREBURST_SCALES[rank(source, "fireburst")]
        if scale then
            splash(strike, launch, function(unit) return distance(target, unit) == 1 and scale end, FIREBURST,
                function(unit) ember_brand(source, unit, launch_for(launch, unit) * scale) end)
        end
    elseif unit_type == "CP_Hero_Shieldbearer" then
        local scales = AFTERSHOCK_SCALES[rank(source, "aftershock")]
        if scales then
            splash(strike, launch, function(unit)
                return scales[math.min(distance(source, unit), distance(target, unit))]
            end, AFTERSHOCK)
        end
    elseif unit_type == "CP_Hero_Javelineer" then
        local level = rank(source, "javelin_fan")
        if level > 0 then fan(strike, launch, level) end
    end
end

local function mark_guiding(source, target)
    local bonus, vars = 5 * rank(source, "guiding_light"), target.variables
    if bonus == 0 or bonus < (vars.cp_guiding_bonus or 0) then return end
    local fresh = vars.cp_guiding_source ~= source.id
    vars.cp_guiding_side, vars.cp_guiding_source, vars.cp_guiding_bonus = source.side, source.id, bonus
    local side = viewer()
    if fresh and (not side or not wesnoth.sides.is_enemy(side, source.side)) and sees(side, target) then
        wesnoth.interface.float_label(target.x, target.y, _ "Guiding Light: Marked", "255,220,130")
    end
end

local function mark_cold(source, target)
    local crossing, snap, vars = rank(source, "frozen_crossing"), 10 * rank(source, "cold_snap"), target.variables
    if crossing > 0 then freeze(target, crossing) end
    if snap > 0 and snap >= (vars.cp_cold_snap or 0) then
        vars.cp_cold_snap, vars.cp_cold_snap_source, vars.cp_cold_snap_side = snap, source.id, source.side
    end
end

-- Bonus cold damage from another ally's Cold Snap mark.
local function shatter(strike)
    local source, vars = strike.source, strike.victim.variables
    if not vars.cp_cold_snap or not mobile(source) or source.id == vars.cp_cold_snap_source
        or wesnoth.sides.is_enemy(source.side, vars.cp_cold_snap_side) then return end
    -- Temporary HP absorbs damage first, so only the rest is lost HP.
    local lost = math.min(strike.dealt, strike.pre_hp) - strike.buffer
    local resistance = strike.victim:resistance_against("cold", not strike.initiating)
    strike_harm(strike, resisted(share(lost, vars.cp_cold_snap), resistance), show_cold_snap)
end

function combat.critical_chance(source, damage_type)
    return math.min(100, 10 * rank(source, "critical_strike") + shop_effects.crit_chance(source, damage_type))
end

-- Give the Vanguard its part of a strike. Return the part it really takes.
local function redirect(strike, amount)
    local guard = strike.guard and units.get(strike.guard)
    if not alive(guard) then return 0 end
    amount = math.min(amount, guard.hitpoints - 1)
    if amount <= 0 then return 0 end
    harm(guard, amount, strike.source, nil, show_intercept)
    scoreboard.support(guard, strike.victim)
    return amount
end

local function critical_hit(strike)
    local source, victim = strike.source, strike.victim
    -- Critical hits work only against heroes and creeps.
    if not source.variables.cp_hero or not victim.valid or not mobile(victim) or victim.status.invulnerable then return end
    local chance = combat.critical_chance(source, strike.weapon.type)
    if chance == 0 or mathx.random(100) > chance then return end
    if victim.hitpoints <= 0 then return show_critical(victim) end
    local extra, guard = strike.full, strike.guard and units.get(strike.guard)
    if alive(guard) then extra = extra - redirect(strike, intercepted(extra, guard, strike.percent)) end
    show_critical(victim, math.min(victim.hitpoints, extra))
    strike_harm(strike, extra)
end

-- All effects of one landed strike, in order. Fields to pass: source, victim,
-- weapon, initiating, native, full, kept, applied (HP already removed by the
-- engine), pre_hp, buffer, and guard with percent when a Vanguard intercepts.
local function land(strike)
    local source, victim, weapon = strike.source, strike.victim, strike.weapon
    local initiating, hero = strike.initiating, source.variables.cp_hero
    strike.victim_id, strike.dealt = victim.id, strike.kept
    -- Searing Heat marks the target after the combat. See cp_attack_end.
    if hero and initiating and mobile(victim) and rank(source, "searing_heat") > 0 then
        source.variables.cp_heat_target = victim.id
    end
    if strike.guard then strike.dealt = strike.full - redirect(strike, strike.full - strike.kept) end
    if hero and initiating then offensive_secondary(strike, launch_damage(source, victim, weapon)) end
    if not strike.native then pay_drain(strike) end
    strike_harm(strike, strike.dealt - strike.applied)
    if alive(victim) and mobile(victim) then
        if hero and initiating then
            control.hit(source, victim, function(kind) return shop_effects.has_control(source, kind, weapon.type) end)
        end
        if weapon.type == "fire" then
            ember_brand(source, victim, launch_for(launch_damage(source, victim, weapon, initiating), victim))
        end
        if weapon.type == "arcane" then mark_guiding(source, victim) end
        shatter(strike)
        if alive(victim) and weapon.type == "cold" then mark_cold(source, victim) end
    end
    if victim.valid then critical_hit(strike) end
    if initiating and rank(source, "steady_aim") > 0 then
        source.variables.cp_steady_hits = (source.variables.cp_steady_hits or 0) + 1
    end
end

-- Call from the native hit events after the damage is recorded.
-- PRE_HP and BUFFER are the victim's HP and temporary HP before the strike.
function combat.native_hit(source, victim, damage, initiating, pre_hp, buffer)
    local plan = initiating and fight and fight.intercept
    if not source or not victim or not (damage > 0 or plan) then return end
    local weapon = fight_weapon(source)
        or source.attacks[event_weapon_index(source, initiating and "weapon" or "second_weapon") or 1]
    if not weapon then return end
    land { source = source, victim = victim, weapon = weapon, initiating = initiating, native = true,
        full = plan and plan.full or damage, kept = plan and plan.kept or damage, applied = damage,
        pre_hp = pre_hp, buffer = buffer, guard = plan and plan.guard, percent = plan and plan.percent }
    plan_intercept(pair())
end

local function show_strike(source, victim, weapons, hit, damage)
    local side = viewer()
    local animator, any = units.create_animator(), false
    if sees(side, source) then
        animator:add(source, "attack", hit and "hit" or "miss", { facing = { victim.x, victim.y },
            primary = weapons[1], secondary = weapons[2] })
        any = true
    end
    if sees(side, victim) then
        animator:add(victim, "defend", hit and "hit" or "miss", { facing = { source.x, source.y },
            primary = weapons[1], secondary = weapons[2], with_bars = true, color = DAMAGE_COLOR,
            text = hit and "-" .. math.min(victim.hitpoints, damage) or tostring(_ "miss") })
        any = true
    end
    if any then animator:run() end
end

-- An opposing melee strike missed the Duelist: roll one complete extra strike.
local function parry(duelist, opponent)
    if not fight or not alive(duelist) or not alive(opponent) then return end
    local chance = 15 * rank(duelist, "parry")
    if chance == 0 then return end
    local weapon, index = fight_weapon(duelist)
    local reply, reply_index = fight_weapon(opponent)
    if not weapon or not reply or weapon.range ~= "melee" or reply.range ~= "melee" then return end
    if mathx.random(100) > chance then return end
    show_martial_pulse(duelist, "cp_parry_ready", _ "Parry!", { 170, 223, 255 })
    local initiating = duelist.id == fight.unit[1]
    local stats, _
    if initiating then
        _, _, stats = wesnoth.simulate_combat(duelist, index, opponent, reply_index)
    else
        _, _, _, stats = wesnoth.simulate_combat(opponent, reply_index, duelist, index)
    end
    local plan = initiating and fight.intercept
    local full, kept = plan and plan.full or stats.damage, plan and plan.kept or stats.damage
    local hit = mathx.random(100) <= stats.chance_to_hit
    show_strike(duelist, opponent, { weapon, reply }, hit, kept)
    if not hit or full <= 0 then return end
    land { source = duelist, victim = opponent, weapon = weapon, initiating = initiating,
        full = full, kept = kept, applied = 0, pre_hp = opponent.hitpoints,
        buffer = opponent.variables.cp_temporary_hp or 0,
        guard = plan and plan.guard, percent = plan and plan.percent }
end

function actions.cp_offensive_miss()
    combat.finish_strike_healing()
    local attacker, defender = pair()
    if attacker then attacker.variables.cp_steady_hits = nil end
    parry(defender, attacker)
    plan_intercept(pair())
end

function actions.cp_defensive_miss()
    combat.finish_strike_healing()
    local attacker, defender = pair()
    parry(attacker, defender)
    plan_intercept(pair())
end

function actions.cp_attack_end()
    combat.finish_strike_healing()
    local attacker, defender = pair()
    control.finish(attacker, defender)
    local heat = attacker and attacker.variables.cp_heat_target
    if heat and alive(defender) and defender.id == heat then
        control.heat(attacker, defender, 5 * rank(attacker, "searing_heat"))
    end
    if fight and alive(defender) then
        local gained = support.shield_lock(defender)
        if gained > 0 then
            show_martial_pulse(defender, "cp_temporary_hp_gain",
                string.format(tostring(_ "+%d temporary HP"), gained), { 170, 223, 255 })
        end
    end
    -- After a native kill, the die event comes after this one.
    if alive(attacker) and defender and defender.hitpoints <= 0 then direct_kill = { attacker.id, defender.id } end
    show_native_awards(attacker, defender)
    if defender then combat.clear_combat_state(defender) end
    if not attacker then return end
    combat.clear_combat_state(attacker)
    local kite = rank(attacker, "kite")
    if kite > 0 and alive(attacker) and attack_moves.id == attacker.id then
        refund_moves(attacker, math.min(attacker.max_moves, attack_moves.moves + kite))
    end
end

-- Saved games keep their event WML, so these former actions must exist.
function actions.cp_offensive_hit() end
function actions.cp_consume_cinderfield() actions.allow_undo {} end

-- Remove traps of the former Cinderfield skill from an old save.
function combat.remove_cinderfields()
    for _, field in ipairs(wml.array_access.get("cp_cinderfields")) do
        wesnoth.interface.remove_item(field.x, field.y, "cp_cinderfield_marker")
    end
    wml.variables.cp_cinderfields = nil
end

return combat
