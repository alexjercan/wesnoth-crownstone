-- Only loaded by the temporary Chain Arrow capture profile.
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
local prefix = "ABILITY DEMO chain-arrow "

local function log(message)
    std_print(prefix .. message)
end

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

local function buy(unit, branch, count)
    for _ = 1, count do
        unlock(unit, branch)
        unit.experience = progression.cost(progression.hero_rank(unit))
        assert(progression.purchase(unit, branch), "Cannot purchase " .. branch)
    end
end

local function archer(rank)
    local unit = units.create { type = "CP_Hero_Archer", side = 1, random_traits = false, facing = "n" }
    unit.variables.cp_hero = true
    progression.initialize(unit, true)
    units.to_map(unit, x, y)
    buy(unit, "chain_arrow", rank)
    assert(progression.rank(unit, "chain_arrow") == rank)
    -- Isolate one guaranteed hit; keep native damage, resistance and art.
    unit:add_modification("object", { id = "cp_capture_one_hit",
        tag.effect { apply_to = "attack", set_attacks = 1,
            tag.set_specials { mode = "append", tag.chance_to_hit { add = 100 } },
        },
    })
    assert(unit.attacks[1].damage == 8 and unit.attacks[1].range == "ranged")
    return unit
end

local function creep(hex)
    local unit = units.create { type = "CP_NE_Creep_2", side = 8, random_traits = false, facing = "s" }
    unit.variables.cp_lane = "north"
    auras.attach(unit)
    units.to_map(unit, hex.x, hex.y)
    assert(unit.hitpoints == 36 and wesnoth.sides.is_enemy(1, unit.side))
    for _, weapon in ipairs(unit.attacks) do assert(weapon.range ~= "ranged") end
    return unit
end

local function arrange(rank, with_neighbor)
    local unit = archer(rank)
    local primary = creep(at("n"))
    local decoy = creep(at("nw", "nw"))
    assert(distance(primary, decoy) == 2)
    local neighbor = with_neighbor and creep(at("n", "ne"))
    if neighbor then
        assert(distance(primary, neighbor) == 1 and distance(neighbor, decoy) > 1)
    end
    return unit, primary, decoy, neighbor
end

local function strike(unit, primary, decoy, neighbor, expected)
    local count, previous, last = 0, primary, math.huge
    -- The main hit deals 8. Each bounce deals 70% of the one before, at least 1.
    local hp = { [primary.id] = 28, [neighbor and neighbor.id or ""] = 36 }
    local amounts = {}
    local create_animator = units.create_animator
    -- Observe, but do not modify, the real animator requests. Forward all calls.
    units.create_animator = function(...)
        local animator = create_animator(...)
        return {
            add = function(_, target, flag, hit, cfg)
                if flag == "cp_chain_hop" then
                    count = count + 1
                    local destination = count % 2 == 1 and neighbor or primary
                    assert(count <= expected and destination and target.id == destination.id,
                        "Unexpected hop " .. count)
                    -- Native flight values describe the origin relative to the target:
                    -- 5 is southwest (outbound); 2 is northeast (return).
                    assert(distance(previous, target) == 1 and cfg.value == (count % 2 == 1 and 5 or 2))
                    local amount = -assert(tonumber(cfg.text), "hop text " .. tostring(cfg.text))
                    assert(amount >= 1 and amount <= last and target.hitpoints == hp[target.id],
                        "hop " .. count .. " deals " .. amount .. " at HP " .. target.hitpoints)
                    hp[target.id], last = hp[target.id] - amount, amount
                    amounts[#amounts + 1] = amount
                    log(string.format("HOP %02d %d,%d -> %d,%d %s", count,
                        previous.x, previous.y, target.x, target.y, cfg.text))
                    previous = target
                end
                return animator:add(target, flag, hit, cfg)
            end,
            run = function(_) return animator:run() end,
        }
    end
    unit.attacks_left = 1
    local ok, err = pcall(wesnoth.sync.invoke_command, "attack", {
        weapon = 0, defender_weapon = -1,
        tag.source { x = unit.x, y = unit.y }, tag.destination { x = primary.x, y = primary.y },
    })
    units.create_animator = create_animator
    assert(ok, err)
    assert(count == expected, "Unexpected number of adjacent flight animations: " .. count)
    assert(primary.valid and primary.hitpoints == (neighbor and hp[primary.id] or 28))
    assert(decoy.valid and decoy.hitpoints == 36)
    if neighbor then
        assert(neighbor.valid and neighbor.hitpoints == hp[neighbor.id])
        log("DAMAGE main 8; bounces " .. table.concat(amounts, ", "))
    end
    log(string.format("%s: %d hops; HP primary=%d neighbor=%s decoy=%d",
        neighbor and "RESULT" or "CONTROL", count, primary.hitpoints,
        neighbor and tostring(neighbor.hitpoints) or "none", decoy.hitpoints))
end

function actions.cp_capture_chain_arrow(cfg)
    assert(wml.variables.cp_hero_rework == true, "Rework must be enabled")
    local rank = assert(tonumber(cfg.rank))
    assert(rank >= 1 and rank <= 5 and rank % 1 == 0)
    for _, unit in ipairs(units.find_on_map {}) do unit:erase() end
    for _, side in ipairs(wesnoth.sides) do side.fog, side.shroud = false, false end
    for _, hex in ipairs(wesnoth.map.find { x = x, y = y, radius = 5 }) do
        wesnoth.interface.remove_item(hex.x, hex.y)
    end
    actions.terrain { x = x, y = y, radius = 5, terrain = "Gg" }

    local control, lone_target, lone_decoy = arrange(rank, false)
    strike(control, lone_target, lone_decoy, nil, 0)
    for _, unit in ipairs { control, lone_target, lone_decoy } do unit:erase() end
    wesnoth.interface.delay(1100)

    local unit, primary, decoy, neighbor = arrange(rank, true)
    wesnoth.interface.zoom(2, false)
    wesnoth.interface.scroll_to_hex(x, y, false, true)
    actions.redraw {}
    wesnoth.interface.delay(250)
    log("READY")
    wesnoth.interface.delay(1700)
    strike(unit, primary, decoy, neighbor, rank == 5 and 10 or rank)
    wesnoth.interface.delay(1500)
    log("PASS")
    wesnoth.interface.delay(10000)
end
