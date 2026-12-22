-- Only loaded by the temporary Sweeping Spear capture profile.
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

local function creep(kind, ...)
    local hex = { x = x, y = y }
    for _, dir in ipairs { ... } do
        hex = wesnoth.map.get_direction(hex.x, hex.y, dir)
    end
    local unit = units.create { type = "CP_NE_" .. kind, side = 8, random_traits = false, facing = "s" }
    unit.variables.cp_lane = "north"
    auras.attach(unit)
    units.to_map(unit, hex.x, hex.y)
    return unit
end

function actions.cp_capture_sweeping_spear(cfg)
    local rank = cfg.rank
    local flank = assert(({ 2, 3, 5, 6, 6 })[rank], "Unknown Sweeping Spear rank")
    local other = rank == 5 and 4 or 0
    local function log(message) std_print("ABILITY DEMO sweeping-spear " .. message) end
    assert(wml.variables.cp_hero_rework == true, "Rework must be enabled")
    for _, unit in ipairs(units.find_on_map {}) do unit:erase() end
    for _, side in ipairs(wesnoth.sides) do side.fog, side.shroud = false, false end
    for _, hex in ipairs(wesnoth.map.find { x = x, y = y, radius = 5 }) do
        wesnoth.interface.remove_item(hex.x, hex.y)
    end
    actions.terrain { x = x, y = y, radius = 5, terrain = "Gg" }

    local hero = units.create { type = "CP_Hero_Vanguard", side = 1, random_traits = false, facing = "n" }
    hero.variables.cp_hero = true
    progression.initialize(hero, true)
    local function buy(branch, count)
        for _ = 1, count do
            unlock(hero, branch)
            hero.experience = progression.cost(progression.hero_rank(hero))
            assert(progression.purchase(hero, branch), "Cannot purchase " .. branch)
        end
    end
    buy("sweeping_spear", math.min(rank, 4))
    if rank == 5 then
        -- Reach hero rank 10 without purchasing any offensive bonus.
        buy("iron_constitution", 4)
        buy("anchor_stance", 2)
        buy("sweeping_spear", 1)
    end
    assert(hero.variables.cp_hero_rework and progression.rank(hero, "sweeping_spear") == rank)
    -- Isolate one guaranteed hit without changing damage, resistance, or art.
    hero:add_modification("object", { id = "cp_capture_one_hit",
        tag.effect { apply_to = "attack", name = "spear", set_attacks = 1,
            tag.set_specials { mode = "append", tag.chance_to_hit { add = 100 } },
        },
    })
    hero.attacks_left = 1
    units.to_map(hero, x, y)
    assert(hero.__cfg.image == "units/human-loyalists/pikeman.png", "Wrong Vanguard art")
    assert(hero.attacks[1].name == "spear" and hero.attacks[1].number == 1)

    local primary = creep("Ranged_1", "n")
    assert(hero.attacks[1].range == "melee" and primary.attacks[1].range == "ranged"
        and not primary.attacks[2], "Unexpected retaliation")
    local targets = {
        { "primary", primary, 23, 8 },
        { "left flank", creep("Creep_1", "nw"), 28, flank },
        { "right flank", creep("Creep_1", "ne"), 28, flank },
        { "rear left", creep("Creep_1", "sw"), 28, other },
        { "rear right", creep("Creep_1", "se"), 28, other },
        { "rear center", creep("Creep_1", "s"), 28, other },
        { "two-hex decoy", creep("Creep_1", "n", "ne"), 28, 0 },
    }
    for _, entry in ipairs(targets) do
        assert(entry[2].hitpoints == entry[3], "Unexpected starting HP: " .. entry[1])
    end
    local hero_hp = hero.hitpoints

    wesnoth.interface.zoom(2, false)
    wesnoth.interface.scroll_to_hex(x, y, false, true)
    actions.redraw {}
    wesnoth.interface.delay(250)
    log("rank " .. rank)
    log("READY")
    wesnoth.interface.delay(2200)
    wesnoth.sync.invoke_command("attack", { weapon = 0, defender_weapon = -1,
        tag.source { x = x, y = y }, tag.destination { x = primary.x, y = primary.y },
    })
    for _, entry in ipairs(targets) do
        local name, unit, before, damage = table.unpack(entry)
        local after = before - damage
        assert(unit.valid and unit.hitpoints == after,
            string.format("%s: expected %d HP but got %s", name, after, unit.valid and unit.hitpoints or "removed"))
        log(string.format("%s: %d -> %d HP", name, before, unit.hitpoints))
    end
    assert(hero.valid and hero.hitpoints == hero_hp, "Unexpected damage to Vanguard")
    wesnoth.interface.delay(1700)
    log("PASS")
    wesnoth.interface.delay(10000)
end
