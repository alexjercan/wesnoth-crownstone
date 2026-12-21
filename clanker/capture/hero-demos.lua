-- Only loaded by the temporary ability capture profile.
local units, actions, tag = wesnoth.units, wesnoth.wml_actions, wml.tag
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local auras = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/combat_auras.lua")
local x, y = 16, 24
local cases = {}

local function at(...)
    local hex = { x = x, y = y }
    for _, dir in ipairs { ... } do
        hex = wesnoth.map.get_direction(hex.x, hex.y, dir)
    end
    return hex
end

local function distance(unit, hex)
    return wesnoth.map.distance_between(unit.x, unit.y, hex.x, hex.y)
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

local function buy(unit, branch, rank)
    for _ = 1, rank do
        unlock(unit, branch)
        unit.experience = progression.cost(progression.hero_rank(unit))
        assert(progression.purchase(unit, branch), "Cannot purchase " .. branch)
    end
    assert(progression.rank(unit, branch) == rank)
end

local function hero(kind, hex, side)
    local unit = units.create { type = "CP_Hero_" .. kind, side = side or 1, random_traits = false, facing = "n" }
    unit.variables.cp_hero = true
    progression.initialize(unit, true)
    units.to_map(unit, hex.x, hex.y)
    return unit
end

local function creep(hex, kind, side)
    local unit = units.create { type = "CP_" .. (kind or "NE_Creep_1"), side = side or 8,
        random_traits = false, facing = "s" }
    unit.variables.cp_lane = "north"
    auras.attach(unit)
    units.to_map(unit, hex.x, hex.y)
    return unit
end

local function one_hit(unit)
    -- Keep native damage, resistance, and animation. Only reduce strikes and remove hit RNG.
    unit:add_modification("object", { id = "cp_capture_one_hit",
        tag.effect { apply_to = "attack", set_attacks = 1,
            tag.set_specials { mode = "append", tag.chance_to_hit { add = 100 } },
        },
    })
end

local function attack(unit, target, retaliation)
    unit.attacks_left = 1
    wesnoth.sync.invoke_command("attack", { weapon = 0, defender_weapon = retaliation and 0 or -1,
        tag.source { x = unit.x, y = unit.y }, tag.destination { x = target.x, y = target.y },
    })
end

local function check_hp(log, entries)
    for _, entry in ipairs(entries) do
        local name, unit, before, after = table.unpack(entry)
        assert(unit.valid and unit.hitpoints == after,
            string.format("%s: expected %d HP but got %s", name, after, unit.valid and unit.hitpoints or "removed"))
        log(string.format("%s: %d -> %d HP", name, before, after))
    end
end

local function strike_case(log, unit, target, entries)
    one_hit(unit)
    for _, entry in ipairs(entries) do
        assert(entry[2].hitpoints == entry[3], "Unexpected starting HP: " .. entry[1])
    end
    -- These demos use defenders with no weapon in the attacker's range.
    assert(unit.attacks[1].range ~= target.attacks[1].range, "Unexpected retaliation")
    return function()
        attack(unit, target)
        check_hp(log, entries)
    end
end

cases.vanguard = function(log)
    local unit = hero("Vanguard", at())
    buy(unit, "sweeping_spear", 4)
    local target = creep(at("n"), "NE_Ranged_1")
    return strike_case(log, unit, target, {
        { "target", target, 23, 15 },
        { "left flank", creep(at("nw")), 28, 22 },
        { "right flank", creep(at("ne")), 28, 22 },
        { "rear", creep(at("s")), 28, 28 },
    })
end

cases.archer = function(log)
    local function arrange()
        local unit = hero("Archer", at())
        buy(unit, "chain_arrow", 2)
        local target, decoy = creep(at("n")), creep(at("nw", "nw"))
        assert(distance(target, decoy) == 2, "Decoy must be exactly two hexes from the target")
        return unit, target, decoy
    end
    local control, lone_target, lone_decoy = arrange()
    -- Before recording, prove that a two-hex decoy alone cannot continue the chain.
    strike_case(log, control, lone_target, {
        { "early stop: target", lone_target, 28, 20 },
        { "early stop: two-hex decoy", lone_decoy, 28, 28 },
    })()
    for _, unit in ipairs { control, lone_target, lone_decoy } do unit:erase() end
    wesnoth.interface.delay(1100)

    local unit, target, decoy = arrange()
    local neighbor = creep(at("n", "ne"))
    assert(distance(target, neighbor) == 1 and distance(neighbor, decoy) > 1)
    -- Only one legal destination for each bounce; the second returns to the target.
    return strike_case(log, unit, target, {
        { "target (direct + return)", target, 28, 16 },
        { "adjacent bounce", neighbor, 28, 24 },
        { "two-hex decoy", decoy, 28, 28 },
    })
end

cases.pyromancer = function(log)
    local unit = hero("Pyromancer", at())
    buy(unit, "fireburst", 4)
    local target = creep(at("n"))
    return strike_case(log, unit, target, {
        { "target", target, 28, 20 },
        { "near side of target", creep(at("nw")), 28, 24 },
        { "far side of target", creep(at("n", "n")), 28, 24 },
        { "near caster only", creep(at("se")), 28, 28 },
    })
end

cases.shieldbearer = function(log)
    local unit = hero("Shieldbearer", at())
    buy(unit, "aftershock", 3)
    local target = creep(at("n"), "NE_Ranged_1")
    return strike_case(log, unit, target, {
        { "target", target, 23, 13 },
        { "one hex from both sources (one hit)", creep(at("nw")), 28, 23 },
        { "two hexes from closest source", creep(at("ne", "ne")), 28, 25 },
    })
