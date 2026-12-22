-- Only loaded by the temporary Aftershock capture profile.
-- aftershock.py supplies the local rank when it stages this file.
local units, actions, tag = wesnoth.units, wesnoth.wml_actions, wml.tag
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
local x, y = 16, 24
local expected = {
    { 3, 0, 0 },
    { 5, 0, 0 },
    { 5, 3, 0 },
    { 5, 3, 1 },
    { 10, 5, 3 },
}

local function at(...)
    local hex = { x = x, y = y }
    for _, dir in ipairs { ... } do
        hex = wesnoth.map.get_direction(hex.x, hex.y, dir)
    end
    return hex
end

local function buy(unit, branch, count)
    for _ = 1, count do
        unlock(unit, branch)
        unit.experience = progression.cost(progression.hero_rank(unit))
        assert(progression.purchase(unit, branch), "Cannot purchase " .. branch)
    end
    assert(progression.rank(unit, branch) == count)
end

local function place(kind, hex, side)
    local unit = units.create { type = "CP_" .. kind, side = side, random_traits = false,
        facing = side == 1 and "n" or "s" }
    if side == 1 then
        unit.variables.cp_hero = true
        progression.initialize(unit, true)
    else
        unit.variables.cp_lane = "north"
        auras.attach(unit)
    end
    units.to_map(unit, hex.x, hex.y)
    return unit
end

local function distance(a, b)
    return wesnoth.map.distance_between(a.x, a.y, b.x, b.y)
end

function actions.cp_capture_hero_demo(cfg)
    assert(cfg.demo == "shieldbearer" and wml.variables.cp_hero_rework == true)
    local amounts = assert(expected[rank], "Unknown Aftershock rank")
    local function log(message) std_print("ABILITY DEMO shieldbearer " .. message) end
    for _, unit in ipairs(units.find_on_map {}) do unit:erase() end
    for _, side in ipairs(wesnoth.sides) do side.fog, side.shroud = false, false end
    for _, hex in ipairs(wesnoth.map.find { x = x, y = y, radius = 5 }) do
        wesnoth.interface.remove_item(hex.x, hex.y)
    end
    actions.terrain { x = x, y = y, radius = 5, terrain = "Gg" }

    local source = place("Hero_Shieldbearer", at(), 1)
    buy(source, "aftershock", rank)
    assert(progression.rank(source, "shock") == 0)
    local target = place("NE_Ranged_1", at("n"), 8)
    local witnesses = {
        { "overlap", at("nw"), 1, 1, amounts[1] },
        { "near target only", at("n", "ne"), 2, 1, amounts[1] },
        { "near caster only", at("s"), 1, 2, amounts[1] },
        { "ring 2", at("ne", "ne"), 2, 2, amounts[2] },
        { "ring 3", at("se", "se", "ne"), 3, 3, amounts[3] },
    }
    local entries = { { "direct target", target, 23, 10 } }
    for _, witness in ipairs(witnesses) do
        local name, hex, from_source, from_target, damage = table.unpack(witness)
        assert(distance(source, hex) == from_source and distance(target, hex) == from_target,
            "Wrong distance from one of the wave sources: " .. name)
        entries[#entries + 1] = { name, place("NE_Creep_1", hex, 8), 28, damage }
    end
    for _, entry in ipairs(entries) do
        assert(entry[2].hitpoints == entry[3], "Wrong starting HP: " .. entry[1])
    end
    assert(source.attacks[1].range ~= target.attacks[1].range, "Unexpected retaliation")
    source:add_modification("object", { id = "cp_capture_one_hit",
        tag.effect { apply_to = "attack", set_attacks = 1,
            tag.set_specials { mode = "append", tag.chance_to_hit { add = 100 } },
        },
    })
    local _, _, weapon = wesnoth.simulate_combat(source, 1, target)
    assert(weapon.damage == 10 and weapon.num_blows == 1 and weapon.chance_to_hit == 100,
        "Expected one guaranteed 10 HP mace strike")

    wesnoth.interface.zoom(2, false)
    wesnoth.interface.scroll_to_hex(x, y, false, true)
    actions.redraw {}
    wesnoth.interface.delay(250)
    log("READY")
    wesnoth.interface.delay(1700)
    source.attacks_left = 1
    wesnoth.sync.invoke_command("attack", { weapon = 0, defender_weapon = -1,
        tag.source { x = source.x, y = source.y }, tag.destination { x = target.x, y = target.y },
    })
    for _, entry in ipairs(entries) do
        local name, unit, before, damage = table.unpack(entry)
        assert(unit.valid and unit.hitpoints == before - damage,
            string.format("%s: expected %d HP but got %s", name, before - damage,
                unit.valid and unit.hitpoints or "removed"))
        log(string.format("rank %d %s: %d -> %d HP", rank, name, before, unit.hitpoints))
    end
    wesnoth.interface.delay(1550)
    log("PASS")
    wesnoth.interface.delay(10000)
end
