local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")

local stage_pick = wesnoth.require("~add-ons/wesnoth-crownstone/tests/stage_hero_pick.lua")

local function offer(hero, id)
    for _, choice in ipairs(progression.options(hero)) do
        if choice.id == id then return choice end
    end
end

return function()
    local count = 0
    for id, spec in pairs(progression.catalog) do
        count = count + 1
        local hero = wesnoth.units.create { type = id, side = 1 }
        progression.initialize(hero)
        assert(progression.hero_rank(hero) == 0 and hero.level == 0)
        local base_type = wesnoth.unit_types[id]
        assert(not wml.get_child(base_type.__cfg, "variation"), id .. " has a Help variation")
        assert(hero.__cfg.image == base_type.image, id .. " draft sprite mismatch")
        local description = tostring(base_type.__cfg.description)
        assert(description:find(tostring(spec.role), 1, true), id .. " Help lacks the hero role")
        for _, branch in ipairs(spec.branches) do
            assert(description:find(tostring(branch.title), 1, true), id .. " Help lacks " .. branch.id)
        end
        assert(not description:find("Inherited", 1, true), id .. " Help includes a legacy perk")
        hero.experience = 1000
        local signature, other = nil, {}
        for _, branch in ipairs(spec.branches) do
            if #branch.ranks == 5 then signature = branch.id else other[#other + 1] = branch.id end
        end
        for pick = 1, 4 do
            assert(not offer(hero, signature), id .. " unlocked signature early")
            local xp = hero.experience
            assert(not progression.purchase(hero, signature) and hero.experience == xp)
            if pick == 3 then
                assert(not offer(hero, other[1]) and not progression.purchase(hero, other[1])
                    and hero.experience == xp, id .. " allowed a third point before hero rank 4")
            end
            assert(progression.purchase(hero, pick == 3 and other[2] or other[1]))
        end
        for target_rank = 5, 20 do
            local options = progression.options(hero)
            local choice
            if target_rank == 5 then
                assert(not offer(hero, other[1]) and not progression.purchase(hero, other[1]),
                    id .. " allowed a fourth point before hero rank 6")
            elseif target_rank == 6 then
                assert(offer(hero, other[1]).rank == 4, id .. " did not unlock the fourth point at hero rank 6")
            end
            if target_rank <= 8 or target_rank == 11 then
                choice = assert(offer(hero, signature), id .. " missing signature upgrade at pick " .. target_rank)
                assert(choice.rank == (target_rank == 11 and 5 or target_rank - 4) and choice.icon)
            else
                if target_rank < 11 then
                    assert(not offer(hero, signature), id .. " unlocked the capstone early")
                end
                choice = assert(options[1])
            end
            local xp = hero.experience
            assert(progression.purchase(hero, choice.id))
            assert(progression.hero_rank(hero) == target_rank)
            assert(hero.experience == xp - progression.cost(target_rank - 1))
            assert(hero.level == target_rank)
            assert(hero.type == id and hero.__cfg.image == base_type.image, id .. " art or hero type changed on purchase")
            if target_rank == 10 or target_rank == 20 then
                local copy = wesnoth.units.create(hero.__cfg)
                assert(copy.type == id and copy.level == hero.level and copy.__cfg.image == base_type.image,
                    "Hero type, art, or combat level did not survive serialization")
            end
        end
        assert(#progression.options(hero) == 0)
        local mods = wml.get_child(hero.__cfg, "modifications")
        local purchased = {}
        for trait in wml.child_range(mods, "trait") do
            assert(trait.id ~= "cp_inherited")
            if trait.id and trait.id:match("^cp_upgrade_") then
                assert(not purchased[trait.id], "Duplicate rank trait: " .. trait.id)
                purchased[trait.id] = true
            end
        end
    end
    assert(count == 10)

    local function train(hero_name, id, ranks)
        local hero = wesnoth.units.create { type = "CP_Hero_" .. hero_name, side = 1 }
        local original = { hp = hero.max_hitpoints, damage = hero.attacks[1].damage,
            strikes = hero.attacks[1].number, moves = hero.max_moves }
        progression.initialize(hero)
        hero.experience = 1000
        for _ = 1, ranks do
            stage_pick(progression, hero, id)
            assert(progression.purchase(hero, id))
        end
        return hero, original
    end
    local rider = wesnoth.units.create { type = "CP_Hero_Rider", side = 1 }
    progression.initialize(rider)
    rider.experience = 1000
    for rank = 1, 4 do
        stage_pick(progression, rider, "trailblazer")
        assert(progression.purchase(rider, "trailblazer"))
        local quick, rough = rank == 1 and 2 or 1, 5 - rank
        local costs = {
            Gg = 1, Gg_village = 1, Ch = 1, Ds = 1, Hh = 1, Aa = 1, Ai = 1,
            Gg_forest = quick, Wrt = quick, Ww = rough, Ss = rough, Uu = rough, Tb = rough,
            Uu_fungus = rough, Wwf = 1,
        }
        local overlays = { Gg_village = "Gg^Vh", Gg_forest = "Gg^Fds", Uu_fungus = "Uu^Tf" }
        for terrain, expected in pairs(costs) do
            local code = overlays[terrain] or terrain
            local actual = rider:movement_on(code)
            assert(actual == expected, string.format("Trailblazer %d on %s: expected %d, got %d", rank, code, expected, actual))
        end
        for _, terrain in ipairs { "Wo", "Mm", "Qxu", "Gg^Xo" } do
            assert(rider:movement_on(terrain) > rider.max_moves, "Trailblazer made " .. terrain .. " passable")
        end
    end
    local mage = train("Pyromancer", "spellshield", 0)
    wesnoth.units.to_map(mage, 21, 20)
    local damage_types = { "fire", "cold", "arcane", "blade", "pierce", "impact" }
    local base = { [true] = {}, [false] = {} }
    for _, offense in ipairs { true, false } do
        for _, damage in ipairs(damage_types) do
            base[offense][damage] = mage:resistance_against(damage, offense)
        end
    end
    assert(base[false].cold < 0, "Spellshield fixture lost its base cold weakness")
    for rank = 1, 4 do
        stage_pick(progression, mage, "spellshield")
        assert(progression.purchase(mage, "spellshield"))
        for _, offense in ipairs { true, false } do
            for index, damage in ipairs(damage_types) do
                local expected = base[offense][damage] + (index <= 3 and 5 * rank or 0)
                local actual = mage:resistance_against(damage, offense)
                assert(actual == expected, string.format("Spellshield rank %d %s (offense=%s): expected %d, got %d",
                    rank, damage, tostring(offense), expected, actual))
            end
        end
    end
    mage:erase()
    local traits = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
    local rider = wesnoth.units.create { type = "CP_Hero_Rider", side = 1 }
    progression.initialize(rider)
    local base_vision, base_moves = rider.vision, rider.max_moves
    local was_night = wml.variables.cp_night
    wml.variables.cp_night = true
    traits.update_night_vision(rider)
    assert(rider.vision == base_vision - 2)
    rider.experience, rider.moves, rider.attacks_left = 1000, 3, 0
    for rank = 1, 4 do
        stage_pick(progression, rider, "recon")
        local xp, before = rider.experience, progression.hero_rank(rider)
        assert(progression.purchase(rider, "recon"))
        assert(rider.vision == base_vision + rank - 1 and rider.max_moves == base_moves + rank - 1)
        assert(rider.experience == xp - progression.cost(before))
        assert(rider.moves == 3 and rider.attacks_left == 0)
        assert(not rider.variables.cp_night_vision)
    end
    assert(rider.attacks[1].type == "pierce" and rider.attacks[1].damage == 11)
    wml.variables.cp_night = was_night
    local ghost = train("Duelist", "ghost_step", 0)
    local ghost_moves, ghost_vision = ghost.max_moves, ghost.vision
    for rank = 1, 4 do
        wml.variables.cp_night = true
        traits.update_night_vision(ghost)
        local remaining = ghost.max_moves - 1
        ghost.moves = remaining
        stage_pick(progression, ghost, "ghost_step")
        assert(progression.purchase(ghost, "ghost_step"))
        local bonus = math.min(rank, 3)
        assert(ghost:matches { ability_type = "skirmisher" } == (rank == 4), "Wrong Skirmisher rank")
        assert(ghost.max_moves == ghost_moves + bonus and ghost.vision == ghost_vision + bonus - 2,
            "Ghost Step lost the movement or night vision bonus")
        assert(ghost.moves == remaining, "Ghost Step purchase changed the remaining movement budget")
        wml.variables.cp_night = nil
        traits.update_night_vision(ghost)
        assert(ghost.max_moves == ghost_moves + bonus and ghost.vision == ghost_vision + bonus,
            "Dawn changed Ghost Step movement or retained the night penalty")
        assert(ghost.moves == remaining, "Removing the night penalty changed remaining movement")
    end
    wml.variables.cp_night = was_night
end
