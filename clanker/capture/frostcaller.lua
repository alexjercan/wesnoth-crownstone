-- Only loaded by frostcaller.py in the staged 1v1 scenario.
local units, actions, tag = wesnoth.units, wesnoth.wml_actions, wml.tag
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local traits = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
local branch = capture_case:gsub("-", "_")
local frost, target, ally, distant, attacker, destination
local attacks = 0

local function log(message, ...)
    std_print("FROSTCALLER " .. string.format(message, ...))
end

local function eq(value, expected, what)
    assert(value == expected, string.format("%s: expected %s, got %s", what, tostring(expected), tostring(value)))
end

local function place(id, kind, side, x, y, leader)
    local unit = units.create { id = id, name = kind, type = "CP_Hero_" .. kind, side = side,
        canrecruit = leader or false, facing = side == 1 and "ne" or "sw", random_traits = false, upkeep = "loyal" }
    unit.variables.cp_hero = true
    progression.initialize(unit, true)
    units.to_map(unit, x, y)
    unit.resting = false
    log("board %s %s side %d (%d,%d) HP %d/%d moves %d/%d actions %d",
        id, kind, side, x, y, unit.hitpoints, unit.max_hitpoints, unit.moves, unit.max_moves, unit.attacks_left)
    return unit
end

-- Later ranks need a minimum hero level. Reach it without buying other branches.
local function unlock(unit, id)
    for level = progression.hero_rank(unit), 19 do
        unit.variables.cp_hero_rank = level
        unit.experience = progression.cost(level)
        for _, choice in ipairs(progression.options(unit)) do
            if choice.id == id then return end
        end
    end
    error("Cannot unlock " .. id)
end

local function buy(id, count)
    for _ = 1, count do
        unlock(frost, id)
        frost.experience = progression.cost(progression.hero_rank(frost))
        assert(progression.purchase(frost, id), "Cannot purchase " .. id)
    end
    eq(progression.rank(frost, id), count, id)
    log("purchase %s rank %d; hero rank %d", id, count, progression.hero_rank(frost))
end

local function guarantee_one(unit)
    unit:add_modification("object", { id = "cp_capture_one_hit",
        tag.effect { apply_to = "attack", set_attacks = 1,
            tag.set_specials { mode = "append", tag.chance_to_hit { add = 100 } },
        },
    })
end

local function distance(a, b)
    return wesnoth.map.distance_between(a.x, a.y, b.x, b.y)
end

local function forecast()
    local is_dread = branch == "winter_dread"
    local d = distance(frost, is_dread and attacker or target)
    local inside = wesnoth.current.turn == (is_dread and 1 or 2)
    eq(d, is_dread and (inside and 3 or 4) or (inside and 1 or 2), "aura distance")
    eq(attacker.x, 15, "attacker x")
    eq(attacker.y, 7, "attacker y")
    eq(target.x, 15, "defender x")
    eq(target.y, 8, "defender y")
    eq(wesnoth.current.map[{ attacker.x, attacker.y }], "Gg", "attack-from terrain")
    eq(wesnoth.current.map[{ target.x, target.y }], "Gg", "defender terrain")
    eq(attacker.hitpoints, attacker.max_hitpoints, "attacker HP")
    eq(target.hitpoints, target.max_hitpoints, "defender HP")
    local aura = is_dread and traits.auras(attacker).dread or traits.auras(target).rime
    local expected = inside and (is_dread and (capture_rank == 5 and 30 or 0) or 20) or 0
    eq(aura, expected, "aura value")
    local _, _, weapon, reply = wesnoth.simulate_combat(attacker, 1, target)
    eq(weapon.damage, 10 - expected / 10, "forecast damage")
    eq(weapon.num_blows, 2, "forecast strikes")
    eq(weapon.chance_to_hit, 60, "forecast hit chance")
    eq(reply.damage, 5, "forecast reply damage")
    local time = wesnoth.schedule.get_time_of_day(attacker.x, attacker.y).id
    eq(time, "dawn", "matched forecast time of day")
    log("forecast t%d %s distance %d aura %d; (%d,%d) -> (%d,%d) %d x %d at %d%%; reply %d x %d at %d%%",
        wesnoth.current.turn, time, d, aura, attacker.x, attacker.y, target.x, target.y, weapon.damage, weapon.num_blows,
        weapon.chance_to_hit, reply.damage, reply.num_blows, reply.chance_to_hit)
    if wesnoth.current.turn == 2 then log("PASS") end
