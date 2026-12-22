-- Capture-only actions. The staged scenario keeps Crownstone's combat and refresh events.
local actions, units, tag = wesnoth.wml_actions, wesnoth.units, wml.tag
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")

-- Later ranks need a minimum hero level. Raise the level without buying other skills.
local function unlock(unit, id)
    for _, branch in ipairs(progression.catalog[unit.type].branches) do
        if branch.id == id then
            local step = assert(branch.ranks[progression.rank(unit, id) + 1], id .. " is already maxed")
            unit.variables.cp_hero_rank = math.max(progression.hero_rank(unit), step.min_rank)
        end
    end
end
local case, rank, strikes, defender, post_combat, initial, attacker

local function say(text)
    std_print("SHIELDBEARER " .. text)
end

local function equal(observed, expected, what)
    assert(observed == expected, string.format("%s: expected %s, got %s", what, expected, tostring(observed)))
end

local function hero(kind, id, side, x, y)
    local unit = units.create { type = "CP_Hero_" .. kind, id = id, name = kind, side = side, canrecruit = false,
        facing = side == 1 and "n" or "s", random_traits = false }
    unit.variables.cp_hero = true
    progression.initialize(unit, true)
    units.to_map(unit, x, y)
    unit.resting = false
    return unit
end

local function buy(unit, branch, count)
    for _ = 1, count do
        unlock(unit, branch)
        unit.experience = progression.cost(progression.hero_rank(unit))
        assert(progression.purchase(unit, branch))
    end
    equal(progression.rank(unit, branch), count, branch)
end

local function fixed_hits(unit, count, chance)
    local effect = { apply_to = "attack", set_attacks = count,
        tag.set_specials { mode = "append", tag.chance_to_hit { value = chance } } }
    unit:add_modification("object", { id = "cp_capture_rolls", tag.effect(effect) })
end

function actions.cp_capture_shield_setup(cfg)
    case, rank, strikes = cfg.case, cfg.rank, {}
    for _, unit in ipairs(units.find_on_map {}) do unit:erase() end
    for x = 10, 23 do
        for y = 17, 29 do wesnoth.current.map[{ x, y }] = "Gg" end
    end
    local function stage(kind, id, side, x, y)
        return hero(kind, id, side, x or 16, y or (side == 1 and 24 or 23))
    end
    if case == "guard-aura" then
        attacker = stage("Vanguard", "Attacker", 1)
        defender = stage("Vanguard", "Defender", 2)
        local guard = stage("Shieldbearer", "Guard", 2, rank == 4 and 17 or 18, 23)
        buy(guard, "guard_aura", 4)
        equal(wesnoth.map.distance_between(guard.x, guard.y, defender.x, defender.y), rank == 4 and 1 or 2,
            "Guard distance")
        local _, _, forecast = wesnoth.simulate_combat(attacker, 1, defender, 1)
        equal(forecast.damage, rank == 4 and 6 or 8, "guard forecast")
        say(string.format("Guard Aura R4 at distance %d: forecast %d damage, %d%% hit", rank == 4 and 1 or 2,
            forecast.damage, forecast.chance_to_hit))
    else
        attacker = stage(case == "shock" and "Shieldbearer" or case == "heavy-footing" and "Vanguard" or "Archer",
            "Attacker", 1)
        defender = stage(case == "shock" and "Pyromancer" or "Shieldbearer", "Defender", 2)
        if case == "shock" then
            equal(progression.rank(attacker, "aftershock"), 0, "Aftershock must be off")
        elseif case == "heavy-footing" then
            fixed_hits(defender, 2, 0)
        end
        buy(case == "shock" and attacker or defender, case:gsub("-", "_"), rank)
        fixed_hits(attacker, case == "shield-lock" and 1 or 2, 100)
        initial = defender.hitpoints
    end
    actions.scroll_to { x = 16, y = 23, immediate = true }
    actions.redraw {}
    say(string.format("BOARD %s take %d: Attacker (16,24), Defender (16,23), grass, turn %d", case, rank,
        wesnoth.current.turn))
    say("READY")
    if case == "guard-aura" then say("PASS") end
end

function actions.cp_capture_shield_result()
    equal(wesnoth.current.side, 1, "attack side")
    local expected = case == "shock" and { 10, rank == 4 and 15 or 10 }
        or case == "heavy-footing" and { rank == 4 and 5 or 6, 6 } or { 6 }
    equal(#strikes, #expected, "landed strikes")
    local hp = initial
    for i, damage in ipairs(expected) do
        equal(strikes[i], damage, "strike " .. i)
        hp = hp - damage
    end
    local buffer = case == "shield-lock" and rank * 2 or 0
    equal(defender.hitpoints, hp + buffer, "post-combat HP")
    equal(defender.variables.cp_temporary_hp or 0, buffer, "post-combat buffer")
    say(string.format("HITS %s; HP %d -> %d; buffer %d", table.concat(strikes, ","), initial,
        defender.hitpoints, buffer))
    if case == "shield-lock" then
        equal(attacker.hitpoints, attacker.max_hitpoints, "no ranged retaliation")
        post_combat = hp
        say("END TURN")
    else
        say("PASS")
    end
end

function actions.cp_capture_shield_hit()
    local ctx = wesnoth.current.event_context
    strikes[#strikes + 1] = ctx.damage_inflicted or wml.variables.damage_inflicted
end

function actions.cp_capture_shield_refresh()
    if case ~= "shield-lock" then return end
    equal(wesnoth.current.side, 2, "defender refresh side")
    equal(defender.hitpoints, post_combat, "refresh HP without incidental recovery")
    equal(defender.variables.cp_temporary_hp or 0, 0, "expired buffer")
    say(string.format("REFRESH HP %d; buffer 0", defender.hitpoints))
    say("PASS")
end
