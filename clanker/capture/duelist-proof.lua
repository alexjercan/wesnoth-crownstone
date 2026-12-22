-- Only loaded by the temporary Duelist proof profile.
local units, actions, tag = wesnoth.units, wesnoth.wml_actions, wml.tag
local interface = wesnoth.interface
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
local start = { x = 14, y = 7 }
local function south(n) return { x = start.x, y = start.y + n } end
local gate, goal = south(1), south(3)
local flank = wesnoth.map.get_direction(gate, "se")
local hero, witness, branch, rank, take
local strikes = {}
local original_roll, rolls

local function log(message) std_print("DUELIST " .. message) end

local function spawn(id, kind, side, hex, facing)
    local unit = units.create { id = id, type = kind, side = side, canrecruit = true,
        name = kind:gsub("^CP_Hero_", ""), random_traits = false, facing = facing, upkeep = "loyal" }
    if kind:match("^CP_Hero_") then
        unit.variables.cp_hero = true
        progression.initialize(unit, true)
    end
    units.to_map(unit, hex.x, hex.y)
    unit.moves = unit.max_moves
    unit.attacks_left = 1
    unit.resting = false
    return unit
end

local function vision(unit, side)
    return unit:matches { tag.filter_vision { side = side, visible = true } }
end

local function native_reach(unit, destination)
    for _, step in ipairs(wesnoth.paths.find_reach(unit, { viewing_side = unit.side })) do
        if step.x == destination.x and step.y == destination.y then return step.moves_left end
    end
    return nil
end

local function report_position(unit)
    log(string.format("%s side %d at %d,%d: HP %d/%d; moves %d/%d; attacks %d", unit.type, unit.side,
        unit.x, unit.y, unit.hitpoints, unit.max_hitpoints, unit.moves, unit.max_moves, unit.attacks_left))
end

local function camera()
    interface.zoom(2, false)
    interface.scroll_to_hex(gate, false, true)
    actions.redraw {}
end

local function forecast()
    local a, d = hero, witness
    if branch == "evasion" then a, d = d, a end
    assert(a.side == 1 and d.side == 2 and a.attacks_left == 1)
    assert(wesnoth.map.distance_between(a, d) == 1)
    local _, _, weapon = wesnoth.simulate_combat(a, 1, d)
    local damage, blows, chance = weapon.damage, weapon.num_blows, weapon.chance_to_hit
    local expected = branch == "flurry" and (rank == 0 and { 6, 4, 60 } or { 8, 6, 60 })
        or (rank == 0 and { 12, 2, 60 } or { 12, 2, 30 })
    assert(damage == expected[1] and blows == expected[2] and chance == expected[3],
        string.format("Forecast: got %d-%d at %d%%", damage, blows, chance))
    log(string.format("native forecast from %d,%d to %d,%d: %d-%d at %d%%", a.x, a.y, d.x, d.y,
        damage, blows, chance))
    if branch == "evasion" then
        local terrain = wesnoth.current.map[start]
        local defense = d:defense_on(terrain)
        assert(terrain == "Gg" and d:movement_on(terrain) == 1 and defense == 100 - expected[3])
        log(string.format("flat defense: %d%%", defense))
    end
end

local function force_strikes(unit, hit, count)
    local chance = { id = "cp_duelist_capture_chance", value = hit and 100 or 0 }
    unit:add_modification("object", { id = "cp_duelist_capture_two_exchanges",
        tag.effect { apply_to = "attack", set_attacks = count,
            tag.set_specials { mode = "append", tag.chance_to_hit(chance) } },
    })
end

function actions.cp_duelist_capture_clear()
    -- Keep normal scenario events. Leave no draft placeholders, towers or objective popups.
    for _, unit in ipairs(units.find_on_map {}) do unit:erase() end
    for side = 1, 2 do wesnoth.sides[side].objectives_changed = false end
end

