-- General and Guard Aura: stage the board and observe stock commands.
local actions, units = wesnoth.wml_actions, wesnoth.units
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local traits = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
local stage = {}

local function log(message, ...)
    std_print("GENERAL #327 " .. string.format(message, ...))
end

local function buy(unit, branch, count, isolate)
    local initial = progression.rank(unit, branch)
    local steps
    if isolate then
        for _, spec in ipairs(progression.rework_catalog[unit.type].branches) do
            if spec.id == branch then steps = spec.ranks; break end
        end
    end
    for i = 1, count do
        if steps then
            unit.variables.cp_hero_rank = math.max(progression.hero_rank(unit), steps[initial + i].min_rank)
        end
        unit.experience = progression.cost(progression.hero_rank(unit))
        assert(progression.purchase(unit, branch), "Cannot purchase " .. branch)
        assert(unit.experience == 0)
    end
    assert(progression.rank(unit, branch) == initial + count)
end

local function hero(id, kind, side, x, y, hp)
    local unit = units.create { id = id, type = "CP_Hero_" .. kind, side = side, canrecruit = id == "aura_source",
        random_traits = false, facing = side == 1 and "ne" or "sw", upkeep = "loyal" }
    unit.variables.cp_hero = true
    progression.initialize(unit, true)
    unit.hitpoints = hp or unit.max_hitpoints
    unit.variables.cp_took_damage = true -- No safe-turn regeneration on the comparison refresh.
    unit.resting = false
    units.to_map(unit, x, y)
    return unit
end

local function unit(id)
    return (assert(units.get(id), "Missing " .. id))
end

local function distance(a, b)
    return wesnoth.map.distance_between(a.x, a.y, b.x, b.y)
end

local function board()
    local roster = units.find_on_map {}
    table.sort(roster, function(a, b) return a.id < b.id end)
    for _, u in ipairs(roster) do
        assert(u.side == 1 or u.side == 2, "Unexpected army side")
        assert(wesnoth.current.map[{u.x, u.y}] == "Gg", "Expected bare grass")
        log("board %s %s side=%d at=(%d,%d) facing=%s HP=%d/%d moves=%d attacks=%d", u.id, u.type,
            u.side, u.x, u.y, u.facing, u.hitpoints, u.max_hitpoints, u.moves, u.attacks_left)
    end
end

local function forecast(attacker, defender, damage, strikes, chance)
    assert(distance(attacker, defender) == 1)
    local _, _, weapon = wesnoth.simulate_combat(attacker, 1, defender)
    assert(weapon.damage == damage and weapon.num_blows == strikes and weapon.chance_to_hit == chance,
        string.format("%s -> %s: expected %d x %d at %d%%, got %d x %d at %d%%", attacker.id,
            defender.id, damage, strikes, chance, weapon.damage, weapon.num_blows, weapon.chance_to_hit))
    log("forecast %s (%d,%d) -> %s (%d,%d): %d x %d at %d%%", attacker.id, attacker.x, attacker.y,
        defender.id, defender.x, defender.y, weapon.damage, weapon.num_blows, weapon.chance_to_hit)
end

local function buffer(id, hp, maximum, amount)
    local u = unit(id)
    assert(u.hitpoints == hp and u.max_hitpoints == maximum
        and (u.variables.cp_temporary_hp or 0) == amount, "Unexpected HP/buffer on " .. id)
    assert(u.variables.cp_temporary_hp_side == (amount > 0 and 1 or nil))
    log("HP %s: %d/%d temporary=%d", id, hp, maximum, amount)
end

function actions.cp_capture_general_clear()
    assert(wml.variables.cp_hero_rework == true)
    for _, u in ipairs(units.find_on_map {}) do u:erase() end
    assert(wesnoth.sides[1].controller == "human" and wesnoth.sides[2].controller == "human")
    for _, side in ipairs(wesnoth.sides) do
        if side.side > 2 then assert(side.controller == "null", "Non-player sides must be inactive") end
        side.fog, side.shroud = false, false
    end
    for _, hex in ipairs(wesnoth.map.find { x = 16, y = 24, radius = 12 }) do
        wesnoth.interface.remove_item(hex.x, hex.y)
    end
    actions.terrain { x = 16, y = 24, radius = 12, terrain = "Gg" }
    actions.time_area { id = "cp_capture_neutral_time", x = 16, y = 24, radius = 12,
        wml.tag.time { id = "neutral_time", name = "Neutral Time", image = "misc/time-schedules/default/schedule-dusk.png",
            lawful_bonus = 0 } }
end

