-- Only loaded by the temporary Javelin Fan capture profile.
local units, tag = wesnoth.units, wml.tag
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

local function at(...)
    local hex = { x = x, y = y }
    for _, dir in ipairs { ... } do
        hex = wesnoth.map.get_direction(hex.x, hex.y, dir)
    end
    return hex
end

local function creep(hex)
    local unit = units.create { type = "CP_NE_Creep_1", side = 8, random_traits = false, facing = "s" }
    unit.variables.cp_lane = "north"
    auras.attach(unit)
    units.to_map(unit, hex.x, hex.y)
    return unit
end

function wesnoth.wml_actions.cp_capture_javelin_fan(cfg)
    local rank = cfg.rank
    local flank = assert(({ [1] = 3, [4] = 10, [5] = 10 })[rank], "Unknown capture rank")
    assert(wml.variables.cp_hero_rework == true, "Rework must be enabled")
    for _, unit in ipairs(units.find_on_map {}) do unit:erase() end
    for _, side in ipairs(wesnoth.sides) do
        side.fog, side.shroud = false, false
    end
    for _, hex in ipairs(wesnoth.map.find { x = x, y = y, radius = 5 }) do
        wesnoth.interface.remove_item(hex.x, hex.y)
    end
    wesnoth.wml_actions.terrain { x = x, y = y, radius = 5, terrain = "Gg" }

    local hero = units.create { type = "CP_Hero_Javelineer", side = 1, random_traits = false, facing = "n" }
    hero.variables.cp_hero = true
    progression.initialize(hero, wml.variables.cp_hero_rework == true)
    local function buy(branch, count)
        for _ = 1, count do
            unlock(hero, branch)
            hero.experience = progression.cost(progression.hero_rank(hero))
            assert(progression.purchase(hero, branch))
        end
    end
    buy("javelin_fan", math.min(rank, 4))
    if rank == 5 then
        -- Unlock the capstone without changing initiated damage or hit chance.
        buy("kite", 4)
        buy("set_javelin", 2)
        buy("javelin_fan", 1)
    end
    assert(hero.variables.cp_hero_rework and progression.rank(hero, "javelin_fan") == rank)
    -- Isolate one strike and remove hit RNG. Keep live weapon damage and target HP.
    hero:add_modification("object", { id = "cp_capture_one_hit",
        tag.effect { apply_to = "attack", name = "javelin", set_attacks = 1,
            tag.set_specials { mode = "append", tag.chance_to_hit { add = 100 } },
        },
    })
    hero.attacks_left = 1
    units.to_map(hero, x, y)
    local primary = creep(at("n"))
    local targets = {
        { "primary", primary, 10 },
        { "left flank", creep(at("nw")), flank },
        { "right flank", creep(at("ne")), flank },
        { "rear", creep(at("s")), 0 },
        { "ring two", creep(at("ne", "ne")), rank == 5 and 5 or 0 },
    }
    std_print("JAVELIN FAN rank " .. rank)
    for _, entry in ipairs(targets) do
        entry[4] = entry[2].hitpoints
        assert(entry[4] == 28, "Reference target HP changed")
    end

    wesnoth.interface.zoom(2, false)
    wesnoth.interface.scroll_to_hex(x, y, false, true)
    wesnoth.wml_actions.redraw {}
    wesnoth.interface.delay(250)
    std_print("JAVELIN FAN READY")
    wesnoth.interface.delay(2200)
    wesnoth.sync.invoke_command("attack", { weapon = 0, defender_weapon = -1,
        tag.source { x = x, y = y }, tag.destination { x = primary.x, y = primary.y },
    })
    for _, entry in ipairs(targets) do
        local name, unit, expected, before = table.unpack(entry)
        assert(unit.valid and before - unit.hitpoints == expected, "Unexpected Javelin Fan damage: " .. name)
        std_print(string.format("JAVELIN FAN %s: %d -> %d HP", name, before, unit.hitpoints))
    end
    wesnoth.interface.delay(2200)
    std_print("JAVELIN FAN PASS")
    -- Leave the final frame on screen until the recording driver stops the engine.
    wesnoth.interface.delay(10000)
end
