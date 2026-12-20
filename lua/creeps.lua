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

local inherited_specials = { CP_NE_Creep_0 = "plague", CP_SW_Creep_1 = "firststrike" }

function creeps.remove_stock_special(unit)
    local inherited = inherited_specials[unit.type]
    if not inherited then return end
    local attack = unit.attacks[1].__cfg
    local specials = wml.get_child(attack, "specials")
    if not specials or not wml.get_child(specials, inherited) then return end
    for i = #specials, 1, -1 do
        if specials[i][1] == inherited then table.remove(specials, i) end
    end
    unit.attacks[1] = attack
end

return creeps
