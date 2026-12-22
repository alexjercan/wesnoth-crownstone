-- Private Pyromancer proof stage. Loaded only by pyromancer-325.py.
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
local x, y = 16, 24
local caster, target, first, second, witness
local case
local hits, entries, ticks = 0, 0, 0
local rank

local function evidence(fmt, ...)
    std_print("PYRO " .. string.format(fmt, ...))
end

local function pass()
    evidence("PASS")
end

local function spawn(kind, id, side, dx, dy)
    local unit = units.create { type = "CP_Hero_" .. kind, id = id, name = id, side = side,
        canrecruit = side == 1, random_traits = false, facing = side == 1 and "n" or "s" }
    unit.variables.cp_hero = true
    progression.initialize(unit, true)
    units.to_map(unit, x + dx, y + dy)
    unit.resting = false
    evidence("%s %s side %d at %d,%d HP %d", id, kind, side, unit.x, unit.y, unit.hitpoints)
    return unit
end

local function buy(unit, branch, count)
    for _ = 1, count do
        unlock(unit, branch)
        unit.experience = progression.cost(progression.hero_rank(unit))
        assert(progression.purchase(unit, branch))
    end
    assert(progression.rank(unit, branch) == count)
    evidence("%s %s R%d", unit.id, branch, count)
end

local function hits_only(unit, number, chance)
    unit:add_modification("object", { id = "cp_capture_pyro_hits",
        tag.effect { apply_to = "attack", range = "ranged", set_attacks = number,
            tag.set_specials { mode = "append", tag.chance_to_hit { value = chance, cumulative = false } },
        },
    })
end

local function fields()
    return wml.array_access.get("cp_cinderfields")
end

local function forecast(a, d)
    local _, _, weapon = wesnoth.simulate_combat(a, 1, d, 1)
    return weapon.damage
end

function actions.cp_pyro_setup(cfg)
    case = cfg.case
    rank = tonumber(cfg.rank)
    assert(wml.variables.cp_hero_rework == true)
    for _, unit in ipairs(units.find_on_map {}) do unit:erase() end
    for _, side in ipairs(wesnoth.sides) do side.fog, side.shroud = false, false end
    for _, hex in ipairs(wesnoth.map.find { x = x, y = y, radius = 7 }) do
        wesnoth.interface.remove_item(hex.x, hex.y)
    end
    actions.terrain { x = x, y = y, radius = 7, terrain = "Gg" }
    caster = spawn("Pyromancer", "Caster", (case == "backdraft" or case == "spellshield") and 2 or 1, 0, 0)
    assert(caster.__cfg.image == "units/human-magi/red-mage.png")
    if case == "cinderfield" or case == "ember_brand" then
        target = spawn("Archer", "Target", 2, 0, -1)
        hits_only(caster, 1, 100)
        hits_only(target, 1, 0)
        buy(caster, case, 4)
        if case == "cinderfield" then
            first = spawn("Archer", "First", 2, -1, -1)
            second = spawn("Archer", "Second", 2, 1, -1)
            for _, entrant in ipairs { first, second } do
                entrant:add_modification("object", { id = "cp_capture_route",
                    tag.effect { apply_to = "new_ability", tag.abilities { tag.skirmisher { id = "skirmisher" } } },
                })
                assert(entrant:resistance_against("fire", false) == 0)
            end
        else
            witness = spawn("Archer", "Witness", 2, 1, -1)
        end
    elseif case == "backdraft" then
        target = spawn("Archer", "Target", 1, 0, -1)
        witness = spawn("Archer", "Witness", 1, 1, -1)
        hits_only(caster, 2, 100)
        hits_only(target, 2, 100)
        buy(caster, case, rank)
    else
        target = spawn("Pyromancer", "Fire attacker", 1, 0, -1)
        witness = spawn("Archer", "Pierce attacker", 1, 1, -1)
        assert(forecast(target, caster) == 6 and forecast(witness, caster) == witness.attacks[1].damage)
        evidence("R0 fire %d; pierce %d", forecast(target, caster), forecast(witness, caster))
    end
    wesnoth.interface.zoom(2, false)
    wesnoth.interface.scroll_to_hex(x, y, false, true)
    actions.redraw {}
    evidence("READY")
end

function actions.cp_pyro_attack_end()
    if case == "cinderfield" then
        assert(target.hitpoints == target.max_hitpoints - 8)
        local field = assert(fields()[1])
        assert(#fields() == 1 and field.source == caster.id and field.damage == 8
            and field.x == target.x and field.y == target.y)
        evidence("field armed %d,%d base %d; target HP %d", field.x, field.y, field.damage, target.hitpoints)
    elseif case == "ember_brand" then
        assert(target.hitpoints == target.max_hitpoints - 8 and caster.hitpoints == caster.max_hitpoints)
        assert(target.variables.cp_burn_turns == 2 and target.variables.cp_burn_damage == 5)
        evidence("brand armed, target HP %d; witness HP %d", target.hitpoints, witness.hitpoints)
    elseif case == "backdraft" then
        assert(hits == 2 and witness.hitpoints == witness.max_hitpoints)
        evidence("witness HP unchanged %d", witness.hitpoints)
        pass()
    end
end

function actions.cp_pyro_reply()
    if case ~= "backdraft" then return end
    hits = hits + 1
    assert(target.hitpoints == target.max_hitpoints - hits * 8 - (rank == 4 and 8 or 0))
    evidence("reply %d target HP %d", hits, target.hitpoints)
end

function actions.cp_pyro_enter()
    if case ~= "cinderfield" then return end
    local ctx = wesnoth.current.event_context
    if ctx.x1 ~= x or ctx.y1 ~= y - 1 then return end
    local unit = units.get(ctx.x1, ctx.y1)
    entries = entries + 1
    assert(unit.id == (entries == 1 and first or second).id)
    assert(wesnoth.current.side == 2 and #fields() == 0)
    assert(unit.hitpoints == unit.max_hitpoints - (entries == 1 and 8 or 0))
    evidence("entry %d %s HP %d; fields %d", entries, unit.id, unit.hitpoints, #fields())
    if entries == 2 then pass() end
end

function actions.cp_pyro_refresh()
    if not case or wesnoth.current.side ~= 2 then return end
    for _, unit in ipairs(units.find_on_map { side = 2 }) do unit.canrecruit = true end
    if case == "cinderfield" then
        assert(#fields() == 1 and target.hitpoints == target.max_hitpoints - 8)
        evidence("side 2 refresh: field remains; target HP %d", target.hitpoints)
    elseif case == "ember_brand" then
        ticks = ticks + 1
        assert(target.hitpoints == target.max_hitpoints - 8 - 5 * ticks and witness.hitpoints == witness.max_hitpoints)
        assert((target.variables.cp_burn_turns or 0) == 2 - ticks)
        evidence("side 2 refresh %d: target HP %d; witness HP %d", ticks, target.hitpoints, witness.hitpoints)
        if ticks == 2 then pass() end
    elseif case == "spellshield" then
        buy(caster, case, 4)
        assert(forecast(target, caster) == 4 and forecast(witness, caster) == witness.attacks[1].damage)
        evidence("R4 fire %d; pierce %d", forecast(target, caster), forecast(witness, caster))
        pass()
    end
end