local function setup(case, rank)
    stage.case, stage.rank = case, rank
    if case == "grand-rally" then
        local general = hero("aura_source", "General", 1, 11, 24)
        buy(general, "leadership", 2)
        for _ = 1, 2 do
            buy(general, "formation", 1) -- Defense-only; no effect in either opening forecast.
            buy(general, "leadership", 1)
        end
        buy(general, "grand_rally", rank)
        assert(progression.hero_rank(general) == 6 + rank)
        local five = hero("five", "Shieldbearer", 1, 16, 23, 32)
        local six = hero("six", "Shieldbearer", 1, 17, 26, 32)
        local target_five = hero("target_five", "Pyromancer", 2, 17, 23)
        local target_six = hero("target_six", "Pyromancer", 2, 18, 26)
        assert(distance(general, five) == 5 and distance(general, six) == 6)
        forecast(five, target_five, rank == 5 and 12 or 10, 2, 60)
        forecast(six, target_six, 10, 2, 60)
        buffer("five", 32, 46, 0)
        buffer("six", 32, 46, 0)
        log("ranks Leadership=4 Formation=2 Grand Rally=%d; witnesses at distance 5 and 6", rank)
    elseif case == "reserve-orders" then
        local general = hero("aura_source", "General", 1, 16, 24)
        buy(general, "reserve_orders", rank, true)
        local shield = hero("shield", "Shieldbearer", 1, 15, 24, 27)
        local archer = hero("archer", "Archer", 1, 17, 24, 23)
        hero("opponent", "Vanguard", 2, 19, 26)
        assert(distance(general, shield) == 1 and distance(general, archer) == 1)
        assert(shield.hitpoints > archer.hitpoints and shield.hitpoints * archer.max_hitpoints
            < archer.hitpoints * shield.max_hitpoints)
        buffer("shield", 27, 46, 0)
        buffer("archer", 23, 36, 0)
        log("ranks Reserve Orders=4 Grand Rally=0; raw HP and HP-percent select opposite allies")
    else
        local guard = case == "guard-aura"
        local source = hero("aura_source", guard and "Shieldbearer" or "General", 1, 14, 24)
        buy(source, case:gsub("-", "_"), rank, true)
        local ally = hero("ally", case == "leadership" and "Shieldbearer" or "Vanguard", 1, 16, 24)
        local enemy = hero("enemy", case == "formation" and "Frostcaller"
            or guard and "Vanguard" or "Pyromancer", 2, 17, 24)
        assert(distance(source, ally) == 2)
        if case == "formation" then
            assert(enemy.attacks[1].type == "cold" and traits.auras(ally).formation == 0)
            forecast(enemy, ally, 11, 2, 60)
        elseif guard then
            assert(traits.auras(ally).guard == 0)
            forecast(enemy, ally, 8, 3, 60)
        elseif case == "leadership" then
            forecast(ally, enemy, 10, 2, 60)
        else
            assert(case == "good-fortune")
            forecast(ally, enemy, 8, 3, 60)
        end
        log("ranks %s=4 Grand Rally=0; only the aura source will move", case)
    end
    for _, u in ipairs(units.find_on_map { side = 1 }) do
        u.moves, u.attacks_left = u.max_moves, u.max_attacks
    end
    board()
    wesnoth.interface.zoom(1.5, false)
    wesnoth.interface.scroll_to_hex(16, 24, false, true)
    actions.redraw {}
    log("READY %s R%d", case, rank)
end

function actions.cp_capture_general_refresh(cfg)
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    log("refresh side=%d turn=%d", side, turn)
    if side == 1 and turn == 1 then
        setup(cfg.case, cfg.rank)
    elseif side == 1 and turn == 2 then
        if stage.case == "grand-rally" then
            local granted = stage.rank == 5 and 2 or 0
            buffer("five", 32 + granted, 46 + granted, granted)
            buffer("six", 32, 46, 0)
        elseif stage.case == "reserve-orders" then
            buffer("shield", 35, 54, 8)
            buffer("archer", 23, 36, 0)
        else return end
        log("PASS %s R%d after stock side %d turn %d refresh", stage.case, stage.rank, side, turn)
    elseif side == 2 and (stage.case == "formation" or stage.case == "guard-aura") then
        local guard = stage.case == "guard-aura"
        if turn == 1 then
            forecast(unit("enemy"), unit("ally"), guard and 8 or 11, guard and 3 or 2, 60)
            log("CONTROL side 2 turn 1")
        elseif turn == 2 then
            local values = traits.auras(unit("ally"))
            assert(stage.moved and (guard and values.guard or values.formation) == 20)
            forecast(unit("enemy"), unit("ally"), guard and 6 or 9, guard and 3 or 2, 60)
            log("PASS %s R4 after stock side 2 turn 2 refresh", stage.case)
        end
    end
end

function actions.cp_capture_general_move()
    assert(not stage.moved)
    local general, ally, enemy = unit("aura_source"), unit("ally"), unit("enemy")
    assert(general.x == 15 and general.y == 24 and distance(general, ally) == 1)
    assert(ally.x == 16 and ally.y == 24 and enemy.x == 17 and enemy.y == 24)
    assert(general.moves == general.max_moves - 1)
    stage.moved = true
    board()
    log("MOVED aura source to (15,24), distance 1")
    if stage.case == "good-fortune" then
        forecast(ally, enemy, 8, 3, 80)
        log("PASS good-fortune R4 after native General move")
    elseif stage.case == "leadership" then
        forecast(ally, enemy, 12, 2, 60)
        log("PASS leadership R4 after native General move")
    end
end
