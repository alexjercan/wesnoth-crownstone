-- Crownstone Pass army candidate action (Wesnoth 1.18).
local ca = {}
local teams = { [7] = "sw", [8] = "ne" }
local opponents = { [7] = "ne", [8] = "sw" }
local lane_width = 3
local aggro_radius = 6
local retreat_limit = 6
local plan
local routes, route_turn, route_side = {}, nil, nil

local function key(x, y)
    return x .. ":" .. y
end

-- Use hex-center coordinates so that the width is the same on both arms
-- of a lane. Adjacent hex centers are one unit apart in this space.
local function center(x, y)
    return x * math.sqrt(3) / 2, y + (x % 2 == 0 and 0.5 or 0)
end

local function target(side, lane)
    local foe = opponents[side]
    local own_lane = foe .. "_" .. lane
    local other_lane = foe .. (lane == "north" and "_south" or "_north")
    local order = { own_lane .. "_outer_tower", own_lane .. "_inner_tower" }
    -- With barracks gates, the guards open only after a barracks falls.
    if wml.variables.cp_barracks_gates then
        order[#order + 1] = own_lane .. "_gate"
        order[#order + 1] = own_lane .. "_barracks"
    end
    for _, id in ipairs { own_lane .. "_base_tower", other_lane .. "_base_tower", foe .. "_crownstone" } do
        order[#order + 1] = id
    end
    for _, id in ipairs(order) do
        if wesnoth.units.get(id) then return id end
    end
end

local function build_route(map, unit, side, lane, target_id)
    local own = teams[side] .. "_" .. lane
    local foe = opponents[side] .. "_" .. lane
    local locations = map.special_locations
    local points = {}
    for _, name in ipairs {
        own .. "_wave", own .. "_inner_tower", own .. "_outer_tower",
        lane .. "_bend", foe .. "_outer_tower", foe .. "_inner_tower",
        foe .. "_wave", foe .. "_gate", foe .. "_barracks", opponents[side] .. "_crownstone",
    } do
        local loc = locations[name]
        if loc then
            local x, y = center(loc.x, loc.y)
            points[#points + 1] = { x, y }
        elseif not (wml.variables.cp_no_outer_towers and name:match("_outer_tower$") or name:match("_gate$")) then
            return {}
        end
    end

    local crownstone = locations[opponents[side] .. "_crownstone"]
    -- Lake's recessed Crownstone leaves the guards behind an escarpment.
    -- Leave room to go around the cliff ends when switching guards.
    local base_radius = wml.variables.cp_no_outer_towers and 6 or 3
    local function in_lane(x, y)
        if wesnoth.map.distance_between(x, y, crownstone.x, crownstone.y) <= base_radius then return true end
        local px, py = center(x, y)
        for i = 2, #points do
            local ax, ay = table.unpack(points[i - 1])
            local dx, dy = points[i][1] - ax, points[i][2] - ay
            local t = ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)
            t = math.max(0, math.min(1, t))
            if (px - ax - t * dx)^2 + (py - ay - t * dy)^2 <= lane_width^2 then
                return true
            end
        end
        return false
    end

    -- Flood backward from the current objective with terrain movement costs.
    -- On Lake, route around fixed structures in the narrow base entrances.
    -- Ignore mobile blockers so a crowded waypoint does not stop the column.
    local blocked = {}
    if wml.variables.cp_no_outer_towers then
        for _, name in ipairs { "north_barracks", "south_barracks", "north_base_tower",
            "south_base_tower", "crownstone", "fountain" } do
            for _, team in pairs(teams) do
                local id = team .. "_" .. name
                local structure = id ~= target_id and wesnoth.units.get(id)
                if structure then blocked[key(structure.x, structure.y)] = true end
            end
        end
    end
    -- All creep ranks use smallfoot; engine reach below handles fresh blockers
    -- and zones of control for each individual move.
    local goal = locations[target_id]
    local distance = { [key(goal.x, goal.y)] = 0 }
    local buckets = { [0] = { { goal.x, goal.y } } }
    local cost, last = 0, 0
    while cost <= last do
        for _, loc in ipairs(buckets[cost] or {}) do
            local x, y = table.unpack(loc)
            if distance[key(x, y)] == cost then
                local next_cost = cost + unit:movement_on(map[loc])
                for nx, ny in wesnoth.map.iter_adjacent(map, x, y) do
                    local k = key(nx, ny)
                    if not blocked[k] and (not distance[k] or next_cost < distance[k]) and in_lane(nx, ny)
                        and unit:movement_on(map[{ nx, ny }]) <= unit.max_moves then
                        distance[k] = next_cost
                        local bucket = buckets[next_cost] or {}
                        bucket[#bucket + 1] = { nx, ny }
                        buckets[next_cost] = bucket
                        last = math.max(last, next_cost)
                    end
                end
            end
        end
        cost = cost + 1
    end
    return distance
end

local function can_attack(unit)
    return unit.attacks_left > 0 and #unit.attacks > 0
end

local function adjacent_enemy(map, unit)
    for nx, ny in wesnoth.map.iter_adjacent(map, unit.x, unit.y) do
        local enemy = wesnoth.units.get(nx, ny)
        -- Lane creeps ignore neutral camps.
        if enemy and not enemy.status.invulnerable and wesnoth.sides.is_enemy(unit.side, enemy.side)
            and not enemy.variables.cp_camp and ai.check_attack(unit, enemy).ok then
            return enemy
        end
    end
end

local function pursuit_move(map, unit, enemies, distance, current, reach)
    if not can_attack(unit) then return end
    local best, best_cost
    for _, enemy in ipairs(enemies) do
        if wesnoth.map.distance_between(unit.x, unit.y, enemy.x, enemy.y) <= aggro_radius then
            for x, y in wesnoth.map.iter_adjacent(map, enemy.x, enemy.y) do
                if distance[key(x, y)] and not wesnoth.units.get(x, y) then
                    local path, cost = wesnoth.paths.find_path(unit, x, y, { max_cost = aggro_radius + 1 })
                    if #path > 1 and (not best_cost or cost < best_cost) then
                        local valid, step = true, nil
                        for i = 2, #path do
                            local px, py = table.unpack(path[i])
                            local rank = distance[key(px, py)]
                            if not rank or rank > current + retreat_limit then
                                valid = false
                                break
                            end
                            if reach[key(px, py)] and not wesnoth.units.get(px, py)
                                and ai.check_move(unit, px, py).ok then
                                step = { unit = unit, x = px, y = py }
                            end
                        end
                        if valid and step then best, best_cost = step, cost end
                    end
                end
            end
        end
    end
    return best
end

local function better_move(move, best)
    if not best then return true end
    if move.rank ~= best.rank then return move.rank < best.rank end
    if move.remaining ~= best.remaining then return move.remaining > best.remaining end
    if move.x ~= best.x then return move.x < best.x end
    return move.y < best.y
end

local function next_move(map, unit, distance, current, enemies)
    local reachable = wesnoth.paths.find_reach(unit)
    local reach = {}
    for _, loc in ipairs(reachable) do reach[key(loc[1], loc[2])] = true end
    local pursuit = pursuit_move(map, unit, enemies, distance, current, reach)
    if pursuit then return pursuit end

    local best
    for _, loc in ipairs(reachable) do
        local x, y, remaining = loc[1], loc[2], loc[3]
        local rank = distance[key(x, y)]
        if rank and rank < current and not wesnoth.units.get(x, y) then
            local move = { unit = unit, x = x, y = y, rank = rank, remaining = remaining }
            if better_move(move, best) and ai.check_move(unit, x, y).ok then
                local path, cost = wesnoth.paths.find_path(unit, x, y)
                local in_lane = #path > 1 and cost <= unit.moves
                for _, step in ipairs(path) do
                    if not distance[key(step[1], step[2])] then
                        in_lane = false
                        break
                    end
                end
                if in_lane then best = move end
            end
        end
    end
    return best
end

function ca:evaluation()
    plan = nil
    local side, turn, map = wesnoth.current.side, wesnoth.current.turn, wesnoth.current.map
    if not teams[side] then return 0 end
    if turn ~= route_turn or side ~= route_side then
        routes, route_turn, route_side = {}, turn, side
    end

    local units = wesnoth.units.find_on_map { side = side }
    table.sort(units, function(a, b) return a.id < b.id end)
    local creeps = {}
    for _, unit in ipairs(units) do
        if can_attack(unit) then
            local enemy = adjacent_enemy(map, unit)
            if enemy then
                plan = { unit = unit, enemy = enemy }
                return 10000
            end
        end
        local lane = unit.variables.cp_lane
        if unit.moves > 0 and (lane == "north" or lane == "south") then
            local target_id = target(side, lane)
            if target_id then
                if not routes[lane] or routes[lane].target ~= target_id then
                    routes[lane] = { target = target_id, distances = build_route(map, unit, side, lane, target_id) }
                end
                local distance = routes[lane].distances[key(unit.x, unit.y)]
                if distance then
                    creeps[#creeps + 1] = { unit = unit, lane = lane, distance = distance }
                end
            end
        end
    end

    -- Let the front of the column move before followers choose a destination.
    table.sort(creeps, function(a, b)
        if a.distance ~= b.distance then return a.distance < b.distance end
        return a.unit.id < b.unit.id
    end)
    if #creeps == 0 then return 0 end
    local enemies = wesnoth.units.find_on_map {
        wml.tag.filter_vision { side = side, visible = true },
    }
    local mobile_enemies = {}
    for _, enemy in ipairs(enemies) do
        if enemy.max_moves > 0 and not enemy.status.invulnerable and wesnoth.sides.is_enemy(side, enemy.side) then
            mobile_enemies[#mobile_enemies + 1] = enemy
        end
    end
    table.sort(mobile_enemies, function(a, b) return a.id < b.id end)
    for _, creep in ipairs(creeps) do
        plan = next_move(map, creep.unit, routes[creep.lane].distances, creep.distance, mobile_enemies)
        if plan then return 9000 end
    end
    return 0
end

function ca:execution()
    local action = plan
    plan = nil
    if not action then return end
    if action.enemy then
        if ai.check_attack(action.unit, action.enemy).ok then
            ai.attack(action.unit, action.enemy)
        end
    elseif ai.check_move(action.unit, action.x, action.y).ok then
        ai.move_full(action.unit, action.x, action.y)
    end
end

return ca
