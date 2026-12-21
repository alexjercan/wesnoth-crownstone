-- Acceptance tests for section 5 of clanker/hero-item-rework-spec.md. Each test uses real
-- combat, so it also covers the event order. Run once from scenario_smoke.lua.

local units, tag = wesnoth.units, wml.tag
local root = "~add-ons/wesnoth-crownstone/lua/"
local combat = wesnoth.require(root .. "hero_combat.lua")
local support = wesnoth.require(root .. "hero_rework_support.lua")
local control = wesnoth.require(root .. "shop_control.lua")
local progression = wesnoth.require(root .. "hero_progression.lua")
local traits = wesnoth.require(root .. "hero_traits.lua")
local fixture = wesnoth.require("~add-ons/wesnoth-crownstone/tests/combat_fixture.lua")
local at, spawn, buy, clear, object = fixture.at, fixture.spawn, fixture.buy, fixture.clear, fixture.object
local force, forecast, attack, equip, with_roll = fixture.force, fixture.forecast, fixture.attack, fixture.equip, fixture.with_roll
local directions = { "n", "ne", "se", "s", "sw", "nw" }
local CREEP = "CP_NE_Creep_0"

-- Engine values can be floats with an integer value.
local function plain(value)
    return type(value) == "number" and math.tointeger(value) or value
end

local function same(actual, expected, message)
    actual, expected = plain(actual), plain(expected)
    assert(actual == expected, string.format("%s: expected %s, got %s", message, tostring(expected), tostring(actual)))
end

local function list(values)
    local text = {}
    for i, value in ipairs(values) do text[i] = tostring(plain(value)) end
    return table.concat(text, ",")
end

-- Set the maximum HP and fill it.
local function hp(unit, total)
    object(unit, "cp_test_hp", { tag.effect { apply_to = "hitpoints", increase_total = total - unit.max_hitpoints } })
    unit.hitpoints = total
end

local function resist(unit, values)
    local cfg = { blade = 100, pierce = 100, impact = 100, fire = 100, cold = 100, arcane = 100 }
    for name, value in pairs(values or {}) do cfg[name] = value end
    object(unit, "cp_test_resistance", { tag.effect { apply_to = "resistance", replace = true, tag.resistance(cfg) } })
end

local function weapon(unit, damage, strikes)
    object(unit, "cp_test_weapon", { tag.effect { apply_to = "attack", set_damage = damage, set_attacks = strikes } })
end

-- A unit with no resistances, 1000 HP, and strikes that always hit or always miss.
local function fighter(name, side, hex, ranks, hits, kind)
    local heat, copy = ranks and ranks.searing_heat, {}
    for id, value in pairs(ranks or {}) do
        if id ~= "searing_heat" then copy[id] = value end
    end
    ranks = copy
    local unit = spawn(name, side, hex, ranks, kind)
    -- Searing Heat also needs the weapon marker from its trait.
    if heat then buy(unit, "searing_heat", heat) end
    resist(unit)
    hp(unit, 1000)
    force(unit, hits ~= false)
    return unit
end

local function creep(hex, side) return fighter(CREEP, side or 8, hex, nil, false, "creep") end
local function lost(unit) return 1000 - unit.hitpoints end

-- Full basic attack profile -------------------------------------------------

local function check_full_profile()
    for _, offense in ipairs { true, false } do
        for strikes = 2, 6 do
            local function run(roll)
                local hero = fighter("Duelist", offense and 1 or 2, at())
                local foe = fighter("Vanguard", offense and 2 or 1, at("s"), nil, false)
                weapon(hero, 20, strikes)
                equip(hero, "keen-fang", "siphon-vial")
                hero.hitpoints = 500
                with_roll(roll, function() if offense then attack(hero, foe) else attack(foe, hero) end end)
                local damage, healed = lost(foe), hero.hitpoints - 500
                clear()
                return damage, healed
            end
            local damage, healed = run(10)
            same(damage, 40 * strikes, "Every strike must roll the same critical chance")
            same(healed, 3 * strikes, "Vampirism must exclude critical damage and include each strike")
            damage, healed = run(11)
            same(damage, 20 * strikes, "A roll above the chance is not critical")
            same(healed, 3 * strikes, "Vampirism on normal strikes")
        end
    end
    local hero = spawn("Duelist", 1, at())
    equip(hero, "twinfang-blade", "stormfang-blade", "crimson-reaver")
    same(hero.attacks[1].number, 6, "Different extra-strike items add")
    equip(hero, "twinfang-blade", "twinfang-blade")
    same(hero.attacks[1].number .. "x" .. hero.attacks[1].damage, "4x6", "A second Twinfang does not stack")
    clear()
    -- Physical items do not change a magical weapon, and the reverse.
    local pyro, blade = spawn("Pyromancer", 1, at()), spawn("Vanguard", 1, at("s"))
    equip(pyro, "blade", "crownbreaker", "bloodfang-blade")
    same(pyro.attacks[1].damage .. "x" .. pyro.attacks[1].number, "8x3", "Physical damage on a magical weapon")
    same(combat.critical_chance(pyro, "fire"), 0, "Physical critical chance on a magical weapon")
    equip(blade, "oak-staff", "eclipse-staff", "snare-staff")
    same(blade.attacks[1].damage, 8, "Magical damage on a physical weapon")
    same(combat.critical_chance(blade, "pierce"), 0, "Magical critical chance on a physical weapon")
    clear()
end

local function check_parry()
    for _, offense in ipairs { true, false } do
        local function run(roll, ranks, foe_hits, foe_type)
            local hero = fighter("Duelist", offense and 1 or 2, at(), ranks)
            local foe = fighter(foe_type or "Vanguard", offense and 2 or 1, at("s"), nil, foe_hits)
            with_roll(roll, function() if offense then attack(hero, foe) else attack(foe, hero) end end)
            local damage = lost(foe)
            clear()
            return damage
        end
        same(run(60, { parry = 4 }, false), 30, "Three misses give three extra strikes")
        same(run(61, { parry = 4 }, false), 15, "Parry above its chance")
        same(run(15, { parry = 1 }, false), 30, "Parry rank 1")
        same(run(1, { parry = 4 }, true), 15, "A landed strike cannot be parried")
        same(run(50, { parry = 4, critical_strike = 5 }, false), 60, "Extra strikes use the full critical chance")
        if not offense then same(run(1, { parry = 4 }, false, "Archer"), 0, "A ranged attacker cannot be parried")
        else same(run(1, { parry = 4 }, false, "Archer"), 15, "A target with no melee reply cannot be parried") end
    end
    local hero, foe = fighter("Duelist", 2, at(), { parry = 4 }), fighter("Vanguard", 1, at("s"), nil, false)
    foe.hitpoints = 5
    with_roll(1, function() attack(foe, hero) end)
    assert(not foe.valid and hero.experience == 8, "A Parry kill did not remove the attacker or pay XP")
    clear()
