-- Tower attack data, shared by the turn-start damage, the hero AI, and the map highlight.
local towers = {
    RADIUS = 3,
    pulses = {
        CP_Outer_Tower = 8,
        CP_Inner_Tower = 16,
        CP_Barracks_Gate = 16,
        CP_Base_Tower = 24,
    },
}

-- Split the pulse of TOWER among the TARGETS within its radius. A target is a
-- unit or a table with id, x and y. The caller selects the targets: enemy
-- heroes and creeps that can take damage. Each target gets an equal part. The
-- closest targets get the remainder, then the lowest x, then the lowest y.
-- Returns a list of { target, share } in that order.
function towers.split(tower, targets)
    local pulse, list = towers.pulses[tower.type] or 0, {}
    for _, target in ipairs(targets) do
        local d = wesnoth.map.distance_between(target.x, target.y, tower.x, tower.y)
        if d <= towers.RADIUS then list[#list + 1] = { target = target, distance = d } end
    end
    table.sort(list, function(a, b)
        if a.distance ~= b.distance then return a.distance < b.distance end
        if a.target.x ~= b.target.x then return a.target.x < b.target.x end
        return a.target.y < b.target.y
    end)
    local count = #list
    for i, entry in ipairs(list) do
        entry.share = pulse // count + (i <= pulse % count and 1 or 0)
    end
    return list
end

-- The share of one target, or 0 if it is not in range.
function towers.share(tower, targets, id)
    for _, entry in ipairs(towers.split(tower, targets)) do
        if entry.target.id == id then return entry.share end
    end
    return 0
end

return towers