end

cases.duelist = function(log)
    local unit = hero("Duelist", at())
    buy(unit, "ghost_step", 4)
    buy(unit, "evasion", 2)
    buy(unit, "critical_strike", 5)
    local target = creep(at("n"), "NE_Ranged_1")
    local strike = strike_case(log, unit, target, { { "target", target, 23, 11 } })
    return function()
        assert(unit.attacks[1].damage == 6, "Unexpected base saber damage")
        strike()
        for _, stain in ipairs(wml.array_access.get("cp_critical_stains")) do
            if stain.x == target.x and stain.y == target.y then
                log("Critical x2: 6 base damage, 12 actual; stain on target hex")
                return
            end
        end
        error("Missing critical stain")
    end
end

cases.rider = function(log)
    local unit = hero("Rider", at())
    local target = hero("Vanguard", at("n"), 8)
    one_hit(unit)
    one_hit(target)
    local _, _, baseline_lance, baseline_spear = wesnoth.simulate_combat(unit, 1, target, 1)
    assert(baseline_lance.damage == 11 and baseline_spear.damage == 10, "Unexpected baseline strikes")
    buy(unit, "lance_charge", 4)
    return function()
        attack(unit, target, true)
        check_hp(log, { { "Vanguard (lance hit)", target, 42, 20 }, { "Rider (spear reply)", unit, 39, 19 } })
        log("Lance: 11 -> 22 damage; spear reply: 10 -> 20")
    end
end

local function approach(unit, hex)
    actions.move_unit { id = unit.id, to_x = hex.x, to_y = hex.y, force_scroll = false }
    assert(distance(unit, hex) == 0, "Aura source did not reach its mark")
    actions.redraw {}
    wesnoth.interface.delay(550)
end

cases.general = function(log)
    local general = hero("General", at("se", "se"))
    buy(general, "leadership", 4)
    local attacker = hero("Shieldbearer", at())
    local target = creep(at("n"), "NE_Ranged_1")
    assert(distance(general, attacker) == 2)
    one_hit(attacker)
    return function()
        attack(attacker, target)
        check_hp(log, { { "target outside Leadership", target, 23, 13 } })
        wesnoth.interface.delay(700)
        approach(general, at("se"))
        assert(distance(general, attacker) == 1)
        attack(attacker, target)
        check_hp(log, { { "target with Leadership", target, 13, 1 } })
    end
end

cases.frostcaller = function(log)
    local frost = hero("Frostcaller", at("n", "ne", "se"))
    buy(frost, "winter_dread", 4)
    local attacker = hero("Archer", at())
    local target = hero("Javelineer", at("n"), 8)
    assert(distance(frost, target) == 2)
    one_hit(attacker)
    one_hit(target)
    return function()
        attack(attacker, target, true)
        check_hp(log, { { "Archer before Winter Dread", attacker, 36, 26 },
            { "Javelineer before Winter Dread", target, 39, 32 } })
        wesnoth.interface.delay(700)
        approach(frost, at("ne"))
        assert(distance(frost, target) == 1)
        attack(attacker, target, true)
        check_hp(log, { { "Archer under weaker retaliation", attacker, 26, 18 },
            { "Javelineer inside Winter Dread", target, 32, 25 } })
    end
end

cases.lightkeeper = function(log)
    local light = hero("Lightkeeper", at())
    buy(light, "radiant_mend", 4)
    local ally = hero("Vanguard", at("nw"))
    local neighbor = creep(at("ne"), "SW_Creep_0", 1)
    local distant = creep(at("n", "n"), "SW_Creep_0", 1)
    ally.hitpoints, neighbor.hitpoints, distant.hitpoints = 25, 9, 9
    ally.status.slowed, ally.variables.cp_took_damage = true, true
    assert(distance(light, ally) == 1 and distance(light, neighbor) == 1 and distance(light, distant) == 2)
    return function()
        -- Run the scenario's own start-of-turn recovery action on the staged board.
        actions.cp_refresh {}
        check_hp(log, { { "adjacent hero", ally, 25, 33 }, { "adjacent creep", neighbor, 9, 17 },
            { "distant creep", distant, 9, 9 } })
        assert(not ally.status.slowed, "Radiant Mend did not clear slow")
        log("Adjacent hero cleansed of slow")
    end
end

function actions.cp_capture_hero_demo(cfg)
    assert(wml.variables.cp_hero_rework == true, "Rework must be enabled")
    local setup = assert(cases[cfg.demo], "Unknown ability demo")
    local function log(message) std_print("ABILITY DEMO " .. cfg.demo .. " " .. message) end
    for _, unit in ipairs(units.find_on_map {}) do unit:erase() end
    for _, side in ipairs(wesnoth.sides) do side.fog, side.shroud = false, false end
    for _, hex in ipairs(wesnoth.map.find { x = x, y = y, radius = 5 }) do
        wesnoth.interface.remove_item(hex.x, hex.y)
    end
    actions.terrain { x = x, y = y, radius = 5, terrain = "Gg" }
    local demonstrate = setup(log)
    wesnoth.interface.zoom(2, false)
    wesnoth.interface.scroll_to_hex(x, y, false, true)
    actions.redraw {}
    wesnoth.interface.delay(250)
    log("READY")
    wesnoth.interface.delay(1700)
    demonstrate()
    wesnoth.interface.delay(1500)
    log("PASS")
    -- Keep the board visible until the recorder sends its stop command.
    wesnoth.interface.delay(10000)
end