end

local function check_duelist_profile()
    local terrain = { "Gg", "Mm", "Hh", "Ss", "Ww", "Hh^Fp", "Uu", "Aa", "Ds", "Ch", "Tb", "Wwr" }
    for rank = 0, 4 do
        local hero = spawn("Duelist", 1, at())
        if rank > 0 then buy(hero, "evasion", rank) end
        for _, code in ipairs(terrain) do
            same(hero:defense_on(code), rank == 0 and (code == "Gg" and 40 or 30) or 30 + 10 * rank,
                "Duelist defense at rank " .. rank .. " on " .. code)
        end
        -- Mixed terrain uses the best defense of its parts, so forest on grass counts as flat.
        same(hero:defense_on("Gg^Fds"), rank == 0 and 40 or 30 + 10 * rank, "Duelist defense on forest on grass")
        assert(hero:movement_on("Qxua") > 20, "Evasion made impassable terrain passable")
        clear()
    end
    local hero = spawn("Duelist", 1, at())
    buy(hero, "blade_mastery", 4)
    equip(hero, "twinfang-blade")
    same(hero.attacks[1].damage .. "x" .. hero.attacks[1].number, "10x4", "Blade Mastery with Twinfang Blade")
    clear()
end

-- Pyromancer ------------------------------------------------------------------

local function check_pyromancer()
    local ranks = { ember_brand = 4, searing_heat = 4, fireburst = 5 }
    local hero = fighter("Pyromancer", 1, at(), ranks)
    local target, flank = fighter("Archer", 2, at("s"), nil, false), fighter("Archer", 2, at("s", "s"), nil, false)
    weapon(hero, 10, 3)
    equip(hero, "keen-fang")
    same(forecast(hero, target).a_dmg, 12, "The forecast must include Searing Heat for a landed strike")
    local result
    with_roll(1, function() result = attack(hero, target) end)
    same(list(result.attacker), "12,12,12", "Searing Heat must apply before the first landed strike")
    same(lost(target), 72, "Critical damage")
    same(lost(flank), 30, "Fireburst damages the unmarked flank for full damage, without critical damage")
    same(target.variables.cp_searing_heat, 20, "Searing Heat mark")
    same(flank.variables.cp_searing_heat, nil, "Fireburst applied Searing Heat")
    same(target.variables.cp_burn_damage, 7, "Burn from 12 damage at rank 4")
    same(flank.variables.cp_burn_damage, 6, "Burn from a Fireburst hit of 10")
    for _, kind in ipairs { "fire", "cold", "arcane" } do
        same(target:resistance_against(kind, false), -20, "Searing Heat for allied " .. kind)
        same(target:resistance_against(kind, true), -20, "Searing Heat on retaliation for " .. kind)
    end
    same(target:resistance_against("blade", false), 0, "Searing Heat lowered physical resistance")
    -- Later changes must not change a stored tick.
    object(target, "cp_test_late", { tag.effect { apply_to = "resistance", tag.resistance { fire = -50 } } })
    hero.attacks[1].damage = 50
    local before = target.hitpoints
    combat.burn_turn(2)
    same(before - target.hitpoints, 7, "First Burn tick")
    combat.burn_turn(2)
    same(before - target.hitpoints, 14, "Second Burn tick")
    combat.burn_turn(2)
    same(before - target.hitpoints, 14, "Burn lasted too long")
    clear()

    hero = fighter("Pyromancer", 1, at(), { searing_heat = 4 })
    target = fighter("Archer", 2, at("s"), nil, false)
    weapon(hero, 10, 1)
    attack(hero, target)
    control.end_turn(2)
    same(target.variables.cp_searing_heat, nil, "Searing Heat did not expire after the target's turn")
    same(list(attack(hero, target).attacker), "10", "Searing Heat ignored its immunity")
    target.variables.cp_searing_heat_immune = wesnoth.current.turn
    control.end_turn(2)
    same(list(attack(hero, target).attacker), "12", "Searing Heat immunity lasted too long")
    control.cleanse_heat(target)
    same(list(attack(hero, target).attacker), "10", "A cleanse gave no Searing Heat immunity")
    clear()

    -- Retaliation applies only Ember Brand.
    hero = fighter("Pyromancer", 2, at(), ranks)
    local foe, ally = fighter("Archer", 1, at("s"), nil, false), fighter("Archer", 1, at("s", "s"))
    weapon(hero, 10, 1)
    attack(foe, hero)
    same(lost(foe), 10, "Fireball retaliation")
    same(foe.variables.cp_burn_damage, 6, "Retaliation must apply Ember Brand")
    same(foe.variables.cp_searing_heat, nil, "Retaliation applied Searing Heat")
    same(lost(ally), 0, "Retaliation activated Fireburst")
    clear()

    local shares = { 3, 5, 6, 8, 10 } -- 4.5 rounds up.
    for rank, damage in ipairs(shares) do
        hero, target = fighter("Pyromancer", 1, at(), { fireburst = rank }), fighter("Archer", 2, at("s"), nil, false)
        flank = fighter("Archer", 2, at("s", "s"))
        weapon(hero, 10, 2)
        attack(hero, target)
        same(lost(flank), 2 * damage, "Fireburst rank " .. rank)
        clear()
    end
    for rank, tick in ipairs { 3, 4, 5, 6 } do
        hero, target = fighter("Pyromancer", 1, at(), { ember_brand = rank }), fighter("Archer", 2, at("s"), nil, false)
        weapon(hero, 10, 1)
        attack(hero, target)
        same(target.variables.cp_burn_damage .. "x" .. target.variables.cp_burn_turns, tick .. "x" .. (rank == 1 and 1 or 2),
            "Ember Brand rank " .. rank)
        clear()
    end
    hero = spawn("Pyromancer", 1, at())
    buy(hero, "flame_mastery", 4)
    same(hero.attacks[1].damage, 12, "Flame Mastery")
    local fire = hero:resistance_against("fire", false)
    buy(hero, "spellshield", 4)
    same(hero:resistance_against("fire", false), fire + 20, "Spellshield")
    clear()
