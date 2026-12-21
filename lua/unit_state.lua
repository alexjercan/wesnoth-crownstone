-- Removing a modification rebuilds a unit from its type and resets runtime
-- state. Run CHANGE and then restore that state.
return function(unit, change)
    local hp, moves, attacks = unit.hitpoints, unit.moves, unit.attacks_left
    local xp, max_xp, level = unit.experience, unit.max_experience, unit.level
    local resting, upkeep, halo = unit.resting, unit.upkeep, unit.halo
    change()
    unit.hitpoints, unit.moves, unit.attacks_left = math.min(hp, unit.max_hitpoints), moves, attacks
    unit.experience, unit.max_experience, unit.level = xp, max_xp, level
    unit.resting, unit.upkeep, unit.halo = resting, upkeep, halo
end
