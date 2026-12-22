-- Only loaded by the private Fireburst capture scenario.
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
local red_mage = "units/human-magi/red-mage.png"

local function at(...)
    local hex = { x = x, y = y }
    for _, dir in ipairs { ... } do
        hex = wesnoth.map.get_direction(hex.x, hex.y, dir)
    end
    return hex
end

local function distance(a, b)
    return wesnoth.map.distance_between(a.x, a.y, b.x, b.y)
end

local function spawn(kind, hex, side, is_hero)
    local unit = units.create { type = "CP_" .. kind, side = side, random_traits = false,
        facing = side == 1 and "n" or "s" }
    if is_hero then
        unit.variables.cp_hero = true
        progression.initialize(unit, true)
    else
        unit.variables.cp_lane = "north"
        auras.attach(unit)
    end
    units.to_map(unit, hex.x, hex.y)
    return unit
end

local function buy(unit, branch, rank)
    for _ = 1, rank do
        unlock(unit, branch)
        unit.experience = progression.cost(progression.hero_rank(unit))
        assert(progression.purchase(unit, branch), "Cannot purchase " .. branch)
    end
    assert(progression.rank(unit, branch) == rank)
end

function actions.cp_capture_fireburst(cfg)
    local rank = assert(tonumber(cfg.rank))
    local splash = assert(({ 2, 3, 4, 5, 7 })[rank], "Unexpected Fireburst rank")
    local function log(message) std_print("FIREBURST " .. rank .. " " .. message) end
    assert(wml.variables.cp_hero_rework == true, "Rework must be enabled")
    for _, unit in ipairs(units.find_on_map {}) do unit:erase() end
    for _, side in ipairs(wesnoth.sides) do side.fog, side.shroud = false, false end
    for _, hex in ipairs(wesnoth.map.find { x = x, y = y, radius = 5 }) do
        wesnoth.interface.remove_item(hex.x, hex.y)
    end
    actions.terrain { x = x, y = y, radius = 5, terrain = "Gg" }

    local caster = spawn("Hero_Pyromancer", at(), 1, true)
    -- Same capstone prerequisites in every case. No retaliation or movement follows this cast.
    buy(caster, "spellshield", 4)
    buy(caster, "backdraft", 1)
    buy(caster, "cinderfield", 1)
    buy(caster, "fireburst", rank)
    assert(caster.__cfg.image == red_mage, "Not using fixed Red Mage art")

    local target = spawn("NE_Creep_1", at("n"), 8)
    local left = spawn("Hero_Shieldbearer", at("nw"), 8, true)
    local right = spawn("Hero_Shieldbearer", at("n", "ne"), 8, true)
    local caster_only = spawn("NE_Creep_1", at("se"), 8)
    local outside = spawn("NE_Creep_1", at("n", "ne", "se"), 8)
    assert(distance(caster, target) == 1 and distance(target, left) == 1 and distance(target, right) == 1)
    assert(distance(caster, caster_only) == 1 and distance(target, caster_only) == 2)
    assert(distance(target, outside) == 2 and distance(right, outside) == 1)
    assert(left:resistance_against("fire", false) == -25 and right:resistance_against("fire", false) == -25)
    local entries = {
        { "target", target, 28, 8 },
        { "left Shieldbearer", left, 46, splash },
        { "right Shieldbearer", right, 46, splash },
        { "caster-only creep", caster_only, 28, 0 },
        { "ring-two creep", outside, 28, 0 },
        { "Red Mage", caster, 33, 0 },
    }
    for _, entry in ipairs(entries) do
        assert(entry[2].hitpoints == entry[3], "Unexpected starting HP: " .. entry[1])
    end

    -- Keep native damage, resistance and art. Isolate one guaranteed fireball strike.
    caster:add_modification("object", { id = "cp_capture_fireburst_one_hit",
        tag.effect { apply_to = "attack", name = "fireball", set_attacks = 1,
            tag.set_specials { mode = "append", tag.chance_to_hit { add = 100 } },
        },
    })
    local fireball = caster.attacks[1]
    assert(fireball.type == "fire" and fireball.damage == 8 and fireball.number == 1)
    for _, weapon in ipairs(target.attacks) do
        assert(weapon.range ~= fireball.range, "Unexpected retaliation")
    end

    wesnoth.interface.zoom(2, false)
    wesnoth.interface.scroll_to_hex(x, y, false, true)
    actions.redraw {}
    wesnoth.interface.delay(250)
    log("READY")
    wesnoth.interface.delay(1700)
    caster.attacks_left = 1
    wesnoth.sync.invoke_command("attack", { weapon = 0, defender_weapon = -1,
        tag.source { x = caster.x, y = caster.y }, tag.destination { x = target.x, y = target.y },
    })
    for _, entry in ipairs(entries) do
        local name, unit, before, loss = table.unpack(entry)
        assert(unit.valid and unit.hitpoints == before - loss, name .. ": wrong Fireburst HP result")
        log(string.format("%s: %d -> %d HP", name, before, unit.hitpoints))
    end
    assert(caster.__cfg.image == red_mage, "Red Mage art changed after the cast")
    wesnoth.interface.delay(1500)
    log("PASS")
    wesnoth.interface.delay(10000)
end