end

-- Shieldbearer and percentage HP ----------------------------------------------

local function check_shieldbearer()
    local hero = spawn("Shieldbearer", 2, at(), { shield_lock = 4 })
    hp(hero, 100)
    local foe, archer = spawn("Vanguard", 1, at("s")), spawn("Archer", 1, at("n"))
    force(foe, false)
    force(archer, false)
    force(hero, false)
    for i = 1, 5 do
        attack(i % 2 == 0 and archer or foe, hero)
        same(hero.variables.cp_temporary_hp, 8 * i, "Shield Lock after enemy attack " .. i)
    end
    same(hero.hitpoints .. "/" .. hero.max_hitpoints, "140/140", "Shield Lock total")
    same(support.ordinary_max(hero), 100, "Shield Lock changed ordinary HP")
    hero.hitpoints = 90 -- 50 ordinary HP.
    support.expire(2)
    same(hero.hitpoints .. "/" .. hero.max_hitpoints, "50/100", "Unused Shield Lock removed ordinary HP")
    clear()

    hero, foe = fighter("Shieldbearer", 2, at(), { shield_lock = 4 }), fighter("Vanguard", 1, at("s"))
    attack(foe, hero)
    same(hero.variables.cp_temporary_hp, 80, "Shield Lock must give one award for a full combat")
    hero.hitpoints = 1000
    attack(foe, hero)
    same(hero.variables.cp_temporary_hp, 136, "Damage must reduce the old buffer before the new award")
    clear()
    hero, foe = fighter("Shieldbearer", 1, at(), { shield_lock = 4 }), fighter("Vanguard", 2, at("s"), nil, false)
    attack(hero, foe)
    same(hero.variables.cp_temporary_hp, nil, "Shield Lock on an own attack")
    clear()

    hero = spawn("Shieldbearer", 1, at())
    local ally = spawn("Archer", 1, at("n"))
    local pierce = ally:resistance_against("pierce", false)
    buy(hero, "guard_aura", 4)
    for kind, value in pairs { blade = 40, pierce = 40, impact = 20 } do
        same(hero:resistance_against(kind, false), value, "Guard Aura on the Shieldbearer for " .. kind)
    end
    same(ally:resistance_against("pierce", false), pierce + 20, "Guard Aura on an ally")
    equip(ally, "bastion-shield")
    same(ally:resistance_against("pierce", false), pierce + 40, "Guard Aura must add to item resistance")
    clear()

    for _, case in ipairs { { "Shieldbearer", "fortitude", { 49, 53, 57, 60 }, 64 },
        { "Vanguard", "iron_constitution", { 46, 50, 54, 58 }, 63 } } do
        hero = spawn(case[1], 1, at())
        local current = hero.hitpoints
        for rank, total in ipairs(case[3]) do
            buy(hero, case[2], 1)
            same(hero.max_hitpoints, total, case[2] .. " rank " .. rank)
            same(hero.hitpoints, current, case[2] .. " healed the hero")
        end
        equip(hero, "iron-rivet")
        same(hero.max_hitpoints, case[4], case[2] .. " must include flat item HP")
        clear()
    end

    -- 25% ring 1; 50%; 50/25%; 50/25/12.5%; 100/50/25%.
    for rank, expected in ipairs { { 10, 0, 0 }, { 20, 0, 0 }, { 20, 10, 0 }, { 20, 10, 5 }, { 40, 20, 10 } } do
        hero = fighter("Shieldbearer", 1, at(), { aftershock = rank })
        weapon(hero, 40, 1)
        foe = fighter("Archer", 2, at("s"), nil, false)
        local rings = { fighter("Archer", 2, at("s", "s")), fighter("Archer", 2, at("s", "s", "s")),
            fighter("Archer", 2, at("s", "s", "s", "s")) }
        attack(hero, foe)
        same(lost(foe), 40, "Aftershock hit the primary target")
        for ring, damage in ipairs(expected) do same(lost(rings[ring]), damage, "Aftershock rank " .. rank .. " ring " .. ring) end
        clear()
    end
end

local function check_percentages()
    for rank, damage in ipairs { 11, 11, 11, 12 } do
        for _, offense in ipairs { true, false } do
            local hero = fighter("Shieldbearer", offense and 1 or 2, at(), { shock = rank })
            local foe = fighter("Vanguard", offense and 2 or 1, at("s"), nil, false)
            local result = offense and attack(hero, foe).attacker or attack(foe, hero).defender
            same(list(result), damage .. "," .. damage, "Shock rank " .. rank .. " on 10 damage")
            clear()
        end
    end
    local hero, foe = fighter("Shieldbearer", 1, at(), { shock = 4 }), fighter("Vanguard", 2, at("s"))
    equip(hero, "blade", "blade")
    same(forecast(hero, foe).a_dmg, 16, "Shock must apply after flat item damage") -- 14 * 1.2
    clear()
    hero, foe = fighter("Archer", 1, at()), fighter("Vanguard", 2, at("s"))
    spawn("General", 1, at("n"), { leadership = 1 })
    same(forecast(hero, foe).a_dmg, 9, "Leadership 5% must add at least 1")
    clear()
end

-- Archer ------------------------------------------------------------------------

