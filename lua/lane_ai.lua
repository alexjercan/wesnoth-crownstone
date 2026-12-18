-- Crownstone Pass army candidate action (Wesnoth 1.18).
local ca = {}
local teams = { [7] = "sw", [8] = "ne" }
local opponents = { [7] = "ne", [8] = "sw" }
local lane_width = 3
local pursuit_cost = 3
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
    for _, id in ipairs {
        own_lane .. "_outer_tower", own_lane .. "_inner_tower",
        own_lane .. "_base_tower", other_lane .. "_base_tower", foe .. "_crownstone",
    } do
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
        foe .. "_wave", foe .. "_barracks", opponents[side] .. "_crownstone",
    } do
        local loc = locations[name]
        if not loc then return {} end
        local x, y = center(loc.x, loc.y)
        points[#points + 1] = { x, y }
    end

    local crownstone = locations[opponents[side] .. "_crownstone"]
    local function in_lane(x, y)
        if wesnoth.map.distance_between(x, y, crownstone.x, crownstone.y) <= 3 then return true end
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

    -- Flood backward from the current objective with terrain movement costs. Ignore
    -- occupants here so a blocked waypoint does not stop the whole column.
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
                    if (not distance[k] or next_cost < distance[k]) and in_lane(nx, ny)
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

local function adjacent_enemy(map, unit, x, y, pursuing)
    for nx, ny in wesnoth.map.iter_adjacent(map, x, y) do
        local enemy = wesnoth.units.get(nx, ny)
        if enemy and not enemy.status.invulnerable and wesnoth.sides.is_enemy(unit.side, enemy.side) then
            if pursuing then
                if wesnoth.map.distance_between(unit.x, unit.y, nx, ny) <= 3 then return enemy end
            elseif ai.check_attack(unit, enemy).ok then
                return enemy
            end
        end
    end
end

local function better_move(move, best)
    if not best then return true end
    if move.score ~= best.score then return move.score > best.score end
    if move.rank ~= best.rank then return move.rank < best.rank end
    if move.remaining ~= best.remaining then return move.remaining > best.remaining end
    if move.x ~= best.x then return move.x < best.x end
    return move.y < best.y
end

local function next_move(map, unit, distance, current)
    local best
    local armed = can_attack(unit)
    for _, loc in ipairs(wesnoth.paths.find_reach(unit)) do
        local x, y, remaining = loc[1], loc[2], loc[3]
        local rank = distance[key(x, y)]
        if rank and not wesnoth.units.get(x, y) then
            local pursuit = armed and rank <= current + 1
                and adjacent_enemy(map, unit, x, y, true)
            if rank < current or pursuit then
                local path, cost = wesnoth.paths.find_path(unit, x, y)
                local in_lane = #path > 1 and cost <= unit.moves
                for _, step in ipairs(path) do
                    if not distance[key(step[1], step[2])] then
                        in_lane = false
                        break
                    end
                end
                pursuit = pursuit and cost <= pursuit_cost
                local score = pursuit and 2 or (rank < current and 1 or 0)
                if in_lane and score > 0 then
                    local move = { unit = unit, x = x, y = y, score = score, rank = rank, remaining = remaining }
                    if better_move(move, best) and ai.check_move(unit, x, y).ok then best = move end
                end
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
            local enemy = adjacent_enemy(map, unit, unit.x, unit.y)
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
    for _, creep in ipairs(creeps) do
        plan = next_move(map, creep.unit, routes[creep.lane].distances, creep.distance)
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