end

function actions.cp_capture_frost_prestart()
    for _, unit in ipairs(units.find_on_map {}) do unit:erase() end
    for _, side in ipairs(wesnoth.sides) do
        side.fog, side.shroud = false, false
        side.objectives, side.objectives_changed = "", false
    end
    actions.modify_side { side = "1,2", suppress_end_turn_confirmation = true, scroll_to_leader = false }
    for _, hex in ipairs(wesnoth.map.find {}) do wesnoth.interface.remove_item(hex.x, hex.y) end
    actions.terrain { x = "7-23", y = "3-13", terrain = "Gg" }
    wml.variables.cp_hero_rework = true
end

local function setup()
    if branch == "winter_dread" or branch == "rime_armor" then
        local dread = branch == "winter_dread"
        frost = place("caster", "Frostcaller", 1, dread and 12 or 13, 8, true)
        attacker = place("attacker", "Shieldbearer", 2, 15, 7)
        target = place("defender", "Duelist", 1, 15, 8)
        if dread then
            -- Identical prerequisites, neither alters physical damage or resistance.
            buy("frost_mend", 4)
            buy("cold_snap", 2)
        end
        buy(branch, capture_rank)
        destination = { x = dread and 11 or 14, y = 8 }
        eq(distance(frost, destination), 1, "caster move length")
    elseif branch == "frost_mend" then
        frost = place("caster", "Frostcaller", 1, 14, 8, true)
        ally = place("wounded", "Vanguard", 1, 13, 8)
        target = place("full", "Shieldbearer", 1, 15, 8)
        distant = place("distant", "Vanguard", 1, 16, 8)
        -- Petrification persists until cleansed, with no native poison tick or healing.
        target.status.petrified = true
        ally.hitpoints, distant.hitpoints = 24, 24
        ally.variables.cp_took_damage, distant.variables.cp_took_damage = true, true
        buy(branch, capture_rank)
        eq(distance(frost, ally), 1, "wounded neighbor distance")
        eq(distance(frost, target), 1, "full neighbor distance")
        eq(distance(frost, distant), 2, "wounded control distance")
        log("mend baseline adjacent %d and %d HP (full, petrified); distant %d HP",
            ally.hitpoints, target.hitpoints, distant.hitpoints)
    else
        local crossing = branch == "frozen_crossing"
        frost = place("caster", "Frostcaller", 1, crossing and 12 or 13, 8, true)
        target = place("target", "Rider", 2, crossing and 13 or 14, 8)
        if not crossing then
            ally = place("followup", "Archer", 1, 15, 8)
            guarantee_one(ally)
        end
        destination = { x = 19, y = 8 }
        buy(branch, capture_rank)
        guarantee_one(frost)
        local function check_strike(source, damage)
            local _, _, strike, reply = wesnoth.simulate_combat(source, 1, target)
            eq(strike.damage, damage, "direct weapon damage")
            eq(strike.chance_to_hit, 100, "guaranteed strike")
            eq(strike.num_blows, 1, "isolated strike")
            eq(reply.num_blows, 0, "no reply")
        end
        check_strike(frost, 11)
        if ally then check_strike(ally, 10) end
    end
    wesnoth.interface.zoom(1.5, false)
    wesnoth.interface.scroll_to_hex(branch == "winter_dread" and 14 or 15, 8, false, true)
    actions.redraw {}
    log("READY %s rank %d", branch, capture_rank)
end