local function check_archer()
    for rank, expected in ipairs { { 14, 0 }, { 14, 9 }, { 20, 9 }, { 20, 13 }, { 24, 16 } } do
        local hero = fighter("Archer", 1, at(), { chain_arrow = rank })
        weapon(hero, 20, 1)
        local target, other = fighter("Vanguard", 2, at("s"), nil, false), fighter("Vanguard", 2, at("s", "s"))
        attack(hero, target)
        same(lost(other) .. "/" .. lost(target) - 20, expected[1] .. "/" .. expected[2], "Chain Arrow rank " .. rank)
        clear()
    end
    local hero, foe = fighter("Archer", 2, at(), { chain_arrow = 5 }), fighter("Archer", 1, at("s"), nil, false)
    local other = fighter("Archer", 1, at("s", "s"))
    attack(foe, hero)
    same(lost(other), 0, "Retaliation activated Chain Arrow")
    clear()
    -- A creep uses the creep damage stream. Heroes never do.
    hero = fighter("Archer", 1, at(), { chain_arrow = 2 })
    weapon(hero, 20, 1)
    equip(hero, "slayer-bow")
    foe, other = fighter("Vanguard", 2, at("s"), nil, false), creep(at("s", "s"))
    attack(hero, foe)
    same(lost(other) .. "/" .. lost(foe), "17/29", "Creep damage leaked in a mixed Chain Arrow")
    clear()

    local map, hex = wesnoth.current.map, at()
    local original = map[hex]
    for _, case in ipairs { { "Gg^Fds", true, "12,16,21,26" }, { "Gg", true, "10,14,18,22" }, { "Gg^Fds", false, "10,10,10,10" } } do
        map[hex] = case[1]
        hero = fighter("Archer", case[2] and 1 or 2, hex, { steady_aim = 4, woodland_marksman = 4 })
        weapon(hero, 10, 4)
        foe = fighter("Archer", case[2] and 2 or 1, at("s"), nil, false)
        local result = case[2] and attack(hero, foe).attacker or attack(foe, hero).defender
        same(list(result), case[3], "Steady Aim and Woodland Marksman on " .. case[1])
        clear()
    end
    for rank = 1, 4 do
        map[hex] = "Gg^Fds"
        hero = spawn("Archer", 1, hex)
        local vision = hero.vision
        local open = hero:defense_on("Gg")
        buy(hero, "woodcraft", rank)
        same(hero:defense_on("Gg^Fds"), 40 + 10 * rank, "Woodcraft forest defense")
        same(hero:defense_on("Gg"), open, "Woodcraft changed open terrain")
        same(hero.vision, vision + math.min(rank, 3), "Woodcraft vision")
        same(hero:matches { ability = "cp_ambush" }, rank == 4, "Ambush at rank " .. rank)
        clear()
    end
    map[hex] = original
end

-- Forward and rear secondary damage ----------------------------------------------

local function check_sweep_and_harvest()
    for i, forward in ipairs(directions) do
        for _, rank in ipairs { 1, 4, 5 } do
            local hero = fighter("Vanguard", 1, at(), { sweeping_spear = rank })
            weapon(hero, 20, 1)
            local ring = {}
            for step = 0, 5 do ring[step] = fighter("Archer", 2, at(directions[(i - 1 + step) % 6 + 1]), nil, false) end
            attack(hero, ring[0])
            local front, rear = rank == 1 and 5 or 20, rank == 5 and 10 or 0
            local expected = { [0] = 20, front, rear, rear, rear, front }
            for step = 0, 5 do
                same(lost(ring[step]), expected[step], "Sweeping Spear rank " .. rank .. " facing " .. forward .. " step " .. step)
            end
            clear()
        end
    end
    local hero, foe = fighter("Vanguard", 2, at(), { sweeping_spear = 5 }), fighter("Vanguard", 1, at("s"), nil, false)
    local other = fighter("Archer", 1, at("se"))
    attack(foe, hero)
    same(lost(other), 0, "Retaliation activated Sweeping Spear")
    clear()

    -- Creep damage in an innate cleave: a creep next to a hero target, and the reverse.
    for _, creep_first in ipairs { true, false } do
        hero = fighter("Vanguard", 1, at(), { sweeping_spear = 4 })
        weapon(hero, 10, 1)
        equip(hero, "slayer-bow")
        local small = creep(at(creep_first and "s" or "se"))
        local big = fighter("Archer", 2, at(creep_first and "se" or "s"), nil, false)
        attack(hero, creep_first and small or big)
        same(lost(small) .. "/" .. lost(big), "15/10", "Creep-only damage in a cleave")
        clear()
    end

    -- Harvest Cleave: creep target and creep flanks only.
    local function harvest(target_is_creep, defending)
        hero = fighter("Rider", defending and 2 or 1, at())
        weapon(hero, 10, 1)
        equip(hero, "harvest-bow", "slayer-bow")
        local enemy_side = defending and 7 or 8
        local target
        if target_is_creep then target = creep(at("s"), enemy_side)
        else target = fighter("Vanguard", defending and 1 or 2, at("s"), nil, false) end
        local flank, rear = creep(at("se"), enemy_side), creep(at("n"), enemy_side)
        local bystander = fighter("Archer", defending and 1 or 2, at("sw"), nil, false)
        if defending then attack(target, hero) else attack(hero, target) end
        local text = list { lost(target), lost(flank), lost(rear), lost(bystander) }
        clear()
        return text
    end
    same(harvest(true), "17,9,0,0", "Harvest Cleave with Slayer Bow")
    same(harvest(false), "10,0,0,0", "Harvest Cleave from a hero target")
    same(harvest(false, true), "10,0,0,0", "Harvest Cleave on retaliation")
end

