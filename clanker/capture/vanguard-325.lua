-- Private Vanguard proof stage. Loaded only by vanguard-325.py.
local units, actions, tag = wesnoth.units, wesnoth.wml_actions, wml.tag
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
local vanguard, enemy, ally, case, rank
local hits, initial_hp = 0, 30

local function evidence(fmt, ...)
    std_print("VANGUARD " .. string.format(fmt, ...))
end

local function spawn(kind, id, side, dx, dy)
    local unit = units.create { type = "CP_Hero_" .. kind, id = id, name = id,
        side = side, canrecruit = side == 1, random_traits = false, facing = side == 1 and "n" or "s" }
    unit.variables.cp_hero = true
    progress.initialize(unit, true)
    units.to_map(unit, x + dx, y + dy)
    unit.resting = false
    evidence("%s side %d at %d,%d HP %d/%d", id, side, unit.x, unit.y, unit.hitpoints, unit.max_hitpoints)
    return unit
end

local function check_rank(expected)
    assert(progress.rank(vanguard, case) == expected)
end

local function hold_state(buffer, label)
    assert(vanguard.hitpoints == initial_hp + buffer and vanguard.max_hitpoints == 42 + buffer)
    assert((vanguard.variables.cp_temporary_hp or 0) == buffer)
    assert(vanguard.variables.cp_temporary_hp_side == (buffer > 0 and 1 or nil))
    evidence("%s: Vanguard %d/%d HP, buffer %d; target %d HP", label,
        vanguard.hitpoints, vanguard.max_hitpoints, buffer, enemy.hitpoints)
end

local function anchor_forecasts()
    local _, _, incoming, reply = wesnoth.simulate_combat(enemy, 1, vanguard, 1)
    local _, _, opening, retaliation = wesnoth.simulate_combat(vanguard, 1, enemy, 1)
    -- Anchor Stance gives physical resistance on attack and defense.
    assert((rank == 4) == (incoming.damage < 11) and incoming.damage <= 11 and retaliation.damage == incoming.damage)
    assert(reply.damage == opening.damage and incoming.chance_to_hit == retaliation.chance_to_hit)
    evidence("R%d mace opening %d; mace retaliation %d; spear %d in both; mace chance %d%% in both",
        rank, incoming.damage, retaliation.damage, opening.damage, incoming.chance_to_hit)
end

local function intercept_forecast(distance, damage)
    local _, _, attack = wesnoth.simulate_combat(enemy, 1, ally, 1)
    assert(wesnoth.map.distance_between(vanguard.x, vanguard.y, ally.x, ally.y) == distance)
    assert(ally.x == x and ally.y == y and enemy.x == x and enemy.y == y - 1)
    assert(attack.damage == damage and attack.chance_to_hit == 60)
    evidence("Vanguard at %d,%d, distance %d: mace %d damage, %d%% chance", vanguard.x, vanguard.y,
        distance, attack.damage, attack.chance_to_hit)
end

function actions.cp_vanguard_setup(cfg)
    case, rank = cfg.case, tonumber(cfg.rank)
    assert(wml.variables.cp_hero_rework == true)
    for _, unit in ipairs(units.find_on_map {}) do unit:erase() end
    for _, side in ipairs(wesnoth.sides) do side.fog, side.shroud = false, false end
    for _, hex in ipairs(wesnoth.map.find { x = x, y = y, radius = 7 }) do
        wesnoth.interface.remove_item(hex.x, hex.y)
    end
    actions.terrain { x = x, y = y, radius = 7, terrain = "Gg" }
    local intercept = case == "intercept"
    local vanguard_side = case == "anchor_stance" and 2 or 1
    vanguard = spawn("Vanguard", "Vanguard", vanguard_side, intercept and 2 or 0, 0)
    assert(vanguard.__cfg.image == "units/human-loyalists/pikeman.png")
    enemy = spawn(case == "hold_ground" and "Archer" or "Shieldbearer",
        case == "hold_ground" and "Archer" or "Shieldbearer", 3 - vanguard_side, 0, -1)
    for _ = 1, case == "iron_constitution" and 0 or rank do
        unlock(vanguard, case)
        vanguard.experience = progress.cost(progress.hero_rank(vanguard))
        assert(progress.purchase(vanguard, case))
    end
    check_rank(case == "iron_constitution" and 0 or rank)
    evidence("%s R%d; grass, afternoon, seed 10", case, progress.rank(vanguard, case))
    if case == "hold_ground" then
        vanguard.hitpoints = initial_hp
        -- Model a recent wound so the next refresh cannot add safe-turn recovery.
        vanguard.variables.cp_took_damage = true
        -- Two real spear hits, with no melee retaliation; damage is unmodified.
        vanguard:add_modification("object", { id = "cp_capture_spear_hits",
            tag.effect { apply_to = "attack", name = "spear", set_attacks = 2,
                tag.set_specials { mode = "append", tag.chance_to_hit { value = 100, cumulative = false } } },
        })
        hold_state(0, "before combat")
    elseif case == "iron_constitution" then
        vanguard.hitpoints = initial_hp
        assert(vanguard.max_hitpoints == 42)
        evidence("R0 %d/%d HP; side %d turn %d", vanguard.hitpoints, vanguard.max_hitpoints,
            wesnoth.current.side, wesnoth.current.turn)
    elseif case == "anchor_stance" then
        anchor_forecasts()
    else
        ally = spawn("Pyromancer", "Pyromancer", 1, 0, 0)
        intercept_forecast(2, 10)
    end
    wesnoth.interface.zoom(2, false)
    wesnoth.interface.scroll_to_hex(x, y, false, true)
    actions.redraw {}
    evidence("READY")
