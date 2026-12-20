local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")

local stage_pick = wesnoth.require("~add-ons/wesnoth-crownstone/tests/stage_hero_pick.lua")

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
        assert(hero.variation == "cp_rework_0" and hero.__cfg.image == spec.sprite, id .. " draft sprite mismatch")
        local legacy = wesnoth.units.create { type = id, side = 1 }
        progression.initialize(legacy, false)
        assert(not progression.catalog[id].sprite and legacy.__cfg.image == base_type.image, id .. " legacy art changed")
        for _, rank in ipairs { 0, 10, 20 } do
            local variation = base_type.variations["cp_rework_" .. rank]
            assert(variation.image == spec.sprite, id .. " rework sprite changed at rank " .. rank)
            local description = tostring(variation.__cfg.description)
            for _, branch in ipairs(spec.branches) do
                assert(description:find(tostring(branch.title), 1, true), id .. " help lacks " .. branch.id)
            end
            assert(not description:find("Inherited", 1, true), id .. " help includes a legacy perk")
            if id == "CP_Hero_Javelineer" then assert(variation.image == base_type.image) end
        end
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
            assert(hero.level == 1 + target_rank // 10)
            assert(hero.type == id and hero.__cfg.image == spec.sprite, id .. " art or hero type changed on purchase")
            if target_rank == 10 or target_rank == 20 then
                local tier = "cp_rework_" .. target_rank
                assert(hero.variation == tier, id .. " missing variation ID " .. tier)
                local copy = wesnoth.units.create(hero.__cfg)
                assert(copy.variation == tier and copy.level == hero.level and copy.__cfg.image == spec.sprite,
                    "Variation, art, or combat level did not survive serialization")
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
        for _ = 1, ranks do
            stage_pick(progression, hero, id)
            assert(progression.purchase(hero, id))
        end
        return hero, original
    end
    local rider = wesnoth.units.create { type = "CP_Hero_Rider", side = 1 }
    progression.initialize(rider, true)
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
    local vanguard, original = train("Vanguard", "iron_constitution", 0)
    for rank = 1, 4 do
        vanguard.hitpoints = original.hp - rank
        stage_pick(progression, vanguard, "iron_constitution")
        assert(progression.purchase(vanguard, "iron_constitution"))
        assert(vanguard.max_hitpoints == original.hp + 4 * rank and vanguard.hitpoints == original.hp - rank,
            "Iron Constitution should raise max HP without healing")
    end
    local support = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_rework_support.lua")
    vanguard.hitpoints = 12
    support.grant(vanguard, 8, 1)
    support.grant(vanguard, 2, 1)
    assert(vanguard.hitpoints == 20 and vanguard.max_hitpoints == original.hp + 24)
    vanguard.hitpoints = vanguard.hitpoints - 3
    support.spend(vanguard, 3)
    assert(vanguard.hitpoints == 17 and vanguard.max_hitpoints == original.hp + 21)
    support.clear(vanguard)
    assert(vanguard.hitpoints == 12 and vanguard.max_hitpoints == original.hp + 16)
    local function place(id, kind, side, x, y, hp, max_hp)
        assert(not wesnoth.units.get(x, y), "Occupied Rally fixture hex")
        local creep = kind == "Creep"
        local unit = wesnoth.units.create { id = id, type = creep and "CP_SW_Creep_0" or "CP_Hero_" .. kind,
            side = side, canrecruit = not creep, random_traits = false }
        unit.max_hitpoints, unit.hitpoints = max_hp, hp
        if creep then unit.variables.cp_lane = "north" else unit.variables.cp_hero = true end
        wesnoth.units.to_map(unit, x, y)
        return unit
    end
    local general = place("general_probe", "General", 1, 21, 20, 40, 40)
    general.variables.cp_hero_rework = true
    general.variables.cp_upgrade_grand_rally = 3
    general.variables.cp_upgrade_reserve_orders = 4
    local close = place("rally_1", "Creep", 7, 21, 19, 20, 20)
    local healthy = place("rally_2", "Rider", 1, 21, 21, 19, 20)
    local wounded = place("rally_3", "Vanguard", 1, 22, 20, 25, 50)
    local distant = place("rally_4", "Creep", 7, 21, 23, 20, 20)
    support.start(1)
    assert(close.variables.cp_temporary_hp == 2 and wounded.variables.cp_temporary_hp == 8)
    assert(not healthy.variables.cp_temporary_hp and not distant.variables.cp_temporary_hp)
    support.expire(7)
    assert(close.variables.cp_temporary_hp == 2 and wounded.variables.cp_temporary_hp == 8)
    support.expire(1)
    assert(close.hitpoints == 20 and wounded.hitpoints == 25)
    close:erase(); healthy:erase(); wounded:erase()
    support.start(1)
    assert(distant.variables.cp_temporary_hp == 2, "Grand Rally did not use its expanded radius")
    support.expire(1)
    general.variables.cp_upgrade_grand_rally = 2
    support.start(1)
    assert(not distant.variables.cp_temporary_hp, "Grand Rally affected an ally outside its radius")
    distant:erase(); general:erase()

    local duelist, saber = train("Duelist", "flurry", 4)
    assert(saber.strikes == 3, "Duelist must start with three saber strikes")
    assert(duelist.attacks[1].damage == saber.damage + 2 and duelist.attacks[1].number == 5,
        "Flurry 4 must retain both bonus strikes")
    local traits = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
    local rider = wesnoth.units.create { type = "CP_Hero_Rider", side = 1 }
    progression.initialize(rider, true)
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
        local bonus = math.min(rank, 2)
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
    for rank, defense in ipairs { 50, 55, 60, 70 } do
        local evasive = train("Duelist", "evasion", rank)
        assert(evasive:defense_on("Gg") == defense, "Evasion did not set the flat-ground defense floor")
        assert(evasive:defense_on("Ww") == defense, "Evasion did not set the shallow-water defense floor")
    end
end