local function check_javelineer()
    for rank = 1, 5 do
        for i, forward in ipairs(directions) do
            local left, right = directions[(i - 2) % 6 + 1], directions[i % 6 + 1]
            local hero = fighter("Javelineer", 1, at(), { javelin_fan = rank })
            weapon(hero, 20, 1)
            local target = fighter("Archer", 2, at(forward), nil, false)
            local flanks = { fighter("Archer", 2, at(left)), fighter("Archer", 2, at(right)) }
            local outer = {}
            for _, path in ipairs { { left, left }, { left, forward }, { forward, forward }, { right, forward }, { right, right } } do
                outer[#outer + 1] = fighter("Archer", 2, at(path[1], path[2]))
            end
            local rear = fighter("Archer", 2, at(directions[(i + 2) % 6 + 1]))
            attack(hero, target)
            for _, unit in ipairs(flanks) do same(lost(unit), math.min(rank, 4) * 5, "Javelin Fan flank rank " .. rank) end
            for _, unit in ipairs(outer) do same(lost(unit), rank == 5 and 10 or 0, "Javelin Barrage cone rank " .. rank) end
            same(lost(target) .. "/" .. lost(rear), "20/0", "Javelin Fan target and rear")
            clear()
        end
    end
    local hero, foe = fighter("Javelineer", 2, at(), { javelin_fan = 5 }), fighter("Archer", 1, at("s"), nil, false)
    local other = fighter("Archer", 1, at("se"))
    attack(foe, hero)
    same(lost(other), 0, "Retaliation activated Javelin Fan")
    clear()

    hero = spawn("Javelineer", 1, at())
    local impact = hero:resistance_against("impact", false)
    buy(hero, "javelin_mastery", 4)
    buy(hero, "field_armor", 4)
    same(hero.attacks[1].damage .. "x" .. hero.attacks[1].number, "14x2", "Javelin Mastery")
    same(hero:resistance_against("impact", false), impact + 20, "Field Armor")
    equip(hero, "twinfang-blade")
    same(hero.attacks[1].damage .. "x" .. hero.attacks[1].number, "15x3", "Javelin Mastery with Twinfang Blade")
    clear()
    for _, case in ipairs { { 1, 0, 1 }, { 4, 0, 4 }, { 4, 3, 5 }, { 1, 9, 9 } } do
        hero, foe = fighter("Javelineer", 1, at(), { kite = case[1] }), fighter("Vanguard", 2, at("s"), nil, false)
        hero.moves = case[2]
        attack(hero, foe)
        same(hero.moves, case[3], "Kite rank " .. case[1] .. " from " .. case[2] .. " MP")
        clear()
    end
    for _, offense in ipairs { true, false } do
        hero, foe = spawn("Javelineer", offense and 1 or 2, at()), spawn("Archer", offense and 2 or 1, at("s"))
        local function chance() return offense and forecast(hero, foe).a_cth or forecast(foe, hero).d_cth end
        local plain = chance()
        hero.variables.cp_upgrade_pinpoint_throw = 4
        same(chance(), math.max(plain, math.min(90, plain + 20)), "Pinpoint Throw")
        clear()
    end
end

-- Vanguard Intercept ----------------------------------------------------------------

local function check_intercept()
    local function run(guard_hp, options)
        options = options or {}
        local foe = fighter(options.creep and "CP_SW_Creep_0" or "Vanguard", options.creep and 7 or 1, at(), nil, true,
            options.creep and "creep" or nil)
        weapon(foe, 20, options.strikes or 1)
        if options.crit then equip(foe, "keen-fang") end
        local ally = fighter("Archer", 2, at("s"), nil, false)
        if options.resistance then resist(ally, { pierce = options.resistance }) end
        local guard = spawn("Vanguard", 2, at("s", "s"), { intercept = options.rank or 4 })
        hp(guard, 1000)
        guard.hitpoints = guard_hp
        if options.ally_hp then ally.hitpoints = options.ally_hp end
        local shown = options.creep and 0 or forecast(foe, ally).a_dmg
        with_roll(options.crit and 1 or 100, function() attack(foe, ally) end)
        local text = (options.ally_hp or 1000) - ally.hitpoints .. "/" .. guard_hp - guard.hitpoints
        clear()
        return text, shown
    end
    local text, shown = run(1000)
    same(text, "12/8", "Intercept rank 4")
    same(shown, 12, "The forecast ignores Intercept")
    same(run(1000, { rank = 1 }), "18/2", "Intercept rank 1")
    same(run(1000, { strikes = 3 }), "36/24", "Intercept on every strike")
    same(run(5), "16/4", "Intercept must leave the Vanguard 1 HP")
    same(run(1), "20/0", "Intercept at 1 HP")
    same(run(1000, { ally_hp = 15 }), "12/8", "Intercept must save an ally who survives the split")
    same(run(1000, { crit = true }), "24/16", "Intercept must split critical damage")
    same(run(1000, { resistance = 87 }), "11/6", "Intercept must use only the ally's resistance") -- 17 damage.
    clear()
    -- Creeps deal reduced damage to heroes, and Intercept does not apply.
    text = run(1000, { creep = true })
    same(text, "5/0", "Intercept on a creep attack")
end

-- Statuses ------------------------------------------------------------------------------

local function check_cold_snap()
    local frost = fighter("Frostcaller", 1, at("n"), { cold_snap = 4, frozen_crossing = 4 })
    local target = fighter("Vanguard", 2, at(), nil, false)
    resist(target, { cold = 50 })
    attack(frost, target)
    same(target.variables.cp_cold_snap, 40, "Cold Snap mark")
    local ally = fighter("Vanguard", 1, at("s"))
    weapon(ally, 100, 1)
    equip(ally, "keen-fang")
    for i = 1, 2 do
        local before = target.hitpoints
        with_roll(i == 1 and 100 or 1, function() attack(ally, target) end)
        same(before - target.hitpoints, i == 1 and 120 or 220, "Cold Snap on 100 lost HP at 50% resistance")
        same(target.variables.cp_cold_snap, 40, "Cold Snap was consumed")
    end
    local before = target.hitpoints
    local dealt = 0
    for _, damage in ipairs(attack(frost, target).attacker) do dealt = dealt + damage end
    same(before - target.hitpoints, dealt, "The Frostcaller activated its own Cold Snap")
    -- A kill by the bonus pays the striking ally.
    local gold = wesnoth.sides[1].gold
    target.hitpoints, ally.experience = 110, 0
    attack(ally, target)
    assert(not target.valid and ally.experience == 8, "Cold Snap did not pay the striking ally")
    same(wesnoth.sides[1].gold - gold, 20, "Cold Snap kill gold")
    wesnoth.sides[1].gold = gold
    clear()

    frost, target = fighter("Frostcaller", 1, at("n"), { cold_snap = 1, frozen_crossing = 4 }), fighter("Vanguard", 2, at(), nil, false)
    attack(frost, target)
    target.moves = target.max_moves
    combat.apply_frozen_moves(2)
    same(target.moves, 1, "Frozen Crossing rank 4")
    combat.end_turn(2)
    same(target.variables.cp_frozen_crossing, nil, "Frozen Crossing did not expire")
    combat.start_turn(1)
    same(target.variables.cp_cold_snap, nil, "Cold Snap did not expire at the Frostcaller's turn")
    clear()
    frost, target = fighter("Frostcaller", 2, at("n"), { cold_snap = 2, frozen_crossing = 2 }), fighter("Archer", 1, at(), nil, false)
    attack(target, frost)
    same(target.variables.cp_cold_snap .. "/" .. target.variables.cp_frozen_crossing, "20/2", "Frost retaliation marks")
    clear()
end

local function check_guiding_light()
    local light = fighter("Lightkeeper", 1, at("n"), { guiding_light = 4 })
    local target = spawn("Vanguard", 2, at())
    hp(target, 1000)
    local ally, small = spawn("Archer", 1, at("s")), spawn("CP_SW_Creep_0", 7, at("se"), nil, "creep")
    local plain, own, minor = forecast(ally, target).a_cth, forecast(light, target).a_cth, forecast(small, target).a_cth
    attack(light, target)
    local expected = math.max(plain, math.min(90, plain + 20))
    for _ = 1, 2 do
        same(forecast(ally, target).a_cth, expected, "Guiding Light accuracy")
        attack(ally, target)
    end
    same(forecast(light, target).a_cth, own, "Guiding Light helped its source")
    same(forecast(small, target).a_cth, minor, "Guiding Light helped a creep")
    combat.start_turn(1)
    same(forecast(ally, target).a_cth, plain, "Guiding Light did not expire")
    clear()
end

local function check_item_control()
    local turn = wesnoth.current.turn
    local function run(name, item, offense, resist_control)
        local hero = fighter(name, offense and 1 or 2, at())
        equip(hero, item)
        local foe_type = name == "Vanguard" and "Duelist" or "Archer"
        local foe = fighter(foe_type, offense and 2 or 1, at("s"), nil, false)
        if resist_control then foe.variables.cp_shop_slow_immune, foe.variables.cp_shop_pin_immune = turn, turn end
        if offense then attack(hero, foe) else attack(foe, hero) end
        return foe
    end
    local function state(foe)
        local vars = foe.variables
        local text = (vars.cp_shop_daze_turn and "daze " or "") .. (vars.cp_shop_slow_turn and "slow " or "")
            .. (vars.cp_shop_pin_turn and "pin " or "")
        clear()
        return text
    end
    same(state(run("Vanguard", "breaker-blade", true)), "daze ", "Breaker Blade")
    same(state(run("Vanguard", "crownbreaker", true)), "daze ", "Crownbreaker")
    same(state(run("Vanguard", "breaker-blade", false)), "", "Daze on retaliation")
    same(state(run("Pyromancer", "breaker-blade", true)), "", "Daze from a magical weapon")
    same(state(run("Pyromancer", "frostbite-staff", true)), "slow ", "Frostbite Staff")
    same(state(run("Pyromancer", "snare-staff", true)), "pin ", "Snare Staff")
    same(state(run("Pyromancer", "snare-staff", false)), "", "Pin on retaliation")
    same(state(run("Vanguard", "snare-staff", true)), "", "Pin from a physical weapon")
    same(state(run("Pyromancer", "snare-staff", true, true)), "", "Pin ignored its immunity")
    same(state(run("Pyromancer", "frostbite-staff", true, true)), "", "Slow ignored its immunity")

    local foe = run("Pyromancer", "snare-staff", true)
    foe.moves, foe.attacks_left = foe.max_moves, 1
    control.refresh(2)
    same(foe.moves, 1, "Pinned movement")
    control.end_turn(2)
    same(foe.variables.cp_shop_pin_immune, turn + 1, "Pin immunity")
    clear()
    foe = run("Vanguard", "breaker-blade", true)
    foe.moves, foe.attacks_left = foe.max_moves, 1
    control.refresh(2)
    same(foe.moves .. "/" .. foe.attacks_left, foe.max_moves .. "/0", "Dazed turn")
    clear()
end

-- Rider ------------------------------------------------------------------------------------

local function check_rider()
    local gold = wesnoth.sides[1].gold
    local hero = fighter("Rider", 1, at(), { momentum = 5 })
    buy(hero, "recon", 4)
    same(hero.max_moves, 10, "Recon rank 4")
    for i, moves in ipairs { 8, 6, 4, 3, 2 } do
        local victim = creep(at("s"))
        victim.hitpoints = 1
        hero.moves = 0
        attack(hero, victim)
        same(hero.moves .. "/" .. hero.attacks_left, moves .. "/1", "Momentum kill " .. i)
    end
    local victim = creep(at("s"))
    victim.hitpoints = 1
    attack(hero, victim)
    same(hero.attacks_left, 0, "A sixth Momentum refund")
    clear()

    for _, case in ipairs { { true, 5 }, { false, 0 } } do -- 20% of 29 missing HP.
        hero = spawn("Rider", case[1] and 1 or 2, at(), { second_wind = 4, momentum = 5 })
        force(hero, true)
        hero.hitpoints = 10
        victim = spawn(case[1] and CREEP or "CP_SW_Creep_0", case[1] and 8 or 1, at("s"), nil, "creep")
        victim.hitpoints = 1
        force(victim, false)
        if case[1] then attack(hero, victim) else attack(victim, hero) end
        same(hero.hitpoints, 10 + case[2], "Second Wind")
        clear()
    end
    hero = fighter("Rider", 1, at(), { momentum = 5, second_wind = 4 })
    hero.hitpoints = 500
    local tower = spawn("CP_Outer_Tower", 8, at("s"), nil, "neutral")
    tower.hitpoints = 1
    attack(hero, tower)
    assert(not tower.valid, "The tower fixture survived")
    same(hero.attacks_left .. "/" .. hero.hitpoints, "0/500", "A structure kill gave Momentum or Second Wind")
    clear()

    for rank, damage in ipairs { 13, 16, 19, 22 } do
        hero = fighter("Rider", 1, at(), { lance_charge = rank })
        local foe = fighter("Vanguard", 2, at("s"))
        local result = attack(hero, foe)
        same(list(result.attacker), damage .. "," .. damage, "Lance Charge rank " .. rank)
        same(result.defender[1], 8 * (4 + rank) // 4, "Lance Charge retaliation")
        clear()
        hero, foe = fighter("Rider", 2, at(), { lance_charge = rank }), fighter("Vanguard", 1, at("s"))
        result = attack(foe, hero)
        same(result.attacker[1] .. "/" .. result.defender[1], "8/11", "Lance Charge when defending")
        clear()
    end
    -- Bounty Bow pays one more gold for a creep. The creep still pays 4 XP.
    wesnoth.sides[1].gold = gold
    hero = fighter("Rider", 1, at())
    equip(hero, "bounty-bow")
    victim = creep(at("s"))
    victim.hitpoints = 1
    attack(hero, victim)
    same(wesnoth.sides[1].gold - gold .. "/" .. hero.experience, "6/4", "Bounty Bow")
    wesnoth.sides[1].gold = gold
    clear()
end

-- Support heroes -----------------------------------------------------------------------------

local function check_general()
    local general = spawn("General", 1, at(), { reserve_orders = 4, grand_rally = 5, leadership = 4 })
    hp(general, 100)
    local ally, small = spawn("Archer", 1, at("n")), spawn("CP_SW_Creep_0", 7, at("s"), nil, "creep")
    local far, foe = spawn("Archer", 1, at("ne", "ne", "ne", "ne")), spawn("Vanguard", 2, at("ne", "ne", "ne", "ne", "ne"))
    same(forecast(far, foe).a_dmg, 8 * 115 // 100 + 1, "Field Command Leadership at distance 4") -- 8 * 1.25 * 1.0 pierce.
    ally.hitpoints = 20
    support.start(1)
    same(ally.variables.cp_temporary_hp .. "/" .. small.variables.cp_temporary_hp, "12/12", "Reserve Orders")
    same(general.variables.cp_temporary_hp or far.variables.cp_temporary_hp, nil, "Reserve Orders reached the General or a distant ally")
    same(ally.hitpoints, 32, "Reserve Orders buffer")
    ally.hitpoints = 27 -- 5 damage.
    support.spend(ally, 5)
    same(ally.variables.cp_temporary_hp .. "/" .. ally.hitpoints, "7/27", "Reserve Orders absorption")
    support.end_turn(1)
    same(ally.variables.cp_temporary_hp, 7, "Adjacent Reserve Orders ended too early")
    units.to_map(ally, at("n", "n").x, at("n", "n").y)
    support.end_turn(1)
    same((ally.variables.cp_temporary_hp or 0) .. "/" .. ally.hitpoints, "0/20", "Reserve Orders after the ally left")
    support.expire(1)
    same((small.variables.cp_temporary_hp or 0) .. "/" .. small.hitpoints, "0/" .. small.max_hitpoints, "Reserve Orders expiry")
    clear()

    -- A creep spends Reserve Orders in real combat, and expiry keeps its ordinary HP.
    general = spawn("General", 1, at(), { reserve_orders = 4 })
    hp(general, 100)
    small = fighter(CREEP, 7, at("n"), nil, false, "creep")
    support.start(1)
    same(small.variables.cp_temporary_hp .. "/" .. small.hitpoints, "12/1012", "Reserve Orders on a creep")
    foe = fighter("Vanguard", 2, at("n", "n"), nil, true)
    weapon(foe, 5, 1)
    attack(foe, small)
    same(small.variables.cp_temporary_hp .. "/" .. small.hitpoints, "7/1007", "A creep hit did not spend Reserve Orders")
    support.expire(1)
    same((small.variables.cp_temporary_hp or 0) .. "/" .. small.hitpoints, "0/1000", "Reserve Orders expiry took ordinary creep HP")
    clear()
end

local function check_suppression()
    for rank, percent in ipairs { 5, 10, 15, 20, 30 } do
        for _, name in ipairs { "Frostcaller", "Lightkeeper" } do
            local source = spawn(name, 2, at("n", "n"), { winter_dread = rank, blinding_light = rank })
            local foe = spawn("Archer", 1, at())
            weapon(foe, 100, 1)
            local target = spawn("Vanguard", 2, at("s"))
            resist(target)
            local near = forecast(foe, target)
            units.to_map(source, at("n", "n", "n").x, at("n", "n", "n").y)
            local clean = forecast(foe, target)
            if name == "Frostcaller" then
                same(plain(near.a_dmg) .. "/" .. plain(clean.a_dmg), 100 - percent .. "/100", "Winter Dread rank " .. rank)
            else
                same(near.a_cth, math.max(math.min(20, clean.a_cth), clean.a_cth - percent), "Blinding Light rank " .. rank)
            end
            clear()
        end
    end
end

local function check_blessed_march()
    local light = spawn("Lightkeeper", 1, at(), { blessed_march = 4 })
    local ally, small = spawn("Javelineer", 1, at("n"), { kite = 1 }), spawn("CP_SW_Creep_0", 1, at("s"), nil, "creep")
    for _, unit in ipairs { light, ally, small } do
        unit.canrecruit, unit.moves = true, unit.max_moves
    end
    support.moves(1)
    same(ally.moves .. "/" .. ally.max_moves, "9/5", "Blessed March at full HP")
    same(light.moves .. "/" .. small.moves, light.max_moves .. "/" .. small.max_moves, "Blessed March on itself or a creep")
    local foe = spawn("Vanguard", 2, at("n", "n"))
    hp(foe, 1000)
    attack(ally, foe)
    same(ally.moves, 9, "A refund removed the Blessed March bonus")
    ally.variables.cp_frozen_crossing = 3
    combat.apply_frozen_moves(1)
    same(ally.moves, 6, "Frozen Crossing after Blessed March")
    clear()
end

-- Heroes from an older save keep skills that have a replacement. Others get their XP back.
local function check_migration()
    local gameplay_rules = wml.variables.cp_rules
    local hero = spawn("Duelist", 1, at())
    hero.variables.cp_rules, hero.variables.cp_hero_rank = nil, 3
    hero.variables.cp_upgrade_flurry, hero.variables.cp_upgrade_riposte = 2, 1
    hero.variables.cp_shop_inventory = { slot1 = "cp254-harrier-bow" }
    hero.experience = 5
    local other = spawn("Duelist", 1, at("s"))
    other.variables.cp_rules, other.variables.cp_hero_rank, other.variables.cp_upgrade_old_skill = nil, 2, 2
    other.experience = 3
    wml.variables.cp_rules = nil
    wesnoth.game_events.fire("preload")
    same(progression.rank(hero, "blade_mastery") .. progression.rank(hero, "parry") .. hero.level .. hero.experience, "2135",
        "Renamed skills did not keep their ranks")
    same(hero.attacks[1].damage, 7, "A migrated skill has no effect")
    same(hero.variables.cp_creep_damage, 2, "Harrier Bow did not become Bounty Bow")
    same(other.level .. "/" .. other.experience, "0/25", "Removed skills did not return 22 XP")
    same(wml.variables.cp_rules, gameplay_rules, "The save was not marked as migrated")
    clear()
end

-- Duplicate components: each stat stacks or not by itself.
local function check_duplicates()
    local shop_effects = wesnoth.require(root .. "shop_effects.lua")
    local function stats(unit)
        return { damage = unit.attacks[1].damage, hp = unit.max_hitpoints, vision = unit.vision,
            blade = unit:resistance_against("blade", false), fire = unit:resistance_against("fire", false),
            creep = shop_effects.creep_damage(unit), regen = shop_effects.recovery(unit) }
    end
    local function delta(name, ids, expected)
        local unit = spawn(name, 1, at())
        equip(unit)
        local base = stats(unit)
        equip(unit, table.unpack(ids))
        local after, text = stats(unit), {}
        for _, key in ipairs { "damage", "hp", "vision", "blade", "fire", "creep", "regen" } do
            text[#text + 1] = key .. "=" .. tostring(plain(after[key] - base[key]))
        end
        same(table.concat(text, ","), expected, "Duplicate " .. ids[1])
        clear()
    end
    delta("Vanguard", { "blade", "blade" }, "damage=4,hp=0,vision=0,blade=0,fire=0,creep=0,regen=0")
    delta("Pyromancer", { "oak-staff", "oak-staff" }, "damage=4,hp=0,vision=0,blade=0,fire=0,creep=0,regen=0")
    delta("Archer", { "hunters-bow", "hunters-bow" }, "damage=0,hp=0,vision=1,blade=0,fire=0,creep=4,regen=0")
    delta("Vanguard", { "wooden-shield", "wooden-shield" }, "damage=0,hp=6,vision=0,blade=10,fire=0,creep=0,regen=0")
    delta("Vanguard", { "cloak", "cloak" }, "damage=0,hp=4,vision=0,blade=0,fire=6,creep=0,regen=1")
    delta("Vanguard", { "padded-vest", "padded-vest" }, "damage=0,hp=4,vision=0,blade=6,fire=0,creep=0,regen=1")
    delta("Vanguard", { "field-dressing", "field-dressing", "field-dressing" }, "damage=0,hp=0,vision=0,blade=0,fire=0,creep=0,regen=3")
    delta("Vanguard", { "keen-fang", "keen-fang" }, "damage=0,hp=0,vision=0,blade=0,fire=0,creep=0,regen=0")
    local unit = spawn("Vanguard", 1, at())
    equip(unit, "keen-fang", "keen-fang")
    same(combat.critical_chance(unit, "pierce"), 20, "Duplicate Keen Fang critical chance")
    clear()
end

-- Hold Ground: 40% of 57 missing HP at rank 4. The tooltip and the turn start share one rule.
-- Field Command raises Formation and Good Fortune by 25%.
local function check_hold_ground_and_command()
    local interface = wesnoth.interface
    local displayed, viewing = interface.get_displayed_unit, interface.get_viewing_side
    local hero = spawn("Vanguard", 1, at(), { hold_ground = 4 })
    hp(hero, 58)
    hero.hitpoints = 1
    interface.get_displayed_unit = function() return hero end
    interface.get_viewing_side = function() return 1, false end
    local ok, err = pcall(function()
        local text = {}
        for element in wml.child_range(interface.game_display.unit_status(), "element") do
            text[#text + 1] = tostring(element.tooltip)
        end
        text = table.concat(text, "\n")
        assert(text:find("+22 HP: Hold Ground", 1, true), "Hold Ground rank 4 at 1/58 HP: " .. text)
    end)
    interface.get_displayed_unit, interface.get_viewing_side = displayed, viewing
    clear()
    assert(ok, err)

    spawn("General", 1, at(), { formation = 4, good_fortune = 4, grand_rally = 5 })
    local ally = spawn("Vanguard", 1, at("n", "n", "n", "n"))
    local auras = traits.auras(ally)
    same(auras.formation .. "/" .. auras.fortune, "25/25", "Field Command Formation and Good Fortune at distance 4")
    clear()
end

-- Grand Rally ranks 0-5 give radius 1, 2, 3, 4, 5, 5 in the rule, the forecast and the overlay.
local function check_grand_rally_radius()
    local overlay = wesnoth.require(root .. "aura_overlay.lua")
    for rank = 0, 5 do
        local radius = math.min(5, 1 + rank)
        local bonus = 5 * (rank == 5 and 5 or 4) // 4
        for _, distance in ipairs { radius, radius + 1 } do
            local ranks = { leadership = 1, formation = 1, good_fortune = 1 }
            if rank > 0 then ranks.grand_rally = rank end
            local general = spawn("General", 1, at(), ranks)
            local steps = {}
            for i = 1, distance do steps[i] = "n" end
            local ally = spawn("Vanguard", 1, at(table.unpack(steps)))
            steps[#steps + 1] = "se"
            local foe = spawn("Vanguard", 2, at(table.unpack(steps)))
            weapon(ally, 100, 1)
            resist(foe)
            local inside = distance <= radius
            local auras = traits.auras(ally)
            same(auras.leadership .. "/" .. auras.formation .. "/" .. auras.fortune,
                inside and (bonus .. "/" .. bonus .. "/" .. bonus) or "0/0/0",
                "Grand Rally rank " .. rank .. " auras at distance " .. distance)
            same(forecast(ally, foe).a_dmg, inside and 100 + bonus or 100,
                "Grand Rally rank " .. rank .. " forecast at distance " .. distance)
            same(overlay.radii(general), radius, "Grand Rally rank " .. rank .. " overlay radius")
            clear()
        end
    end
end

return function()
    local gold = { wesnoth.sides[1].gold, wesnoth.sides[2].gold }
    fixture.start()
    for _, check in ipairs { check_full_profile, check_parry, check_duelist_profile, check_pyromancer, check_shieldbearer,
        check_percentages, check_archer, check_sweep_and_harvest, check_javelineer, check_intercept, check_cold_snap,
        check_guiding_light, check_item_control, check_rider, check_general, check_suppression, check_blessed_march,
        check_migration, check_duplicates, check_hold_ground_and_command, check_grand_rally_radius } do
        local ok, err = xpcall(check, debug and debug.traceback or function(e) return e end)
        if not ok then wesnoth.log("error", tostring(err)); clear() end
    end
    fixture.finish()
    for side, amount in ipairs(gold) do wesnoth.sides[side].gold = amount end
    assert(traits.SUPPRESSION_RADIUS == 2)
    wesnoth.log("warn", "Crownstone combat rules passed")
end
