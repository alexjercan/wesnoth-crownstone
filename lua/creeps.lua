local creeps = {}
local gold = { [0] = 5, [1] = 3, [2] = 1 }

function creeps.tier(unit)
    return tonumber(unit.type:match("^CP_[SN][WE]_%a+_([012])$"))
end

function creeps.bounty(unit)
    return gold[creeps.tier(unit)]
end

-- Existing saves can store a creep's former combat level on the unit.
function creeps.restore_level(unit)
    if unit.level ~= 0 and unit.variables.cp_lane and creeps.tier(unit) then unit.level = 0 end
end

return creeps
