-- Private Archer proof stage. Loaded only by archer-325.py.
local units, actions, ui = wesnoth.units, wesnoth.wml_actions, wesnoth.interface
local progress = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")

-- Later ranks need a minimum hero level. Raise the level without buying other skills.
local function unlock(unit, id)
    for _, branch in ipairs(progress.catalog[unit.type].branches) do
        if branch.id == id then
            local step = assert(branch.ranks[progress.rank(unit, id) + 1], id .. " is already maxed")
            unit.variables.cp_hero_rank = math.max(progress.hero_rank(unit), step.min_rank)
        end
    end
end
local x, y = 16, 24
local archer, target, case, rank
local strike, hp = 0, nil
local selected = {}

local function evidence(fmt, ...)
    std_print("ARCHER " .. string.format(fmt, ...))
end

local function spawn(kind, id, side, row)
    local unit = units.create { type = kind, id = id, name = id, side = side,
        canrecruit = true, random_traits = false, facing = row < y and "s" or "n" }
    if kind:match("^CP_Hero_") then
        unit.variables.cp_hero = true
        progress.initialize(unit, true)
    end
    units.to_map(unit, x, row)
    unit.resting = false
    evidence("%s side %d at %d,%d HP %d/%d", id, side, unit.x, unit.y, unit.hitpoints, unit.max_hitpoints)
    return unit
end

local function visible(unit)
    return unit:matches { wml.tag.filter_vision { side = 2, visible = true } }
end

local function forecast(attacker, defender)
    local _, _, opening, reply = wesnoth.simulate_combat(attacker, 1, defender, 1)
    local opens_with_bow = attacker == archer
    local bow, fireball = opening, reply
    if not opens_with_bow then bow, fireball = reply, opening end
    assert(archer.x == x and archer.y == y and target.x == x and target.y == y - 1)
    local expected_chance = case == "aimed_shot" and (opens_with_bow and 50 + 10 * rank or 50) or 60
    local expected_damage = 8 + (case == "quiet_draw" and not opens_with_bow and rank or 0)
    evidence("%s opens %d,%d to %d,%d: %dx%d at %d%%; reply %dx%d at %d%%", attacker.id,
        attacker.x, attacker.y, defender.x, defender.y, opening.damage, opening.num_blows, opening.chance_to_hit,
        reply.damage, reply.num_blows, reply.chance_to_hit)
    assert(bow.chance_to_hit == expected_chance and bow.damage == expected_damage and bow.num_blows == 3)
    assert(fireball.chance_to_hit == (case == "aimed_shot" and 60 or 50))
    assert(fireball.damage == 8 and fireball.num_blows == 3)
end

