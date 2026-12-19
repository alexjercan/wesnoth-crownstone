local progression = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_progression.lua")

local function offer(hero, id)
    for _, choice in ipairs(progression.options(hero)) do
        if choice.id == id then return choice end
    end
end

return function()
    local count = 0
    for id, spec in pairs(progression.rework_catalog) do
        count = count + 1
        local hero = wesnoth.units.create { type = id, side = 1 }
        progression.initialize(hero, true)
        assert(progression.hero_rank(hero) == 0 and hero.level == 1)
        local base_type = wesnoth.unit_types[id]
        for _, rank in ipairs { 0, 10, 20 } do
            local variation = base_type.variations["cp_rework_" .. rank]
            local description = tostring(variation.__cfg.description)
            for _, branch in ipairs(spec.branches) do
                assert(description:find(tostring(branch.title), 1, true), id .. " help lacks " .. branch.id)
            end
            assert(not description:find("Inherited", 1, true), id .. " help includes a legacy perk")
            if id == "CP_Hero_Javelineer" then assert(variation.image == base_type.image) end
        end
        hero.experience = 1000
        assert(#progression.options(hero) == 5)
        local capstone
        for _, branch in ipairs(spec.branches) do
            if #branch.ranks == 5 then capstone = branch.id end
        end
        for step = 1, 4 do
            local choice = assert(offer(hero, capstone))
            assert(choice.rank == step and choice.icon)
            assert(progression.purchase(hero, capstone))
        end
        assert(not offer(hero, capstone), "Capstone available before hero rank 10")
        for target_rank = 5, 20 do
            local options = progression.options(hero)
            local choice = target_rank == 11 and assert(offer(hero, capstone)) or assert(options[1])
            local xp = hero.experience
            assert(progression.purchase(hero, choice.id))
            assert(progression.hero_rank(hero) == target_rank)
            assert(hero.experience == xp - progression.cost(target_rank - 1))
            assert(hero.level == 1 + target_rank // 10)
            if target_rank == 10 or target_rank == 20 then
                assert(hero.type == id, "Sprite tier changed the hero's type")
                local tier = "cp_rework_" .. target_rank
                assert(hero.variation == tier, id .. " missing sprite tier " .. target_rank)
                local copy = wesnoth.units.create(hero.__cfg)
                assert(copy.variation == tier and copy.level == hero.level,
                    "Sprite tier or combat level did not survive serialization")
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
        progression.initialize(hero, true)
        hero.experience = 1000
        for _ = 1, ranks do assert(progression.purchase(hero, id)) end
        return hero, original
    end
    local vanguard, original = train("Vanguard", "iron_constitution", 4)
    assert(vanguard.max_hitpoints == original.hp + 16)
    local support = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_rework_support.lua")
    vanguard.hitpoints = 12
    support.grant(vanguard, 8, 1)
    support.grant(vanguard, 2, 1)
    assert(vanguard.hitpoints == 20 and vanguard.max_hitpoints == original.hp + 24)
    vanguard.hitpoints = vanguard.hitpoints - 3
    support.spend(vanguard, 3)
    assert(vanguard.hitpoints == 17 and vanguard.max_hitpoints == original.hp + 21)
    support.clear(vanguard)
    assert(vanguard.hitpoints == 12 and vanguard.max_hitpoints == original.hp + 16)
    local duelist, saber = train("Duelist", "flurry", 4)
    assert(duelist.attacks[1].damage == saber.damage + 2 and duelist.attacks[1].number == saber.strikes + 2)
    local traits = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_traits.lua")
    local rider = wesnoth.units.create { type = "CP_Hero_Rider", side = 1 }
    progression.initialize(rider, true)
    local base_vision, base_moves = rider.vision, rider.max_moves
    local was_night = wml.variables.cp_night
    wml.variables.cp_night = true
    traits.update_night_vision(rider)
    assert(rider.vision == base_vision - 2)
    rider.experience, rider.moves, rider.attacks_left = 1000, 3, 0
    for rank = 1, 4 do
        local xp = rider.experience
        assert(progression.purchase(rider, "recon"))
        assert(rider.vision == base_vision + rank - 1 and rider.max_moves == base_moves + rank - 1)
        assert(rider.experience == xp - progression.cost(rank - 1))
        assert(rider.moves == 3 and rider.attacks_left == 0)
        assert(not rider.variables.cp_night_vision)
    end
    assert(rider.attacks[1].type == "pierce" and rider.attacks[1].damage == 11)
    wml.variables.cp_night = was_night
    local evasive = train("Duelist", "evasion", 4)
    assert(evasive:defense_on("Gg") == 80, "Evasion did not set the flat-ground defense floor")
    assert(evasive:defense_on("Ww") == 80, "Evasion did not set the shallow-water defense floor")
end
