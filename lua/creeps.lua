local creeps = {}
local gold = { [0] = 5, [1] = 3, [2] = 1 }

function creeps.tier(unit)
    return tonumber(unit.type:match("^CP_[SN][WE]_%a+_([012])$"))
end

function creeps.bounty(unit)
    return gold[creeps.tier(unit)]
end

return creeps
