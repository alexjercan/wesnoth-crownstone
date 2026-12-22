-- Neutral camp candidate action (Wesnoth 1.18). Camp creeps do not move.
-- Each one attacks an enemy next to it: a hero first, then the lowest HP.
local ca = {}
local plan
-- Units that already tried this turn. A failed attack must not loop.
local tried, tried_turn = {}, nil

local function choose(unit)
    local best
    for x, y in wesnoth.map.iter_adjacent(wesnoth.current.map, unit.x, unit.y) do
        local enemy = wesnoth.units.get(x, y)
        if enemy and not enemy.status.invulnerable and wesnoth.sides.is_enemy(unit.side, enemy.side)
            and ai.check_attack(unit, enemy).ok then
            local rank = { enemy.variables.cp_hero and 0 or 1, enemy.hitpoints, enemy.id }
            if not best or rank[1] < best.rank[1] or (rank[1] == best.rank[1] and (rank[2] < best.rank[2]
                or (rank[2] == best.rank[2] and rank[3] < best.rank[3]))) then
                best = { enemy = enemy, rank = rank }
            end
        end
    end
    return best and best.enemy
end

function ca:evaluation()
    plan = nil
    if tried_turn ~= wesnoth.current.turn then tried, tried_turn = {}, wesnoth.current.turn end
    local units = wesnoth.units.find_on_map { side = wesnoth.current.side }
    table.sort(units, function(a, b) return a.id < b.id end)
    for _, unit in ipairs(units) do
        if unit.attacks_left > 0 and #unit.attacks > 0 and not tried[unit.id] then
            local enemy = choose(unit)
            if enemy then
                plan = { unit = unit, enemy = enemy }
                return 9000
            end
        end
    end
    return 0
end

function ca:execution()
    local action = plan
    plan = nil
    if not action then return end
    tried[action.unit.id] = true
    if ai.check_attack(action.unit, action.enemy).ok then
        ai.attack(action.unit, action.enemy)
    end
end

return ca