end

function actions.cp_vanguard_buy()
    local ctx = wesnoth.current.event_context
    assert(case == "iron_constitution" and ctx.x1 == x and ctx.y1 == y)
    assert(wesnoth.current.side == 1 and wesnoth.current.turn == 1)
    for expected = 1, 4 do
        vanguard.experience = progress.cost(progress.hero_rank(vanguard))
        progress.advance(vanguard, 1)
        check_rank(expected)
        assert(vanguard.hitpoints == initial_hp and vanguard.max_hitpoints == 42 + 4 * expected)
        evidence("R%d %d/%d HP; side %d turn %d", expected, vanguard.hitpoints, vanguard.max_hitpoints,
            wesnoth.current.side, wesnoth.current.turn)
    end
    wesnoth.interface.deselect_hex()
    wesnoth.interface.highlight_hex(vanguard.x, vanguard.y)
    actions.redraw {}
    evidence("PASS")
end

function actions.cp_vanguard_hit()
    if case ~= "hold_ground" then return end
    local ctx = wesnoth.current.event_context
    assert(units.get(ctx.x1, ctx.y1).id == vanguard.id and units.get(ctx.x2, ctx.y2).id == enemy.id)
    hits = hits + 1
    assert(hits <= 2 and enemy.hitpoints == 36 - 8 * hits)
    assert(vanguard.variables.cp_hold_ground_turn == (rank == 4 and wesnoth.current.turn or nil))
    hold_state(2 * rank, "hit " .. hits)
    if hits == 1 then
        -- Refresh the stock sidebar during the pause between strikes.
        wesnoth.interface.deselect_hex()
        wesnoth.interface.highlight_hex(vanguard.x, vanguard.y)
        actions.redraw {}
        actions.delay { time = 1100 }
    end
end

function actions.cp_vanguard_attack_end()
    if case ~= "hold_ground" then return end
    assert(hits == 2 and vanguard.attacks_left == 0)
    hold_state(2 * rank, "after combat")
end

function actions.cp_vanguard_enter()
    if case ~= "intercept" then return end
    local ctx = wesnoth.current.event_context
    if ctx.x1 ~= x + 1 or ctx.y1 ~= y then return end
    assert(wesnoth.current.side == 1 and units.get(ctx.x1, ctx.y1).id == vanguard.id)
    intercept_forecast(1, 8)
end

function actions.cp_vanguard_refresh()
    -- Bypass the draft on side 2's first refresh, then restore its leader flag.
    if wesnoth.current.side == 2 and wesnoth.current.turn == 1 then
        local leader = case == "anchor_stance" and vanguard or enemy
        leader.canrecruit = true
    end
    if case == "hold_ground" and hits == 2 then
        if wesnoth.current.side == 2 then hold_state(2 * rank, "opposing refresh") end
        if wesnoth.current.side == 1 and wesnoth.current.turn == 2 then
            hold_state(0, "Vanguard refresh")
            assert(vanguard.attacks_left == 1)
            evidence("PASS")
        end
    elseif case == "anchor_stance" and wesnoth.current.side == 2 and wesnoth.current.turn == 1 then
        anchor_forecasts()
        evidence("PASS")
    elseif case == "intercept" and wesnoth.current.side == 2 and wesnoth.current.turn == 2 then
        intercept_forecast(1, 8)
        evidence("PASS")
    end
end
