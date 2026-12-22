-- Loaded only in the staged Rider proof scenario.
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
local auras = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/combat_auras.lua")
local cases = { momentum = "Momentum", recon = "Recon", trailblazer = "Trailblazer", second_wind = "Second Wind" }
local case, rank, rider, enemy, day_vision, kills, steps, total

local function log(format, ...)
    std_print("RIDER " .. string.format(format, ...))
end

local function equal(label, actual, expected)
    assert(actual == expected, string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
end

local function buy(branch, count)
    for _ = 1, count do
        unlock(rider, branch)
        rider.experience = progression.cost(progression.hero_rank(rider))
        assert(progression.purchase(rider, branch), "Cannot purchase " .. branch)
    end
    equal(branch, progression.rank(rider, branch), count)
end

local function witness(x, y, id, wounded)
    local unit = units.create { type = "CP_NE_Ranged_0", id = id, side = 2, random_traits = false, facing = "s" }
    unit.variables.cp_lane = "north"
    auras.attach(unit)
    if wounded then unit.hitpoints = 1 end
    units.to_map(unit, x, y)
    return unit
end

local function counter(label, moves, attacks, hp)
    equal(label .. " moves", rider.moves, moves)
    equal(label .. " attacks", rider.attacks_left, attacks)
    equal(label .. " HP", rider.hitpoints, hp)
    log("%s at %d,%d: moves=%d/%d attacks=%d HP=%d/%d", label,
        rider.x, rider.y, rider.moves, rider.max_moves, rider.attacks_left, rider.hitpoints, rider.max_hitpoints)
end

function actions.cp_rider_proof_setup(cfg)
    case, rank, kills, steps = cfg.case, cfg.rank, 0, 0
    rider = units.create { type = "CP_Hero_Rider", id = "rider_proof", side = 1, canrecruit = true,
        random_traits = false, upkeep = "loyal", facing = "ne" }
    rider.variables.cp_hero = true
    progression.initialize(rider, true)
    if case == "momentum" then
        -- Identical prerequisites. Trailblazer does not alter grass cost; Recon adds one move to both boards.
        buy("trailblazer", 4)
        buy("recon", 2)
    elseif case == "second_wind" then
        -- Stage unlocked Momentum without changing the board's movement or HP.
        for _, spec in ipairs(progression.catalog[rider.type].branches) do
            if spec.id == "momentum" then rider.variables.cp_hero_rank = spec.ranks[1].min_rank; break end
        end
        buy("momentum", 1)
    end
    buy(case, rank)
    rider.moves, rider.resting = rider.max_moves, false
    if case == "second_wind" then rider.hitpoints = 20 end
    local x = case == "trailblazer" and 4 or 3
    units.to_map(rider, x, 5)
    log("board=%s R%d hero_rank=%d momentum=%d recon=%d trailblazer=%d second_wind=%d",
        cases[case], rank, progression.hero_rank(rider), progression.rank(rider, "momentum"),
        progression.rank(rider, "recon"), progression.rank(rider, "trailblazer"),
        progression.rank(rider, "second_wind"))

    if case == "momentum" or case == "second_wind" then
        -- Guarantee a hit without changing damage, strikes, resistance or animations.
        rider:add_modification("object", { id = "cp_rider_proof_hit", silent = true,
            tag.effect { apply_to = "attack",
                tag.set_specials { mode = "append", tag.chance_to_hit { add = 100 } },
            },
        })
        total = case == "momentum" and 6 or 2
        for i = 1, total do
            local creep = witness(x + i - 1, 4, "rider_creep_" .. i, true)
            equal("melee lance", rider.attacks[1].range, "melee")
            equal("no melee reply", creep.attacks[1].range, "ranged")
            equal("creep weapons", #creep.attacks, 1)
            equal("creep level", creep.level, 0)
        end
        counter("baseline", case == "momentum" and 9 or 8, 1, case == "momentum" and 39 or 20)
    elseif case == "recon" then
        day_vision = rider.vision
        -- The witness stands one hex past daylight vision.
        enemy = witness(rider.x + day_vision + 1, 4, "rider_vision_witness", false)
        equal("daylight-edge distance", wesnoth.map.distance_between(rider.x, rider.y, enemy.x, enemy.y), day_vision + 1)
    elseif case == "trailblazer" then
        -- Forest then swamp: all 7 moves at rank 0.
        local _, cost = wesnoth.paths.find_path(rider, 6, 5)
        equal("corridor path cost", cost, rank == 4 and 2 or rider.max_moves)
        equal("wall impassable", rider:movement_on("Xv") > rider.max_moves, true)
        log("path: (4,5) to (6,5), stock path cost=%d, starts at %d moves", cost, rider.moves)
    end
    actions.redraw { clear_shroud = true }
    log("READY")
end

function actions.cp_rider_proof_kill()
    if not total then return end
    local ctx = wesnoth.current.event_context
    local victim = units.get(ctx.x1, ctx.y1)
    if not victim or not victim.id:match("^rider_creep_") then return end
    kills = kills + 1
    equal("active attacker side", wesnoth.current.side, 1)
    equal("killer", units.get(ctx.x2, ctx.y2).id, rider.id)
    equal("kill order", victim.id, "rider_creep_" .. kills)
    equal("attack from x", rider.x, 2 + kills)
    equal("attack from y", rider.y, 5)
    local moves, attacks, hp = 0, 0, 39
    if case == "momentum" then
        if kills <= rank then
            moves, attacks = rank == 5 and 9 or ({ 4, 2, 1, 1 })[kills], 1
        end
        equal("Momentum used", rider.variables.cp_momentum_used, math.min(kills, rank))
        equal("Second Wind not used", rider.variables.cp_second_wind_turn, nil)
    else
        moves, attacks = kills == 1 and 4 or 0, kills == 1 and 1 or 0
        hp = rank == 4 and 28 or 20
        equal("Second Wind use", rider.variables.cp_second_wind_turn, rank == 4 and wesnoth.current.turn or nil)
    end
    counter("kill " .. kills, moves, attacks, hp)
    if (case == "momentum" and kills == rank + 1) or (case == "second_wind" and kills == total) then
        local remaining = total - kills
        for i = kills + 1, total do equal("unspent creep HP", units.get("rider_creep_" .. i).hitpoints, 1) end
        log("PASS %s R%d kills=%d live witnesses=%d", cases[case], rank, kills, remaining)
    end
end

function actions.cp_rider_proof_move()
    if case ~= "trailblazer" then return end
    local ctx = wesnoth.current.event_context
    if ctx.y1 ~= 5 or units.get(ctx.x1, ctx.y1).id ~= rider.id then return end
    steps = steps + 1
    equal("route hex x", ctx.x1, 4 + steps)
    local terrain = wesnoth.current.map[{ ctx.x1, ctx.y1 }]
    local cost = rider:movement_on(terrain)
    equal("entered hex cost", cost, rank == 4 and 1 or ({ 3, 4 })[steps])
    log("entered %d,%d (%s) with cost %d", ctx.x1, ctx.y1, terrain, cost)
end

function actions.cp_rider_proof_arrive()
    if case ~= "trailblazer" or rider.x ~= 6 then return end
    equal("route length", steps, 2)
    counter("arrival", rank == 4 and rider.max_moves - 2 or 0, 1, rider.max_hitpoints)
    log("PASS Trailblazer R%d", rank)
end

function actions.cp_rider_proof_fog()
    if case ~= "recon" or wesnoth.current.side ~= 1 then return end
    if not rider then return end
    actions.redraw { clear_shroud = true }
    local tod = wesnoth.schedule.get_time_of_day(nil).id
    local night = tod == "first_watch"
    local expected = not night or rank == 1
    equal("stationary Rider x", rider.x, 3)
    equal("stationary Rider y", rider.y, 5)
    equal("only allied scout", #units.find_on_map { side = 1 }, 1)
    equal("active viewer", wesnoth.interface.get_viewing_side(), 1)
    equal("vision points", rider.vision, night and rank == 0 and day_vision - 2 or day_vision)
    equal("native fog", wesnoth.sides[1]:is_fogged(enemy.x, enemy.y), not expected)
    equal("witness visibility", enemy:matches { tag.filter_vision { side = 1, visible = true } }, expected)
    log("fog: %s viewer=1 Rider=%d,%d vision=%d witness=%d,%d visible=%s",
        tod, rider.x, rider.y, rider.vision, enemy.x, enemy.y, tostring(expected))
    if night then log("PASS Recon R%d", rank) end
end
