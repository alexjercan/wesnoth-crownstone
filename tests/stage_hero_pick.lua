-- For isolated ability fixtures: count the extra picks without applying other skill effects.
return function(progression, unit, id)
    if not unit.variables.cp_hero_rework then return end
    for _, branch in ipairs(progression.rework_catalog[unit.type].branches) do
        if branch.id == id then
            local step = assert(branch.ranks[progression.rank(unit, id) + 1], id .. " is already maxed")
            unit.variables.cp_hero_rank = math.max(progression.hero_rank(unit), step.min_rank)
            return
        end
    end
    error("Unknown fixture skill: " .. id)
end