function actions.cp_duelist_capture_setup(cfg)
    branch, rank, take = cfg.branch, cfg.rank, cfg.take
    assert(wml.variables.cp_hero_rework and wesnoth.current.turn == 2 and wesnoth.current.side == 1)
    assert(wesnoth.schedule.get_time_of_day(nil).id == "morning")
    assert(#units.find_on_map {} == 0, "A draft, wave or respawn entered the proof board")
    for _, side in ipairs(wesnoth.sides) do
        if side.side <= 2 then assert(side.controller == "human") else assert(side.controller == "null") end
        side.fog = take == "fog" and side.side <= 2
        side.shroud = false
    end

    local map = wesnoth.current.map
    for _, hex in ipairs(wesnoth.map.find { x = start.x, y = start.y, radius = 7 }) do
        interface.remove_item(hex.x, hex.y)
        map[hex] = take == "path" and "Qxu" or "Gg"
    end
    if take == "path" then
        for _, hex in ipairs { start, gate, south(2), goal, flank } do map[hex] = "Gg" end
    elseif take == "fog" then
        map[start] = "Gg^Fds"
    end

    local hero_side = branch == "evasion" and 2 or 1
    hero = spawn("cp_duelist_capture_hero", "CP_Hero_Duelist", hero_side, start, "s")
    local start_rank = 0
    for _, spec in ipairs(progression.catalog[hero.type].branches) do
        if spec.id == branch then
            for pick = 1, rank do start_rank = math.max(start_rank, spec.ranks[pick].min_rank - pick + 1) end
            break
        end
    end
    -- Keep this comparison free of unrelated skill effects.
    hero.variables.cp_hero_rank = start_rank
    for _ = 1, rank do
        unlock(hero, branch)
        hero.experience = progression.cost(progression.hero_rank(hero))
        assert(progression.purchase(hero, branch), "Cannot purchase " .. branch)
    end
    assert(progression.rank(hero, branch) == rank)
    assert(hero.__cfg.image == "units/human-loyalists/duelist.png" and hero.attacks[1].name == "saber")
    if branch == "ghost_step" then
        assert(hero.max_moves == 8 and hero.vision == 8, "Ghost Step did not retain movement and vision")
    end
    hero.moves = hero.max_moves
    local witness_type = (branch == "flurry" or branch == "evasion") and "CP_Hero_Javelineer"
        or (branch == "riposte" and "Orcish Warrior" or "CP_Hero_Vanguard")
    local witness_hex = take == "path" and flank or (take == "fog" and south(2) or gate)
    witness = spawn("cp_duelist_capture_witness", witness_type, 3 - hero_side, witness_hex, "n")

    log(string.format("%s R%d (%s); turn %d; hero terrain %s", branch, rank, take, wesnoth.current.turn, map[start]))
    report_position(hero)
    report_position(witness)
    if take == "path" then
        assert(wesnoth.map.distance_between(witness, gate) == 1 and wesnoth.map.distance_between(witness, south(2)) == 1)
        assert(vision(witness, 1))
        assert(hero:movement_on(map[south(4)]) > hero.max_moves)
        for _, hex in ipairs { gate, south(2), goal } do assert(hero:movement_on(map[hex]) == 1) end
        assert(native_reach(hero, gate) == (rank == 2 and 0 or 7))
        assert(native_reach(hero, goal) == (rank == 3 and 5 or nil))
        log(string.format("native reach: gate %s moves; goal %s moves", native_reach(hero, gate),
            tostring(native_reach(hero, goal))))
    elseif branch == "riposte" then
        force_strikes(hero, true, 2)
        force_strikes(witness, take == "reply-hit", 2)
        assert(hero.attacks[1].damage == 6 and hero.attacks[1].number == 2 and witness.attacks[1].number == 2)
    elseif branch == "critical_strike" then
        force_strikes(hero, true, 1)
        force_strikes(witness, false, 1)
        -- Isolate both sides of the R4 proc threshold; this is not a frequency proof.
        original_roll, rolls = mathx.random, 0
        mathx.random = function(limit, ...)
            if limit ~= 100 then return original_roll(limit, ...) end
            rolls = rolls + 1
            return take == "proc" and 40 or 41
        end
    elseif take == "forecast" then
        forecast()
    end
    camera()
    log("READY")
end

function actions.cp_duelist_capture_opposing_view()
    if take ~= "fog" then return end
    assert(wesnoth.current.side == 2 and wesnoth.current.turn == 2 and wesnoth.sides[2].fog)
    -- Recompute natural vision from the units; do not reveal or lift fog for either side.
    actions.redraw { clear_shroud = true, side = 2 }
    assert(not wesnoth.sides.is_fogged(2, start) and wesnoth.map.distance_between(witness, hero) == 2)
    assert(vision(hero, 2) == (rank == 3), "Unexpected concealment at distance two")
    camera()
    log(string.format("side 2: forest not fogged, scout distance 2, Duelist visible=%s", tostring(vision(hero, 2))))
    report_position(witness)
    local moves = native_reach(witness, gate)
    assert(moves == (rank == 3 and 0 or 4))
    log("scout reach to gate: " .. moves)
    log("OPPOSING VIEW")
end

function actions.cp_duelist_capture_select()
    if not hero then return end
    local side = take == "fog" and 2 or 1
    if wesnoth.current.side ~= side then return end
    local actor = (take == "fog" or branch == "evasion") and witness or hero
    local ctx = wesnoth.current.event_context
    assert(interface.get_viewing_side() == side and units.get(ctx.x1, ctx.y1).id == actor.id)
    log("ACTOR SELECTED")
end

function actions.cp_duelist_capture_move()
    if not hero then return end
    if take == "path" then
        local endpoint = rank == 2 and gate or goal
        assert(wesnoth.current.side == 1 and hero.x == endpoint.x and hero.y == endpoint.y
            and hero.moves == (rank == 2 and 0 or 5) and hero.attacks_left == 1, "Wrong path endpoint or counters")
        report_position(hero)
    elseif take == "fog" then
        assert(wesnoth.current.side == 2 and interface.get_viewing_side() == 2 and witness.x == gate.x
            and witness.y == gate.y and witness.moves == 0 and witness.attacks_left == 1
            and wesnoth.map.distance_between(witness, hero) == 1)
        assert(hero.x == start.x and hero.y == start.y and hero.hitpoints == 34 and witness.hitpoints == 42)
        assert(not wesnoth.sides.is_fogged(2, start) and vision(hero, 2), "Adjacency did not reveal the Duelist")
        log("active/viewing side 2: scout distance 1, Duelist visible=true")
        report_position(witness)
    else
        return
    end
    log("PASS")
end

function actions.cp_duelist_capture_strike(cfg)
    if branch ~= "riposte" and branch ~= "critical_strike" then return end
    local ctx = wesnoth.current.event_context
    assert(units.get(ctx.x1, ctx.y1).id == hero.id and units.get(ctx.x2, ctx.y2).id == witness.id)
    local amount = cfg.hit and tonumber(wml.variables.damage_inflicted) or 0
    strikes[#strikes + 1] = amount
    log(string.format("%s %s: %d HP", cfg.role, cfg.hit and "hit" or "miss", amount))
end

function actions.cp_duelist_capture_combat_end()
    if branch == "critical_strike" then
        mathx.random = original_roll
        local native = strikes[1]
        local extra = take == "proc" and native or 0
        assert(rolls == 1 and native > 0 and table.concat(strikes, ",") == native .. ",0")
        assert(witness.hitpoints == witness.max_hitpoints - native - extra and hero.hitpoints == hero.max_hitpoints)
        log(string.format("roll=%d; native=%d; extra=%d", take == "proc" and 40 or 41, native, extra))
        report_position(witness)
        log("PASS")
        return
    end
    if branch ~= "riposte" then return end
    local expected = take == "reply-hit" and "6,6,6,6" or "6,0,10,0"
    assert(table.concat(strikes, ",") == expected, "Wrong exchanges: " .. table.concat(strikes, ","))
    assert(hero.attacks_left == 0 and hero.moves == 0 and hero.hitpoints == (take == "reply-hit" and 22 or 34))
    assert(witness.hitpoints == (take == "reply-hit" and 46 or 42))
    assert(not hero.variables.cp_riposte_pending and not hero.variables.cp_riposte_damage)
    report_position(hero)
    report_position(witness)
    log("PASS")
end

function actions.cp_duelist_capture_end_turn()
    if take == "forecast" and wesnoth.current.side == 1 then
        assert(hero.hitpoints == hero.max_hitpoints and witness.hitpoints == witness.max_hitpoints
            and hero.attacks_left == 1 and witness.attacks_left == 1, "Forecast was not a non-combat comparison")
        forecast()
        log("PASS")
    end
end