function actions.cp_capture_frost_refresh()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    wesnoth.sides[side].objectives, wesnoth.sides[side].objectives_changed = "", false
    if side == 1 and turn == 1 then setup(); return end
    if side <= 2 then log("active side %d t%d", side, turn) end
    -- Defer the opposing leader flag until after the first-turn draft check.
    if side == 2 and turn == 1 and (attacker or target and target.side == 2) then
        (attacker or target).canrecruit = true
    end
    if branch == "frozen_crossing" and side == 2 then
        eq(attacks, 1, "landed opener")
        local loss = turn == 1 and capture_rank or 0
        eq(target.max_moves, 8, "Rider maximum")
        eq(target.moves, 8 - loss, "Rider refreshed moves")
        eq(target.attacks_left, 1, "Rider refreshed attacks")
        eq(target.x, 13, "Rider starting x")
        eq(target.y, 8, "Rider starting y")
        eq(target.variables.cp_frozen_move_limit, loss > 0 and 4 or nil, "frozen movement limit")
        eq(target.status.slowed, false, "not native slow")
        eq(target.hitpoints, 28, "Rider HP unaffected by recovery")
        log("Rider refresh t%d at (%d,%d): %d/%d moves, %d attack, %d HP",
            turn, target.x, target.y, target.moves, target.max_moves, target.attacks_left, target.hitpoints)
    elseif branch == "frost_mend" and side == 1 and turn == 2 then
        eq(target.hitpoints, target.max_hitpoints, "full HP neighbor")
        eq(target.status.petrified, capture_rank == 3, "full HP neighbor petrification")
        eq(ally.hitpoints, 24 + 2 * capture_rank, "wounded neighbor HP")
        eq(distant.hitpoints, 24, "distant wounded HP")
        log("mend refresh t%d adjacent %d and %d HP (full, petrified=%s); distant %d HP",
            turn, ally.hitpoints, target.hitpoints, tostring(target.status.petrified), distant.hitpoints)
        log("PASS")
    elseif (branch == "winter_dread" or branch == "rime_armor") and side == 2 then
        forecast()
    elseif side == 1 and turn == 2 then
        log("SIDE ONE t2")
    end
end

function actions.cp_capture_frost_before_second_rider_refresh()
    -- Prevent out-of-combat recovery from obscuring the move-only comparison.
    if branch == "frozen_crossing" then target.variables.cp_took_damage = true end
end

function actions.cp_capture_frost_attack_end()
    if not frost or (branch ~= "frozen_crossing" and branch ~= "cold_snap") then return end
    local ctx = wesnoth.current.event_context
    local defender = units.get(ctx.x2, ctx.y2)
    if not (capture_lethal and attacks == 1) then eq(defender.id, target.id, "combat target") end
    attacks = attacks + 1
    if attacks == 1 then
        eq(units.get(ctx.x1, ctx.y1).id, frost.id, "cold opener")
        eq(target.hitpoints, 28, "HP after cold opener")
        if branch == "frozen_crossing" then
            eq(target.variables.cp_frozen_crossing, capture_rank > 0 and 4 or nil, "pending crossing")
        else
            local mark = wml.get_child(target.variables.cp_cold_snap or {}, "mark")
            eq(mark and mark.damage or 0, capture_rank, "Cold Snap mark")
        end
        log("opener frost 39 -> %d HP", target.hitpoints)
        if capture_lethal then target.hitpoints = 12 end
    else
        eq(attacks, 2, "exactly two native attacks")
        eq(branch, "cold_snap", "follow-up case")
        eq(units.get(ctx.x1, ctx.y1).id, ally.id, "different allied attacker")
        if capture_lethal then
            eq(defender, nil, "Cold Snap removed the target after a nonlethal bow hit")
            log("follow-up bow 12 -> 0 HP (10 direct + 2 actual cold)")
        else
            eq(target:resistance_against("cold", false), 0, "victim cold resistance")
            eq(target.hitpoints, 28 - 10 - capture_rank, "HP after follow-up")
            log("follow-up bow 28 -> %d HP (10 direct + %d cold)", target.hitpoints, capture_rank)
        end
        log("PASS")
    end
end

function actions.cp_capture_frost_moveto()
    if not frost then return end
    local u = units.get(wesnoth.current.event_context.x1, wesnoth.current.event_context.y1)
    if branch == "frozen_crossing" and u.id == target.id then
        eq(wesnoth.current.turn, 2, "Rider move turn")
        eq(u.x, destination.x, "Rider destination x")
        eq(u.y, destination.y, "Rider destination y")
        eq(u.moves, 2, "remaining Rider moves after six flat hexes")
        log("Rider arrived (%d,%d) t2: %d/%d moves, %d attack", u.x, u.y, u.moves, u.max_moves, u.attacks_left)
        log("PASS")
    elseif (branch == "winter_dread" or branch == "rime_armor") and u.id == frost.id then
        eq(u.x, destination.x, "caster destination x")
        eq(u.y, destination.y, "caster destination y")
        log("caster moved to (%d,%d) t%d", u.x, u.y, wesnoth.current.turn)
    end
end