function actions.cp_archer_setup(cfg)
    case, rank = cfg.case, cfg.rank
    assert(wesnoth.current.side == 1 and wesnoth.current.turn == 2)
    assert(wml.variables.cp_hero_rework and #units.find_on_map {} == 0)
    for _, side in ipairs(wesnoth.sides) do
        assert(side.controller == (side.side <= 2 and "human" or "null"))
    end
    local map = wesnoth.current.map
    for _, hex in ipairs(wesnoth.map.find { x = x, y = y, radius = 8 }) do
        ui.remove_item(hex.x, hex.y)
        map[hex] = "Gg"
    end
    local wood, aimed, quiet = case == "woodcraft", case == "aimed_shot", case == "quiet_draw"
    if wood or quiet then map[{x, y}] = "Gg^Fds" end
    if aimed then map[{x, y - 1}] = "Hh" end
    local archer_side = quiet and 2 or 1
    archer = spawn("CP_Hero_Archer", "Archer", archer_side, y)
    target = spawn(case == "steady_aim" and "Orcish Warrior" or wood and "CP_Hero_Vanguard" or "CP_Hero_Pyromancer",
        case == "steady_aim" and "Orcish Warrior" or wood and "Vanguard" or "Pyromancer",
        3 - archer_side, y - (wood and 2 or 1))
    for _ = 1, rank do
        unlock(archer, case)
        archer.experience = progress.cost(progress.hero_rank(archer))
        assert(progress.purchase(archer, case))
    end
    assert(progress.rank(archer, case) == rank)
    assert(archer.__cfg.image == "units/elves-wood/marksman.png" and archer.attacks[1].name == "bow")
    archer.moves = archer.max_moves
    evidence("%s R%d; Archer %s, witness %s; turn %d", case, rank, map[archer], map[target], wesnoth.current.turn)
    if case == "steady_aim" then
        assert(progress.rank(archer, "chain_arrow") == 0)
        for _, weapon in ipairs(target.attacks) do assert(weapon.range == "melee") end
        -- One extra bow strike permits the test sequence within one combat.
        -- Damage and hit chance still come from the normal weapon/terrain.
        archer:add_modification("object", { id = "cp_capture_archer_four_bow_strikes",
            wml.tag.effect { apply_to = "attack", name = "bow", set_attacks = 4 } })
        local _, _, opening = wesnoth.simulate_combat(archer, 1, target)
        evidence("starting bow %dx%d at %d%%; no ranged reply", opening.damage, opening.num_blows, opening.chance_to_hit)
        assert(opening.damage == 8 and opening.num_blows == 4 and opening.chance_to_hit == 60)
        hp = target.hitpoints
    elseif aimed then
        forecast(archer, target)
    elseif quiet then
        forecast(target, archer)
    end
    ui.zoom(2, false)
    ui.scroll_to_hex(x, y, false, true)
    actions.redraw {}
    evidence("READY")
end

function actions.cp_archer_refresh()
    if not archer or wesnoth.current.side ~= 2 or wesnoth.current.turn ~= 2 then return end
    if case == "woodcraft" then
        actions.redraw { clear_shroud = true, side = 2 }
        assert(wesnoth.sides[2].fog and not wesnoth.sides.is_fogged(2, x, y))
        assert(wesnoth.map.distance_between(archer, target) == 2)
        assert(visible(archer) == (rank == 3))
        evidence("side 2, forest in vision, scout distance 2, Archer visible=%s", tostring(visible(archer)))
    elseif case == "aimed_shot" or case == "quiet_draw" then
        forecast(case == "aimed_shot" and target or archer, case == "aimed_shot" and archer or target)
    end
    ui.scroll_to_hex(x, y, false, true)
    evidence("OPPOSING VIEW")
end

function actions.cp_archer_select()
    if not archer then return end
    local ctx = wesnoth.current.event_context
    local actor = units.get(ctx.x1, ctx.y1)
    assert(wesnoth.current.side == ui.get_viewing_side() and actor.side == wesnoth.current.side)
    selected[actor.side] = actor.id
    evidence("active/viewing side %d selected %s at %d,%d", actor.side, actor.id, actor.x, actor.y)
    if case == "woodcraft" and rank == 3 and actor == target then
        assert(visible(archer) and wesnoth.map.distance_between(archer, target) == 2)
        evidence("PASS")
    end
end

function actions.cp_archer_move()
    if case ~= "woodcraft" then return end
    assert(rank == 4 and wesnoth.current.side == 2 and ui.get_viewing_side() == 2)
    assert(target.x == x and target.y == y - 1 and wesnoth.map.distance_between(archer, target) == 1)
    assert(archer.x == x and archer.y == y and target.moves == 0 and target.attacks_left == 1)
    assert(not wesnoth.sides.is_fogged(2, x, y) and visible(archer))
    evidence("side 2 moved scout to %d,%d; distance 1, Archer visible=true; scout %d moves/%d attack",
        target.x, target.y, target.moves, target.attacks_left)
    evidence("PASS")
end

function actions.cp_archer_strike(cfg)
    if case ~= "steady_aim" then return end
    strike = strike + 1
    local ctx = wesnoth.current.event_context
    assert(units.get(ctx.x1, ctx.y1) == archer and units.get(ctx.x2, ctx.y2) == target)
    local hit, damage = cfg.hit, hp - target.hitpoints
    evidence("strike %d: %s, %d damage, target %d HP", strike, hit and "hit" or "miss", damage, target.hitpoints)
    assert(damage == ({ 8, 9, 0, 8 })[strike] and hit == (strike ~= 3), "Unexpected native strike")
    hp = target.hitpoints
    ui.deselect_hex()
    ui.highlight_hex(target.x, target.y)
    actions.redraw {}
    actions.delay { time = 1000 }
end

function actions.cp_archer_attack_end()
    if case ~= "steady_aim" then return end
    assert(strike == 4 and archer.attacks_left == 0 and target.hitpoints == target.max_hitpoints - 25)
    assert(not archer.variables.cp_steady_hits)
    evidence("PASS")
end

function actions.cp_archer_end_turn()
    if archer and wesnoth.current.side == 2 and (case == "aimed_shot" or case == "quiet_draw") then
        assert(selected[archer.side] == archer.id and selected[target.side] == target.id)
        assert(archer.hitpoints == archer.max_hitpoints and target.hitpoints == target.max_hitpoints)
        assert(archer.attacks_left == 1 and target.attacks_left == 1)
        evidence("PASS")
    end
end
