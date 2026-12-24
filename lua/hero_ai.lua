-- Hero candidate action for AI-controlled hero sides (Wesnoth 1.18).
-- Evaluation only reads state. Execution uses engine AI actions.
--
-- Each action has two steps. First the hero picks its best objective: farm a lane
-- wave, clear a camp, push a structure, hunt a hero, defend, or go home to shop
-- and heal. An objective has a rate: its value divided by the turns that it takes.
-- Then the hero scores every reachable hex, with and without an attack from it:
--   attack value + progress to the objective - risk on that hex
-- So a strong attack always interrupts a shop trip or a retreat, and a weak one
-- does not. Values are in gold. See clanker/hero-ai.md.
local root = "~add-ons/wesnoth-crownstone/lua/"
local plan_lib = wesnoth.require(root .. "hero_ai_plan.lua")
local combat = wesnoth.require(root .. "hero_combat.lua")
local creeps = wesnoth.require(root .. "creeps.lua")
local camps = wesnoth.require(root .. "camps.lua")
local towers = wesnoth.require(root .. "towers.lua")
local auras = wesnoth.require(root .. "combat_auras.lua")
local ca = {}

local TOWER_RADIUS = towers.RADIUS
local FOUNTAIN_RADIUS = 2
local MAX_ACTIONS = 30
local WAVE_INTERVAL, CAMP_INTERVAL = 5, 10 -- Match gameplay.lua and camps.lua.
local XP_VALUE = 0.8
-- Gold, XP and map control of each structure.
local STRUCTURES = { CP_Outer_Tower = 60, CP_Inner_Tower = 75, CP_Barracks_Gate = 75, CP_Barracks = 100,
    CP_Base_Tower = 110, CP_Crownstone = 1000 }

local chosen
local budget_key, budget, refused = nil, 0, {}
-- Camps that a team saw empty: team .. id -> turn. It only saves a second visit.
local empty_camps = {}
-- Enemy heroes as a team last saw them: team .. side -> unit copy, turn and hex.
local sightings = {}

local function distance(ax, ay, bx, by)
    return wesnoth.map.distance_between(ax, ay, bx, by)
end

local function key(x, y)
    return x * 1000 + y
end

local function location(name)
    local loc = wesnoth.current.map.special_locations[name]
    if loc then return loc.x, loc.y end
end

local function opposing(team)
    return team == "sw" and "ne" or "sw"
end

local function lane_order(team, lane)
    local other = lane == "north" and "south" or "north"
    local order = { team .. "_" .. lane .. "_outer_tower", team .. "_" .. lane .. "_inner_tower" }
    -- With barracks gates, the guards open only after a barracks falls.
    if wml.variables.cp_barracks_gates then
        order[#order + 1] = team .. "_" .. lane .. "_gate"
        order[#order + 1] = team .. "_" .. lane .. "_barracks"
    end
    for _, id in ipairs { team .. "_" .. lane .. "_base_tower", team .. "_" .. other .. "_base_tower", team .. "_crownstone" } do
        order[#order + 1] = id
    end
    return order
end

local function first_alive(ids)
    for _, id in ipairs(ids) do
        local unit = wesnoth.units.get(id)
        if unit then return unit end
    end
end

local function level(unit)
    return unit.variables.cp_hero_rank or 0
end

-- What the kill of a unit is worth: gold, XP, and lost time for the enemy.
local function kill_value(unit)
    if unit.variables.cp_hero then
        local rank = level(unit)
        return 4 * (rank + 1) + 8 * (1 + rank // 10) * XP_VALUE + 14 + 3 * rank
    elseif unit.variables.cp_camp then
        return (camps.bounty(unit) or 0) + (unit.type == "CP_Camp_Gryphon" and 8 or 4) * XP_VALUE
    elseif unit.variables.cp_lane then
        return (creeps.bounty(unit) or 0) + 4 * XP_VALUE + 1
    end
    return STRUCTURES[unit.type] or 0
end

local function context(side, hero)
    local team = wesnoth.sides[side].team_name
    local foe = opposing(team)
    local fx, fy = location(team .. "_fountain")
    local ctx = { side = side, hero = hero, team = team, foe = foe, fx = fx, fy = fy, lane = plan_lib.lane(side),
        towers = {}, heroes = {}, creeps = {}, camp_creeps = {}, structures = {}, allies = {}, friends = {},
        own_structures = {}, occupied = {}, weapons = {} }
    -- A lane decision can send the hero to defend a base structure.
    ctx.defend = hero.variables.cp_ai_defend and wesnoth.units.get(hero.variables.cp_ai_defend)
    for _, unit in ipairs(wesnoth.units.find_on_map { ability = "cp_tower_aura" }) do
        if wesnoth.sides.is_enemy(side, unit.side) then ctx.towers[#ctx.towers + 1] = unit end
    end
    -- Allied heroes and creeps share each enemy tower pulse with this hero.
    ctx.pulse_targets = {}
    for _, unit in ipairs(wesnoth.units.find_on_map {}) do
        if not wesnoth.sides.is_enemy(side, unit.side) and unit.id ~= hero.id then
            if (unit.variables.cp_hero or unit.variables.cp_lane) and not unit.status.invulnerable then
                ctx.pulse_targets[#ctx.pulse_targets + 1] = unit
                if unit.variables.cp_hero then ctx.friends[#ctx.friends + 1] = unit
                else ctx.allies[#ctx.allies + 1] = unit end
            elseif STRUCTURES[unit.type] and not unit.status.invulnerable then
                ctx.own_structures[#ctx.own_structures + 1] = unit
            end
        elseif STRUCTURES[unit.type] then
            -- Structures never move, so fog does not hide where they are.
            ctx.occupied[key(unit.x, unit.y)] = unit
            if not unit.status.invulnerable then ctx.structures[#ctx.structures + 1] = unit end
        end
    end
    local visible = wesnoth.units.find_on_map { wml.tag.filter_vision { side = side, visible = true } }
    table.sort(visible, function(a, b) return a.id < b.id end)
    for _, unit in ipairs(visible) do
        ctx.occupied[key(unit.x, unit.y)] = unit
        if wesnoth.sides.is_enemy(side, unit.side) and unit.hitpoints > 0 and not unit.status.invulnerable then
            if unit.variables.cp_hero then ctx.heroes[#ctx.heroes + 1] = unit
            elseif unit.variables.cp_camp then ctx.camp_creeps[#ctx.camp_creeps + 1] = unit
            elseif unit.variables.cp_lane then ctx.creeps[#ctx.creeps + 1] = unit end
        end
    end
    -- Heroes that went into the fog are still a threat. Only use what the team saw.
    -- A defeated hero comes back at its fountain.
    ctx.hidden = {}
    local turn, shown = wesnoth.current.turn, {}
    local home_x, home_y = location(foe .. "_fountain")
    for _, enemy in ipairs(ctx.heroes) do
        shown[enemy.side] = true
        sightings[team .. enemy.side] = { unit = enemy:clone(), turn = turn, x = enemy.x, y = enemy.y }
    end
    for enemy_side = 1, 6 do
        local seen = sightings[team .. enemy_side]
        if seen and seen.turn > turn then sightings[team .. enemy_side], seen = nil, nil end -- An earlier save.
        if seen and wml.variables["cp_respawn_" .. enemy_side .. ".unit"] then
            seen.turn, seen.x, seen.y = turn, home_x, home_y
        elseif seen and not shown[enemy_side] then
            ctx.hidden[#ctx.hidden + 1] = { unit = seen.unit, age = turn - seen.turn, x = seen.x, y = seen.y }
        end
    end
    return ctx
end

-- The largest share of an enemy tower pulse at a hex, with the allies where
-- they are now. Pulses hit at the start of the tower's army turn.
local function tower_danger(ctx, x, y, ignore)
    local worst = 0
    for _, tower in ipairs(ctx.towers) do
        if (not ignore or tower.id ~= ignore.id) and distance(x, y, tower.x, tower.y) <= TOWER_RADIUS then
            local targets = { { id = "cp_ai_hex", x = x, y = y } }
            for _, unit in ipairs(ctx.pulse_targets) do
                if unit.x ~= x or unit.y ~= y then targets[#targets + 1] = unit end
            end
            worst = math.max(worst, towers.share(tower, targets, "cp_ai_hex"))
        end
    end
    return worst
end

-- Hexes that an enemy hero can attack next turn.
local function attack_zone(ctx, enemy)
    ctx.zones = ctx.zones or {}
    local zone = ctx.zones[enemy.id]
    if zone then return zone end
    zone = {}
    local runner = enemy:clone()
    runner.moves = enemy.variables.cp_shop_pin_turn and 1 or enemy.max_moves
    for _, loc in ipairs(wesnoth.paths.find_reach(runner, { ignore_units = true })) do
        zone[key(loc[1], loc[2])] = true
        for x, y in wesnoth.map.iter_adjacent(wesnoth.current.map, loc[1], loc[2]) do zone[key(x, y)] = true end
    end
    ctx.zones[enemy.id] = zone
    return zone
end

-- Damage, strikes and critical chance of each weapon of an attacker against the
-- hero. The engine forecast includes skills, items and time of day. It works at
-- any distance, but only for units on the map.
local function weapons(ctx, attacker, on_map)
    local id = attacker.variables.cp_lane and attacker.type or attacker.id
    local list = ctx.weapons[id]
    if list then return list end
    list = {}
    for index, attack in ipairs(attacker.attacks) do
        local damage, strikes = attack.damage * (100 - ctx.hero:resistance_against(attack.type, false)) / 100, attack.number
        if on_map then
            local _, _, stats = wesnoth.simulate_combat(attacker, index, ctx.hero)
            damage, strikes = stats.damage, stats.num_blows
        end
        list[index] = { damage = damage, strikes = strikes,
            crit = attacker.variables.cp_hero and combat.critical_chance(attacker, attack.type) / 100 or 0 }
    end
    ctx.weapons[id] = list
    return list
end

-- Mean, variance and maximum of the damage of the best weapon with chance HIT.
local function attack_damage(list, hit)
    local mean, var, most = 0, 0, 0
    for _, weapon in ipairs(list) do
        local damage, strikes, crit = weapon.damage, weapon.strikes, weapon.crit
        local average = strikes * hit * damage * (1 + crit)
        if average > mean then
            mean = average
            var = strikes * damage ^ 2 * (hit * (1 + 3 * crit) - (hit * (1 + crit)) ^ 2)
            most = strikes * damage * (crit > 0 and 2 or 1)
        end
    end
    return mean, math.max(0, var), most
end

-- Damage that the hero can take on a hex before its next turn. IGNORE leaves out
-- a target that the hero just killed.
local function exposure(ctx, x, y, ignore)
    ctx.exposures = ctx.exposures or {}
    local id = key(x, y) .. (ignore and ignore.id or "")
    local known = ctx.exposures[id]
    if known then return known end
    local hero = ctx.hero
    local hit = 1 - hero:defense_on(wesnoth.current.map[{ x, y }]) / 100
    local pulse = tower_danger(ctx, x, y, ignore)
    local mean, var, most = pulse, 0, pulse
    local function add(attacker, on_map, weight)
        local m, v, limit = attack_damage(weapons(ctx, attacker, on_map), hit)
        mean, var, most = mean + m * weight, var + v * weight, most + limit
    end
    -- Enemies divide their attacks between heroes that stand together.
    local together = 0
    for _, friend in ipairs(ctx.friends) do
        if distance(x, y, friend.x, friend.y) <= 3 then together = together + 1 end
    end
    local focus = 0.9 / (1 + 0.25 * together)
    for _, enemy in ipairs(ctx.heroes) do
        if (not ignore or enemy.id ~= ignore.id) and attack_zone(ctx, enemy)[key(x, y)] then add(enemy, true, focus) end
    end
    for _, seen in ipairs(ctx.hidden) do
        local moves = seen.unit.max_moves
        if distance(x, y, seen.x, seen.y) <= (seen.age + 1) * moves + 1 then
            add(seen.unit, false, focus / (1 + math.min(3, 0.6 * seen.age)))
        end
    end
    local near = {}
    for _, creep in ipairs(ctx.creeps) do
        if (not ignore or creep.id ~= ignore.id) and distance(x, y, creep.x, creep.y) <= creep.max_moves + 1 then
            near[#near + 1] = creep
        end
    end
    table.sort(near, function(a, b)
        local da, db = distance(x, y, a.x, a.y), distance(x, y, b.x, b.y)
        if da ~= db then return da < db end
        return a.id < b.id
    end)
    for i = 1, math.min(5, #near) do add(near[i], true, 0.7) end
    for _, creep in ipairs(ctx.camp_creeps) do
        if (not ignore or creep.id ~= ignore.id) and distance(x, y, creep.x, creep.y) == 1 then add(creep, true, 1) end
    end
    known = { mean = mean, var = var, most = most }
    ctx.exposures[id] = known
    return known
end

-- Chance that the exposure kills a hero with HP left. Normal approximation.
local function lethal(danger, hp)
    if danger.most < hp then return 0 end
    if danger.var <= 0 then return danger.mean >= hp and 1 or 0 end
    local z = (danger.mean - hp + 0.5) / math.sqrt(danger.var)
    return 1 / (1 + math.exp(-1.7 * z))
end

-- The cost of a hero's death, and of a full HP bar.
local function death_cost(hero)
    local rank = level(hero)
    return kill_value(hero) + 8 * (1 + rank // 4)
end

local function health_value(hero)
    return 22 + level(hero)
end

-- The value of HP left. The last HP are worth much more than the first.
local function health(hero, hp)
    local missing = 1 - math.max(0, math.min(1, hp / hero.max_hitpoints))
    return health_value(hero) * 1.6 * (1 - missing ^ 2)
end

-- Exact chance that STRIKES hits of DAMAGE with critical hits deal HP or more.
local function strike_kill(strikes, damage, hit, crit, hp)
    local dist = { [0] = 1 }
    for _ = 1, strikes do
        local after = {}
        for dealt, p in pairs(dist) do
            for _, step in ipairs { { 0, 1 - hit }, { damage, hit * (1 - crit) }, { damage * 2, hit * crit } } do
                if step[2] > 0 then
                    local total = math.min(hp, dealt + step[1])
                    after[total] = (after[total] or 0) + p * step[2]
                end
            end
        end
        dist = after
    end
    return dist[hp] or 0
end

-- Run FN with the hero on a hex that it did not move to. A copy of the hero is not
-- enough: the engine finds no unit on the hex and gives wrong damage and hit
-- chances. The hero always goes back, and nothing can see the change.
local function placed_at(hero, hex, fn)
    local x, y = hero.x, hero.y
    if hex.x == x and hex.y == y then return fn() end
    hero.loc = { hex.x, hex.y }
    local ok, result = pcall(fn)
    hero.loc = { x, y }
    if not ok then error(result, 0) end
    return result
end

-- Outcome of an attack from the hero's hex, with the terrain, time of day, auras and
-- tower guards there. Critical hits are not in the engine forecast.
local function forecast(ctx, target, weapon)
    local att, def, aw = wesnoth.simulate_combat(ctx.hero, weapon, target)
    local result = { weapon = weapon, death = att.hp_chance[0] or 0, kill = def.hp_chance[0] or 0,
        dealt = target.hitpoints - def.average_hp, hp = att.hp_chance, hp_after = att.average_hp }
    local mobile = target.variables.cp_hero or target.variables.cp_lane
    local crit = mobile and combat.critical_chance(ctx.hero, ctx.hero.attacks[weapon].type) / 100 or 0
    if crit > 0 then
        local kill = strike_kill(math.tointeger(aw.num_blows) or 0, aw.damage, aw.chance_to_hit / 100, crit, target.hitpoints)
        result.kill = math.max(result.kill, kill * (1 - result.death))
        result.dealt = math.min(target.hitpoints, result.dealt * (1 + crit))
    end
    return result
end

-- The hero's average damage per turn against a target, without terrain changes.
local function power(unit, target)
    local best = 0
    for _, attack in ipairs(unit.attacks) do
        local damage = attack.damage
        if target.variables.cp_lane then damage = damage + (unit.variables.cp_creep_damage or 0) end
        local hit = STRUCTURES[target.type] and 0.7
            or 1 - target:defense_on(wesnoth.current.map[{ target.x, target.y }]) / 100
        local resist = target:resistance_against(attack.type, false)
        best = math.max(best, attack.number * damage * hit * (100 - resist) / 100)
    end
    return math.max(best, 1)
end

-- The neighbours of each hex as keys, and the terrain of each hex. The map is fixed.
local neighbours, terrain = {}, {}
local function adjacent(id)
    local list = neighbours[id]
    if not list then
        list = {}
        local x, y = id // 1000, id % 1000
        for nx, ny in wesnoth.map.iter_adjacent(wesnoth.current.map, x, y) do list[#list + 1] = key(nx, ny) end
        neighbours[id], terrain[id] = list, wesnoth.current.map[{ x, y }]
    end
    return list
end

-- Movement cost to every hex from START hexes, or to them when BACKWARD is set.
-- Structures and camp creeps block. Other units move, so they do not.
local function travel(ctx, start, backward)
    local hero, limit = ctx.hero, ctx.hero.max_moves
    ctx.costs, ctx.terrain_costs = ctx.costs or {}, ctx.terrain_costs or {}
    local costs, terrain_costs = ctx.costs, ctx.terrain_costs
    local function cost(id)
        local value = costs[id]
        if value then return value end
        local unit = ctx.occupied[id]
        if unit and unit.max_moves == 0 and unit.id ~= hero.id then value = 99
        else
            adjacent(id)
            local code = terrain[id]
            value = terrain_costs[code] or hero:movement_on(code)
            terrain_costs[code] = value
        end
        costs[id] = value
        return value
    end
    local dist, buckets, last = {}, { [0] = {} }, 0
    for _, loc in ipairs(start) do
        local id = key(loc[1], loc[2])
        dist[id] = 0
        table.insert(buckets[0], id)
    end
    local at = 0
    while at <= last do
        for _, id in ipairs(buckets[at] or {}) do
            if dist[id] == at then
                for _, near in ipairs(adjacent(id)) do
                    local enter = costs[near] or cost(near)
                    if enter <= limit then
                        local total = at + (backward and cost(id) or enter)
                        if not dist[near] or total < dist[near] then
                            dist[near] = total
                            buckets[total] = buckets[total] or {}
                            table.insert(buckets[total], near)
                            if total > last then last = total end
                        end
                    end
                end
            end
        end
        at = at + 1
    end
    return dist
end

local function ring(x, y, inner, outer)
    local hexes = {}
    for _, loc in ipairs(wesnoth.map.find { x = x, y = y, radius = outer }) do
        if distance(loc[1], loc[2], x, y) >= inner then hexes[#hexes + 1] = { loc[1], loc[2] } end
    end
    return hexes
end

local function closest(dist, hexes)
    local best
    for _, loc in ipairs(hexes) do
        local d = dist[key(loc[1], loc[2])]
        if d and (not best or d < best) then best = d end
    end
    return best
end

-- Allied heroes that are nearer to a place than this hero. They get it first.
local function rivals(ctx, x, y)
    local here, count = distance(ctx.hero.x, ctx.hero.y, x, y), 0
    for _, friend in ipairs(ctx.friends) do
        local d = distance(friend.x, friend.y, x, y)
        if d < here or (d == here and friend.side < ctx.side) then count = count + 1 end
    end
    return count
end

-- Objectives with a value, the turns of work on arrival, and goal hexes.
local function objectives(ctx)
    local hero, turn = ctx.hero, wesnoth.current.turn
    local from = travel(ctx, { { hero.x, hero.y } })
    local list = {}
    -- A hurt hero cannot fight for long, so its other plans are worth less.
    local fit = math.max(0.1, math.min(1, (hero.hitpoints / hero.max_hitpoints - 0.15) / 0.45))
    local function add(kind, value, work, goals, wait)
        if kind ~= "home" then value = value * fit end
        local cost = closest(from, goals)
        if not cost or value <= 0 then return end
        local turns = math.max(cost / hero.max_moves, wait or 0)
        list[#list + 1] = { kind = kind, rate = value / (turns + math.max(work, 0.5)), goals = goals, turns = turns }
    end

    -- Farm: the visible enemy wave in each lane, else the place where waves meet.
    for _, lane in ipairs { "north", "south" } do
        local bias = lane == ctx.lane and 1.25 or 1
        local wave, near, near_cost = {}, nil, nil
        for _, creep in ipairs(ctx.creeps) do
            if creep.variables.cp_lane == lane then
                wave[#wave + 1] = creep
                local d = from[key(creep.x, creep.y)] or closest(from, ring(creep.x, creep.y, 1, 1))
                if d and (not near_cost or d < near_cost) then near, near_cost = creep, d end
            end
        end
        local objective = first_alive(lane_order(ctx.foe, lane))
        local front, front_distance
        for _, creep in ipairs(ctx.allies) do
            if objective and creep.variables.cp_lane == lane then
                local d = distance(creep.x, creep.y, objective.x, objective.y)
                if not front_distance or d < front_distance then front, front_distance = creep, d end
            end
        end
        if near then
            local value = 0
            for _, creep in ipairs(wave) do value = value + kill_value(creep) end
            local share = 1 + 0.7 * rivals(ctx, near.x, near.y)
            add("farm", bias * value / share, #wave * 0.8 / share, ring(near.x, near.y, 1, 1))
        end
        local meet = front
        if not meet then
            local bx, by = location(lane .. "_bend")
            local tower = first_alive(lane_order(ctx.team, lane))
            if bx and tower and tower.id:match("outer_tower$") then
                meet = tower
            else meet = tower end
        end
        if meet then
            -- A wave spawns every 5 turns and needs about 5 turns to the front.
            local wait = turn < 8 and 8 - turn or 0
            local share = 1 + 0.7 * rivals(ctx, meet.x, meet.y)
            add("lane", bias * 22 / share, 3, ring(meet.x, meet.y, 1, 2), wait)
        end
    end

    -- Camps: visible creeps, or a camp that nobody saw empty since the last refill.
    local living = {}
    for _, creep in ipairs(ctx.camp_creeps) do
        local id = creep.variables.cp_camp
        living[id] = living[id] or {}
        table.insert(living[id], creep)
    end
    for _, camp in ipairs(wesnoth.sides[camps.SIDE] and camps.layout() or {}) do
        local memory = ctx.team .. camp.id
        local units, seen = living[camp.id], true
        for _, hex in ipairs(camp.hexes) do
            if wesnoth.sides.is_fogged(ctx.side, { hex[1], hex[2] }) then seen = false end
        end
        if units then empty_camps[memory] = nil
        elseif seen then empty_camps[memory] = turn end
        local emptied = empty_camps[memory]
        local filled = not emptied or turn // CAMP_INTERVAL > emptied // CAMP_INTERVAL
        if units or (not seen and filled) then
            local value, work, goals = 0, 0, {}
            local gryphons = camp.kind == "gryphons"
            if units then
                for _, unit in ipairs(units) do
                    value = value + kill_value(unit)
                    work = work + math.max(1, unit.hitpoints / power(hero, unit))
                    for _, loc in ipairs(ring(unit.x, unit.y, 1, 1)) do goals[#goals + 1] = loc end
                end
            else
                value = gryphons and 28 or 15
                work = gryphons and 6 or 4
                for _, hex in ipairs(camp.hexes) do
                    for _, loc in ipairs(ring(hex[1], hex[2], 1, 1)) do goals[#goals + 1] = loc end
                end
            end
            -- A camp hurts. Weak heroes leave the gryphons alone.
            local pain = (gryphons and 14 or 5) * work / hero.hitpoints * health_value(hero)
            local x, y = camp.hexes[1][1], camp.hexes[1][2]
            add("camp", (value - pain * 0.5) / (1 + 2 * rivals(ctx, x, y)), work, goals)
        end
    end

    -- Push: a structure that can take damage. Allies near it make the work shorter.
    local growth = 1 + turn / 60
    for _, structure in ipairs(ctx.structures) do
        local damage, chip, cover, guards = power(hero, structure), 0, 0, 0
        local reach = math.max(6, distance(hero.x, hero.y, structure.x, structure.y) + 4)
        for _, friend in ipairs(ctx.friends) do
            if distance(friend.x, friend.y, structure.x, structure.y) <= reach then
                damage, cover = damage + power(friend, structure), cover + 1
            end
        end
        for _, creep in ipairs(ctx.allies) do
            if distance(creep.x, creep.y, structure.x, structure.y) <= 5 then
                chip, cover = chip + 2, cover + 1
            end
        end
        for _, unit in ipairs(ctx.creeps) do
            if distance(unit.x, unit.y, structure.x, structure.y) <= TOWER_RADIUS then guards = guards + 1 end
        end
        for _, unit in ipairs(ctx.heroes) do
            if distance(unit.x, unit.y, structure.x, structure.y) <= TOWER_RADIUS + 1 then guards = guards + 3 end
        end
        local hp, slow = structure.hitpoints, 0
        if auras.has_opening_guard(structure) then
            -- Heroes deal a part of their damage until Opening Guard ends.
            local rate = damage * auras.STRUCTURE_DAMAGE + chip
            slow = math.min(hp / rate, math.max(0, auras.OPENING_END - turn))
            hp = hp - slow * rate
        end
        local work = slow + hp / (damage + chip) + guards
        local pulse = (towers.pulses[structure.type] or 0) / (1 + cover)
        local pain = pulse * work / hero.hitpoints * health_value(hero)
        add("push", STRUCTURES[structure.type] * growth * (cover > 0 and 1 or 0.5) - pain, work, ring(structure.x, structure.y, 1, 1))
    end

    -- Hunt: a visible enemy hero that this hero and its allies can kill soon.
    for _, enemy in ipairs(ctx.heroes) do
        local damage = power(hero, enemy)
        for _, friend in ipairs(ctx.friends) do
            if distance(friend.x, friend.y, enemy.x, enemy.y) <= friend.max_moves + 1 then
                damage = damage + 0.7 * power(friend, enemy)
            end
        end
        local work = enemy.hitpoints / damage
        local pulse = tower_danger(ctx, enemy.x, enemy.y)
        if work <= 2.5 then
            local chance = math.max(0.1, 1 - 0.3 * work) * (pulse > 0 and 0.5 or 1)
            add("hunt", kill_value(enemy) * chance, work, ring(enemy.x, enemy.y, 1, 1))
        end
    end

    -- Defend: enemies at a structure that they can damage.
    for _, structure in ipairs(ctx.own_structures) do
        local threat, near, near_distance = 0, nil, nil
        for _, group in ipairs { ctx.creeps, ctx.heroes } do
            for _, enemy in ipairs(group) do
                local d = distance(enemy.x, enemy.y, structure.x, structure.y)
                if d <= 4 then
                    threat = threat + (enemy.variables.cp_hero and 3 or 1)
                    if not near or d < near_distance then near, near_distance = enemy, d end
                end
            end
        end
        if near then
            local need = math.min(1, threat / 6) * (1.5 - structure.hitpoints / structure.max_hitpoints)
            local value = math.min(300, STRUCTURES[structure.type]) * growth * need
            if ctx.defend and ctx.defend.id == structure.id then value = value * 1.5 end
            add("defend", value, 2, ring(near.x, near.y, 1, 1))
        end
    end

    -- Home: buy items and heal at the fountain. The way back costs time too.
    local gold, price = wesnoth.sides[ctx.side].gold, plan_lib.next_price(hero)
    local shop = price and gold >= price and gold * 1.3 or 0
    local missing = 1 - hero.hitpoints / hero.max_hitpoints
    local heal = missing ^ 2 * health_value(hero) * 3
    local fountain = ring(ctx.fx, ctx.fy, 0, FOUNTAIN_RADIUS)
    local way = closest(from, fountain) or 0
    add("home", shop + heal, 1 + missing * 2 + 0.6 * way / hero.max_moves, fountain)

    table.sort(list, function(a, b)
        if a.rate ~= b.rate then return a.rate > b.rate end
        if a.kind ~= b.kind then return a.kind < b.kind end
        return key(a.goals[1][1], a.goals[1][2]) < key(b.goals[1][1], b.goals[1][2])
    end)
    return list
end

local function reach_of(hero)
    local reach = { { x = hero.x, y = hero.y } }
    if hero.moves == 0 then return reach end
    for _, loc in ipairs(wesnoth.paths.find_reach(hero)) do
        local x, y = loc[1], loc[2]
        if not wesnoth.units.get(x, y) and not refused[key(x, y)] then reach[#reach + 1] = { x = x, y = y } end
    end
    table.sort(reach, function(a, b) return key(a.x, a.y) < key(b.x, b.y) end)
    return reach
end

-- Cost of ending the turn on a hex with an HP distribution.
local function risk(ctx, hex, hp_chance, death, ignore)
    local hero = ctx.hero
    local danger = exposure(ctx, hex.x, hex.y, ignore)
    local dead, left = death, 0
    local expected = danger.mean * 0.7
    for hp, chance in pairs(hp_chance) do
        if hp > 0 and chance > 0 then
            dead = dead + chance * lethal(danger, hp)
            left = left + chance * health(hero, hp - expected)
        end
    end
    return dead * death_cost(hero) * 1.5 + math.max(0, health(hero, hero.hitpoints) - left), dead
end

local function attack_value(ctx, target, result)
    local value = kill_value(target)
    local dealt = result.dealt / target.hitpoints
    if STRUCTURES[target.type] then
        -- Damage to a structure stays, so every point counts.
        local growth = 1 + wesnoth.current.turn / 60
        return growth * (result.kill * value * 0.5 + result.dealt / target.max_hitpoints * value)
    end
    if target.variables.cp_hero then
        return result.kill * value + (1 - result.kill) * dealt * value * 0.45
    end
    -- A creep that is hurt but alive often goes to someone else.
    return result.kill * value + (1 - result.kill) * dealt * value * (target.variables.cp_camp and 0.5 or 0.25)
end

local function targets(ctx)
    local list = {}
    for _, group in ipairs { ctx.heroes, ctx.creeps, ctx.camp_creeps, ctx.structures } do
        for _, unit in ipairs(group) do list[#list + 1] = unit end
    end
    return list
end

local function decide(ctx)
    local hero = ctx.hero
    local goals = objectives(ctx)
    local goal = goals[1]
    local remaining = goal and travel(ctx, goal.goals, true) or {}
    local start = remaining[key(hero.x, hero.y)]
    local function progress(hex)
        local now = remaining[key(hex.x, hex.y)]
        if not start or not now then return 0 end
        return goal.rate * (start - now) / hero.max_moves
    end
    local alive = { [hero.hitpoints] = 1 }
    local best
    for _, hex in ipairs(reach_of(hero)) do
        local base = progress(hex)
        local stay = hex.x == hero.x and hex.y == hero.y
        local cost, dead = risk(ctx, hex, alive, 0)
        -- A small bonus for the current hex stops moves that gain nothing.
        local score = base - cost + (stay and 0.1 or 0)
        if not best or score > best.score then
            best = { mode = stay and "stay" or "move", x = hex.x, y = hex.y, score = score, dead = dead }
        end
        if hero.attacks_left > 0 then
            for _, target in ipairs(targets(ctx)) do
                if distance(hex.x, hex.y, target.x, target.y) == 1 then
                    local results = placed_at(hero, hex, function()
                        local list = {}
                        for weapon = 1, #hero.attacks do list[weapon] = forecast(ctx, target, weapon) end
                        return list
                    end)
                    for weapon, result in ipairs(results) do
                        local with, dead_with = risk(ctx, hex, result.hp, result.death)
                        local without, dead_without = risk(ctx, hex, result.hp, result.death, target)
                        local attack_risk = result.kill * without + (1 - result.kill) * with
                        local total = base + attack_value(ctx, target, result) - attack_risk
                        if total > best.score then
                            best = { mode = "attack", x = hex.x, y = hex.y, target = target, weapon = weapon, score = total,
                                kill = result.kill, dead = result.kill * dead_without + (1 - result.kill) * dead_with }
                        end
                    end
                end
            end
        end
    end
    best.seen, best.unseen = #ctx.heroes, #ctx.hidden
    best.risk = exposure(ctx, best.x, best.y).mean
    best.goal, best.rate = goal and goal.kind or "none", goal and goal.rate or 0
    return best, goals
end

-- Read-only helpers for tests/hero_ai_rules.lua and tests/combat_rules.lua.
ca.test = { context = context, tower_danger = tower_danger, decide = decide, forecast = forecast, placed_at = placed_at, objectives = objectives,
    exposure = exposure }

function ca:evaluation()
    chosen = nil
    local side = wesnoth.current.side
    if not plan_lib.active(side) then return 0 end
    local turn_key = wesnoth.current.turn .. ":" .. side
    if turn_key ~= budget_key then budget_key, budget, refused = turn_key, 0, {} end
    if budget >= MAX_ACTIONS then return 0 end
    local hero = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
    if not hero or not hero.variables.cp_hero or (hero.moves == 0 and hero.attacks_left == 0) then return 0 end
    local action = decide(context(side, hero))
    wesnoth.log("info", string.format("Hero AI act turn %d side %d %s hp %d/%d at %d,%d: %s %d,%d %s score %.1f kill %.2f dead %.2f risk %.0f seen %d+%d goal %s %.1f",
        wesnoth.current.turn, side, hero.type, hero.hitpoints, hero.max_hitpoints, hero.x, hero.y, action.mode, action.x, action.y,
        action.target and action.target.id or "", action.score, action.kill or 0, action.dead, action.risk, action.seen, action.unseen, action.goal, action.rate))
    if action.mode == "stay" then return 0 end
    action.unit = hero
    chosen = action
    return 100000
end

function ca:execution()
    local action = chosen
    chosen = nil
    if not action then return end
    budget = budget + 1
    local hero = action.unit
    if hero.x ~= action.x or hero.y ~= action.y then
        if not ai.check_move(hero, action.x, action.y).ok then
            refused[key(action.x, action.y)] = true
            return
        end
        -- Not a full move: new units on the way change the next decision.
        ai.move(hero, action.x, action.y)
    end
    local target = action.target
    if target and hero.valid and target.valid and hero.x == action.x and hero.y == action.y then
        if ai.check_attack(hero, target, action.weapon).ok then
            ai.attack(hero, target, action.weapon)
        else
            refused[key(action.x, action.y)] = true
            budget = budget + 5
        end
    end
end

return ca
