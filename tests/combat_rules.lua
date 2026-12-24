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
    local unit = spawn(name, side, hex, ranks, kind)
    resist(unit)
    hp(unit, 1000)
    force(unit, hits ~= false)
    return unit
end

local function creep(hex, side) return fighter(CREEP, side or 8, hex, nil, false, "creep") end

-- Enemy heroes and creeps within range of a tower.
local function towers_share_count(tower)
    local count = 0
    for _, unit in ipairs(units.find_on_map { tag.filter_location { x = tower.x, y = tower.y, radius = 3 } }) do
        if (unit.variables.cp_hero or unit.variables.cp_lane) and wesnoth.sides.is_enemy(unit.side, tower.side) then
            count = count + 1
        end
    end
    return count
end
local function lost(unit) return 1000 - unit.hitpoints end

-- A lane creep of the tower's team 2 hexes south of a tower at at("s"). Heroes
-- deal 25% damage to a guarded tower.
local function guard(tower) return creep(at("s", "s", "s"), tower.side) end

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
    same(hero.attacks[1].number .. "x" .. hero.attacks[1].damage, "5x7", "A second Twinfang must stack")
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
    local flat = { "Gg", "Re", "Rr", "Rrc", "Urb", "Gg^Efm", "Rr^Es", "Gg^Qhh" }
    -- Pure terrain, then mixed hexes: the flat part does not raise the defense.
    local rough = { "Mm", "Hh", "Ss", "Ww", "Uu", "Aa", "Ds", "Ch", "Tb", "Wwr",
        "Gg^Fds", "Gg^Fp", "Gg^Fet", "Rb^Fdw", "Gg^Qhhf", "Hh^Fp", "Gg^Vh", "Gg^Tf", "Rr^Dr", "Wwf", "Ww^Bw|", "Uh" }
    local function check(hero, rank, label)
        for _, code in ipairs(flat) do
            same(hero:defense_on(code), rank == 0 and 40 or 30 + 10 * rank, label .. " defense on " .. code)
        end
        for _, code in ipairs(rough) do
            same(hero:defense_on(code), 30 + 10 * rank, label .. " defense on " .. code)
        end
        -- Every hex of the loaded map: only the flat movement type gives 40%.
        for _, loc in ipairs(wesnoth.map.find {}) do
            local code = wesnoth.current.map[loc]
            if hero:movement_on(code) <= 20 then
                local defense = hero:defense_on(code)
                assert(defense == 30 + 10 * rank or rank == 0 and defense == 40 and not code:match("%^F")
                    and code:match("^[GRU]"), label .. " defense on map hex " .. code .. " is " .. defense)
            end
        end
        assert(hero:movement_on("Qxua") > 20, label .. " can enter impassable terrain")
        same(hero:movement_on("Gg^Fds") .. "/" .. hero:movement_on("Mm") .. "/" .. hero:movement_on("Ww"), "2/3/3",
            label .. " movement costs")
    end
    for rank = 0, 4 do
        local hero = spawn("Duelist", 1, at())
        if rank > 0 then buy(hero, "evasion", rank) end
        check(hero, rank, "Duelist rank " .. rank)
        clear()
    end
    -- The native forecast: a 70% hit chance on forest on grass.
    local hex, foe = at(), spawn("Vanguard", 2, at("s"))
    local duelist, code = spawn("Duelist", 1, hex), wesnoth.current.map[hex]
    wesnoth.current.map[hex] = "Gg^Fds"
    local chance = forecast(foe, duelist).a_cth
    wesnoth.current.map[hex] = code
    same(chance, 70, "Hit chance against a Duelist in a forest on grass")
    clear()
    -- A save from before the cap stores the old values in the unit.
    local gameplay_rules = wml.variables.cp_rules
    for _, rank in ipairs { 0, 2 } do
        local source = spawn("Duelist", 1, at())
        if rank > 0 then buy(source, "evasion", rank) end
        source.variables.cp_hero_rank = rank -- buy() adds levels without their skills.
        local cfg = source.__cfg
        local defense = wml.get_child(cfg, "defense")
        for name, value in pairs(defense) do
            if type(value) == "number" then defense[name] = math.abs(value) end
        end
        cfg.id, cfg.underlying_id = nil, nil
        clear()
        local saved = units.create(cfg)
        saved:to_map(hex.x, hex.y)
        if rank == 0 then same(saved:defense_on("Gg^Fds"), 40, "The old save fixture has the new defense") end
        saved.variables.cp_rules, wml.variables.cp_rules = 7, 7
        wesnoth.game_events.fire("preload")
        check(units.get(hex.x, hex.y), rank, "Loaded Duelist rank " .. rank)
        same(wml.variables.cp_rules, gameplay_rules, "The save was not marked as migrated")
        units.get(hex.x, hex.y):erase()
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
    same(forecast(hero, target).a_dmg, 10, "Searing Heat changed the forecast of the combat that applies it")
    local result
    with_roll(1, function() result = attack(hero, target) end)
    same(list(result.attacker), "10,10,10", "Searing Heat must apply after the combat")
    same(lost(target), 60, "Critical damage")
    same(lost(flank), 30, "Fireburst damages the flank for full damage, without critical damage")
    same(target.variables.cp_searing_heat, 20, "Searing Heat mark")
    same(flank.variables.cp_searing_heat, nil, "Fireburst applied Searing Heat")
    same(target.variables.cp_burn_damage, 6, "Ember Brand base from a 10 damage hit at rank 4")
    same(flank.variables.cp_burn_damage, 6, "Ember Brand base from a Fireburst hit of 10")
    for _, kind in ipairs { "fire", "cold", "arcane" } do
        same(target:resistance_against(kind, false), -20, "Searing Heat for allied " .. kind)
        same(target:resistance_against(kind, true), -20, "Searing Heat on retaliation for " .. kind)
    end
    same(target:resistance_against("blade", false), 0, "Searing Heat lowered physical resistance")
    -- Each tick uses the fire resistance at tick time: 6 at -20% is 7.
    -- Spellguard Cloak on the Fireburst flank reduces its ticks too.
    equip(flank, "spellguard-cloak")
    local cloak = flank:resistance_against("fire", false)
    assert(cloak > 0, "Spellguard Cloak gave no fire resistance")
    local tick = math.max(1, math.floor(6 * (100 - cloak) / 100 + 0.5))
    same(combat.brand_tick(flank), tick, "Ember Brand tick with Spellguard Cloak")
    local before, flank_before = target.hitpoints, flank.hitpoints
    same(combat.brand_tick(target), 7, "Ember Brand tick with Searing Heat")
    combat.burn_turn(2)
    same(before - target.hitpoints, 7, "First Ember Brand tick")
    same(flank_before - flank.hitpoints, tick, "Fireburst Ember Brand tick with Spellguard Cloak")
    -- A later resistance change applies to the next tick. Weapon changes do not.
    object(target, "cp_test_late", { tag.effect { apply_to = "resistance", replace = true,
        tag.resistance { blade = 100, pierce = 100, impact = 100, fire = 50, cold = 100, arcane = 100 } } })
    hero.attacks[1].damage = 50
    local fire = target:resistance_against("fire", false)
    same(fire, 30, "Late fire resistance with Searing Heat")
    same(combat.brand_tick(target), 4, "Ember Brand tick after a fire resistance change") -- 6 * 0.7 = 4.2.
    combat.burn_turn(2)
    same(before - target.hitpoints, 11, "Second Ember Brand tick")
    combat.burn_turn(2)
    same(before - target.hitpoints, 11, "Ember Brand lasted too long")
    clear()

    -- Searing Heat applies again right after it ends or after a cleanse.
    hero = fighter("Pyromancer", 1, at(), { searing_heat = 4 })
    target = fighter("Archer", 2, at("s"), nil, false)
    weapon(hero, 10, 1)
    same(list(attack(hero, target).attacker), "10", "Searing Heat applied during its own combat")
    same(list(attack(hero, target).attacker), "12", "Searing Heat did not apply after the combat")
    control.end_turn(2)
    same(target.variables.cp_searing_heat, nil, "Searing Heat did not expire after the target's turn")
    same(list(attack(hero, target).attacker), "10", "Expired Searing Heat still applied")
    same(target.variables.cp_searing_heat, 20, "Searing Heat did not apply again after it ended")
    control.cleanse_heat(target)
    same(list(attack(hero, target).attacker), "10", "A cleanse did not remove Searing Heat")
    same(target.variables.cp_searing_heat, 20, "Searing Heat did not apply again after a cleanse")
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
    local function harvest(target_is_creep, defending, second)
        hero = fighter("Rider", defending and 2 or 1, at())
        weapon(hero, 10, 1)
        equip(hero, "harvest-bow", second or "slayer-bow")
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
    same(harvest(true, false, "harvest-bow"), "14,7,0,0", "Two Harvest Bows must cleave once")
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
    same(wesnoth.sides[1].gold - gold, 4, "Cold Snap kill gold")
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
    local function run(name, item, offense)
        local hero = fighter(name, offense and 1 or 2, at())
        equip(hero, item)
        local foe_type = name == "Vanguard" and "Duelist" or "Archer"
        local foe = fighter(foe_type, offense and 2 or 1, at("s"), nil, false)
        if offense then attack(hero, foe) else attack(foe, hero) end
        return foe, hero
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
    -- Slow and Pin apply again right after they end or after a cleanse.
    for _, case in ipairs { { "frostbite-staff", "slow " }, { "snare-staff", "pin " } } do
        local foe, hero = run("Pyromancer", case[1], true)
        control.end_turn(2)
        same(foe.variables.cp_shop_slow_turn or foe.variables.cp_shop_pin_turn, nil, case[1] .. " did not end")
        attack(hero, foe)
        local again = (foe.variables.cp_shop_slow_turn and "slow " or "") .. (foe.variables.cp_shop_pin_turn and "pin " or "")
        same(again, case[2], case[1] .. " did not apply again after it ended")
        control.cleanse(foe)
        attack(hero, foe)
        same(state(foe), case[2], case[1] .. " did not apply again after a cleanse")
    end

    local foe = run("Pyromancer", "snare-staff", true)
    foe.moves, foe.attacks_left = foe.max_moves, 1
    control.refresh(2)
    same(foe.moves, 1, "Pinned movement")
    control.end_turn(2)
    same(foe.variables.cp_shop_pin_turn, nil, "Pin did not end")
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

    -- Shield Lock and Reserve Orders add up. Damage drains Reserve Orders
    -- first, and each pool expires on its own. Side 7 is allied with side 1.
    local function pools(unit)
        return (unit.variables.cp_reserve_hp or 0) .. "+" .. (unit.variables.cp_shield_lock_hp or 0)
            .. "=" .. (unit.variables.cp_temporary_hp or 0) .. " " .. unit.hitpoints .. "/" .. unit.max_hitpoints
    end
    for _, case in ipairs { { expire = 7, left = "7+0=7 107/107" }, { expire = 1, left = "0+8=8 108/108" } } do
        general = spawn("General", 1, at(), { reserve_orders = 4 })
        hp(general, 100)
        local tank = spawn("Shieldbearer", 7, at("n"), { shield_lock = 4 })
        hp(tank, 100)
        support.start(1)
        same(support.shield_lock(tank), 8, "Shield Lock beside Reserve Orders")
        same(pools(tank), "12+8=20 120/120", "Shield Lock and Reserve Orders add up")
        tank.hitpoints = 115 -- 5 damage.
        support.spend(tank, 5)
        same(pools(tank), "7+8=15 115/115", "Damage did not drain Reserve Orders first")
        support.expire(case.expire)
        same(pools(tank), case.left, "Expiry of side " .. case.expire .. " changed the other pool")
        clear()
    end
    general = spawn("General", 1, at(), { reserve_orders = 4 })
    hp(general, 100)
    local tank = spawn("Shieldbearer", 7, at("n"), { shield_lock = 4 })
    hp(tank, 100)
    support.start(1)
    support.shield_lock(tank)
    tank.hitpoints = 105 -- 15 damage: 12 from Reserve Orders, 3 from Shield Lock.
    support.spend(tank, 15)
    same(pools(tank), "0+5=5 105/105", "Damage did not overflow from Reserve Orders into Shield Lock")
    same(support.ordinary_max(tank), 100, "Spent temporary HP changed ordinary HP")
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

-- Every copy adds its stats, except boot movement, vampirism and named effects.
local function check_duplicates()
    local shop_effects = wesnoth.require(root .. "shop_effects.lua")
    local function stats(unit)
        return { damage = unit.attacks[1].damage, hp = unit.max_hitpoints, vision = unit.vision,
            blade = unit:resistance_against("blade", false), fire = unit:resistance_against("fire", false),
            creep = shop_effects.creep_damage(unit), regen = shop_effects.recovery(unit), moves = unit.max_moves, strikes = unit.attacks[1].number }
    end
    local function delta(name, ids, expected)
        local unit = spawn(name, 1, at())
        equip(unit)
        local base = stats(unit)
        equip(unit, table.unpack(ids))
        local after, text = stats(unit), {}
        for _, key in ipairs { "damage", "hp", "vision", "blade", "fire", "creep", "regen", "moves", "strikes" } do
            local change = plain(after[key] - base[key])
            if change ~= 0 then text[#text + 1] = key .. "=" .. tostring(change) end
        end
        same(table.concat(text, ","), expected, "Duplicate " .. ids[1])
        clear()
    end
    delta("Vanguard", { "blade", "blade" }, "damage=4")
    delta("Pyromancer", { "oak-staff", "oak-staff" }, "damage=4")
    delta("Archer", { "hunters-bow", "hunters-bow" }, "vision=2,creep=4")
    delta("Vanguard", { "wooden-shield", "wooden-shield" }, "hp=6,blade=20")
    delta("Vanguard", { "bastion-shield", "bastion-shield" }, "hp=14,blade=40,regen=4")
    delta("Vanguard", { "cloak", "cloak" }, "hp=4,fire=12,regen=2")
    delta("Vanguard", { "padded-vest", "padded-vest" }, "hp=4,blade=12,regen=2")
    delta("Vanguard", { "aegis-orb", "aegis-orb" }, "blade=10,fire=10")
    delta("Vanguard", { "scouts-lens", "scouts-lens" }, "vision=2")
    delta("Vanguard", { "field-dressing", "field-dressing", "field-dressing" }, "regen=3")
    delta("Vanguard", { "fleetstep-boots", "fleetstep-boots" }, "vision=4,moves=2")
    delta("Vanguard", { "stormfang-blade", "stormfang-blade" }, "damage=6,hp=12,strikes=2")

    local unit = spawn("Vanguard", 1, at())
    equip(unit, "stormfang-blade", "stormfang-blade")
    same(combat.critical_chance(unit, "pierce"), 50, "Duplicate Stormfang Blade critical chance")
    equip(unit, "siphon-vial", "crimson-blade", "crimson-blade")
    same(shop_effects.vampirism(unit, "pierce"), 25, "Duplicate vampirism must use the highest value")
    equip(unit, "bounty-bow", "bounty-bow")
    same(shop_effects.creep_gold(unit), 2, "Duplicate Bounty Bow gold")
    equip(unit, "harvest-bow", "harvest-bow")
    same(shop_effects.harvest_cleave(unit), 50, "Duplicate Harvest Cleave")
    equip(unit, "menders-staff", "menders-staff")
    local heal, cleanse = shop_effects.ally_healing(unit)
    same(heal .. tostring(cleanse), "8true", "Duplicate Mender's Staff healing")
    -- A named effect gives one weapon special.
    for item, id in pairs { ["breaker-blade"] = "cp_shop_daze", ["harvest-bow"] = "cp_shop_harvest" } do
        equip(unit, item, item)
        local count = 0
        for _, special in ipairs(unit.attacks[1].specials) do
            if special[2].id == id then count = count + 1 end
        end
        same(count, 1, "Duplicate " .. item .. " specials")
    end
    clear()

    -- The forecast uses both copies: strikes and damage of the swords, then resistance of the shields.
    -- 11 damage is 9 at 20% resistance and 7 at 40%.
    local hero, foe = spawn("Duelist", 1, at()), spawn("Vanguard", 2, at("n"))
    equip(foe)
    equip(hero, "stormfang-blade", "stormfang-blade")
    local bare = forecast(hero, foe)
    equip(foe, "wooden-shield", "wooden-shield")
    same(plain(bare.a_blows) .. "x" .. plain(bare.a_dmg) .. "/" .. plain(forecast(hero, foe).a_dmg), "5x9/7",
        "Forecast with duplicate items")
    clear()

    -- A save from before this rule has the stats of one shield.
    local rules, saved = wml.variables.cp_rules, spawn("Vanguard", 1, at())
    equip(saved)
    local hp_before, blade_before = saved.max_hitpoints, saved:resistance_against("blade", false)
    equip(saved, "wooden-shield")
    saved.variables.cp_shop_inventory = { slot1 = "cp254-wooden-shield", slot2 = "cp254-wooden-shield" }
    saved.variables.cp_rules, wml.variables.cp_rules = 8, 8
    wesnoth.game_events.fire("preload")
    same(saved.max_hitpoints - hp_before .. "/" .. plain(saved:resistance_against("blade", false) - blade_before), "6/20",
        "An older save did not get the stats of both shields")
    same(wml.variables.cp_rules, rules, "The older save was not marked as migrated")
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
-- Heroes deal 25% of their weapon damage to a guarded tower and creeps to every
-- tower, rounded down per strike. Barracks and the Crownstone take full damage. Critical hits and
-- vampirism do not work against any structure.
local function has_structure_special(unit)
    for special in wml.child_range(unit.attacks[1].specials, "damage") do
        if special.id == "cp_structure_damage" then return true end
    end
    return false
end

local function check_structure_damage()
    for _, case in ipairs {
        { "CP_Outer_Tower", 10, 2 }, { "CP_Inner_Tower", 11, 2 }, { "CP_Base_Tower", 7, 1 },
        { "CP_Barracks_Gate", 9, 2 }, { "CP_Barracks", 12, 12 }, { "CP_Crownstone", 3, 3 },
    } do
        local structure_type, damage, expected = table.unpack(case)
        local structure = spawn(structure_type, 7, at("s"), nil, "neutral")
        resist(structure)
        guard(structure)
        -- A physical hero, a magical hero and a creep.
        for _, attacker in ipairs { fighter("Duelist", 2, at()), fighter("Pyromancer", 2, at("ne")),
            fighter(CREEP, 8, at("n", "n"), nil, true, "creep") } do
            weapon(attacker, damage, 2)
            local _, _, strike = wesnoth.simulate_combat(attacker, 1, structure)
            same(strike.damage, expected, string.format("%s damage %d against %s", attacker.type, damage, structure_type))
        end
        clear()
    end
    -- Item damage comes first, then the quarter: (10 + 2) * 0.25 = 3, not 10 * 0.25 + 2.
    local hero = fighter("Duelist", 2, at())
    local tower = spawn("CP_Outer_Tower", 7, at("s"), nil, "neutral")
    resist(tower)
    hp(tower, 1000)
    guard(tower)
    weapon(hero, 10, 2)
    equip(hero, "blade")
    local _, _, strike = wesnoth.simulate_combat(hero, 1, tower)
    same(strike.damage, 3, "Item damage must apply before the quarter")
    -- The forecast and the real strikes agree.
    local log = attack(hero, tower)
    same(list(log.attacker), "3,3", "Real strikes against a tower differ from the forecast")
    same(lost(tower), 6, "Tower HP loss differs from the strikes")
    assert(tower.variables.cp_took_damage, "A strike with damage did not stop the tower recovery")
    clear()
    -- A quarter of 3 still deals the minimum 1 damage per strike and stops tower recovery.
    hero = fighter("Duelist", 2, at())
    tower = spawn("CP_Base_Tower", 7, at("s"), nil, "neutral")
    resist(tower)
    hp(tower, 1000)
    guard(tower)
    weapon(hero, 3, 2)
    _, _, strike = wesnoth.simulate_combat(hero, 1, tower)
    same(strike.damage, 1, "A quarter of 3 must forecast at least 1 damage")
    log = attack(hero, tower)
    same(list(log.attacker) .. "/" .. lost(tower), "1,1/2", "A quarter of 3 must deal at least 1 per strike")
    assert(tower.variables.cp_took_damage, "A minimum-damage strike did not mark the tower as damaged")
    clear()
    -- Barracks and the Crownstone take the full weapon damage in real strikes too.
    for _, structure_type in ipairs { "CP_Barracks", "CP_Crownstone" } do
        hero = fighter("Duelist", 2, at())
        local structure = spawn(structure_type, 7, at("s"), nil, "neutral")
        resist(structure)
        hp(structure, 1000)
        weapon(hero, 7, 2)
        log = attack(hero, structure)
        same(list(log.attacker) .. "/" .. lost(structure), "7,7/14", "Full damage against " .. structure_type)
        clear()
    end
    hero = fighter("Duelist", 2, at())
    local crownstone = spawn("CP_Crownstone", 7, at("s"), nil, "neutral")
    resist(crownstone)
    hp(crownstone, 1000)
    -- A protected structure takes no damage.
    crownstone.status.invulnerable = true
    weapon(hero, 20, 2)
    attack(hero, crownstone)
    same(lost(crownstone), 0, "A protected structure took damage")
    clear()
    -- A hero with a critical chance and vampirism, on a roll that is a critical hit.
    hero = fighter("Duelist", 2, at())
    tower = spawn("CP_Outer_Tower", 7, at("s"), nil, "neutral")
    resist(tower)
    hp(tower, 1000)
    guard(tower)
    weapon(hero, 20, 2)
    equip(hero, "keen-fang", "siphon-vial")
    hero.hitpoints = 500
    with_roll(1, function() attack(hero, tower) end)
    same(1000 - tower.hitpoints, 10, "A critical hit applied against a structure")
    same(hero.hitpoints, 500, "Vampirism healed from a structure")
    -- Barracks and the Crownstone take full damage, but still no critical hit or vampirism.
    for _, structure_type in ipairs { "CP_Barracks", "CP_Crownstone" } do
        local hero2 = fighter("Duelist", 2, at("n"))
        local structure = spawn(structure_type, 7, at("n", "n"), nil, "neutral")
        resist(structure)
        hp(structure, 1000)
        weapon(hero2, 20, 2)
        equip(hero2, "keen-fang", "siphon-vial")
        hero2.hitpoints = 500
        with_roll(1, function() attack(hero2, structure) end)
        same(1000 - structure.hitpoints, 40, "A critical hit applied against " .. structure_type)
        same(hero2.hitpoints, 500, "Vampirism healed from " .. structure_type)
        hero2:erase()
        structure:erase()
    end
    -- The same on a lethal hit.
    tower.hitpoints = 5
    with_roll(1, function() attack(hero, tower) end)
    assert(not tower.valid, "The lethal hit did not destroy the tower")
    same(hero.hitpoints, 500, "Vampirism healed from a lethal hit on a structure")
    clear()
    -- The same roll is a critical hit against a creep, and vampirism heals.
    hero = fighter("Duelist", 2, at())
    local target = creep(at("s"), 7)
    weapon(hero, 20, 2)
    equip(hero, "keen-fang", "siphon-vial")
    hero.hitpoints = 500
    with_roll(1, function() attack(hero, target) end)
    same(lost(target), 80, "The control roll was not a critical hit against a creep")
    same(hero.hitpoints, 506, "Vampirism did not heal against a creep")
    clear()
    -- Critical Strike skill ranks with no items: 10% per rank, and 50% at rank 5
    -- (Killing Frenzy). Count the critical rolls: a structure gets none, so it
    -- also shows no critical hit.
    local function crit_rolls(value, action)
        local random, count = mathx.random, 0
        mathx.random = function(low, high)
            if low == 100 and not high then count = count + 1; return value end
            return random(low, high)
        end
        local ok, err = pcall(action)
        mathx.random = random
        assert(ok, err)
        return count
    end
    for rank = 1, 5 do
        local label = "Critical Strike rank " .. rank
        hero = fighter("Duelist", 2, at(), { critical_strike = rank })
        weapon(hero, 20, 2)
        same(combat.critical_chance(hero, "blade"), 10 * rank, label .. " chance")
        tower = spawn("CP_Outer_Tower", 7, at("s"), nil, "neutral")
        resist(tower)
        hp(tower, 1000)
        guard(tower)
        local rolls = crit_rolls(1, function() attack(hero, tower) end)
        same(lost(tower) .. "/" .. rolls, "10/0", label .. " against a tower: HP loss/critical rolls")
        tower.hitpoints = 5
        rolls = crit_rolls(1, function() attack(hero, tower) end)
        assert(not tower.valid, label .. ": the lethal hit did not destroy the tower")
        same(rolls, 0, label .. " rolled a critical hit on a lethal hit against a tower")
        -- The same rolls are critical hits against a creep and a hero.
        target = creep(at("n"), 7)
        rolls = crit_rolls(1, function() attack(hero, target) end)
        same(lost(target) .. "/" .. rolls, "80/2", label .. " against a creep: HP loss/critical rolls")
        local foe = fighter("Vanguard", 1, at("se"), nil, false)
        rolls = crit_rolls(1, function() attack(hero, foe) end)
        same(lost(foe) .. "/" .. rolls, "80/2", label .. " against a hero: HP loss/critical rolls")
        clear()
    end
    -- Killing Frenzy edge: a roll of 50 is critical against a creep, 51 is not.
    for _, case in ipairs { { 50, 80 }, { 51, 40 } } do
        hero = fighter("Duelist", 2, at(), { critical_strike = 5 })
        weapon(hero, 20, 2)
        target = creep(at("n"), 7)
        crit_rolls(case[1], function() attack(hero, target) end)
        same(lost(target), case[2], "Killing Frenzy roll " .. case[1] .. " against a creep")
        clear()
    end
    -- A save from before this rule gets the special when it loads.
    local gameplay_rules = wml.variables.cp_rules
    hero = spawn("Duelist", 2, at())
    local lane = spawn(CREEP, 8, at("s"), nil, "creep")
    for _, unit in ipairs { hero, lane } do
        unit:remove_modifications { id = "cp_combat_auras" }
        unit:add_modification("object", { id = "cp_combat_auras" })
        assert(not has_structure_special(unit), "The old save fixture kept the special")
    end
    hero.variables.cp_rules, wml.variables.cp_rules = 2, 2
    wesnoth.game_events.fire("preload")
    assert(has_structure_special(hero) and has_structure_special(lane), "A loaded save did not get the structure special")
    same(wml.variables.cp_rules, gameplay_rules, "The save was not marked as migrated")
    clear()
end

-- Hero weapons deal 25% damage to a tower while a hero or lane creep of its team
-- is on the map within 3 hexes of it, and full damage otherwise. Creeps always
-- deal 25%. Enemies, structures, camp creeps and fallen heroes do not guard.
local function check_tower_exposure()
    local tower, hero, lane
    local function setup()
        hero = fighter("Duelist", 2, at())
        weapon(hero, 8, 3)
        lane = fighter(CREEP, 8, at("s", "se"), nil, true, "creep")
        weapon(lane, 8, 3)
        tower = spawn("CP_Outer_Tower", 7, at("s"), nil, "neutral")
        resist(tower)
        hp(tower, 1000)
    end
    local function strikes(label, hero_damage, creep_damage)
        local _, _, strike = wesnoth.simulate_combat(hero, 1, tower)
        same(strike.damage, hero_damage, label .. ": hero forecast")
        _, _, strike = wesnoth.simulate_combat(lane, 1, tower)
        same(strike.damage, creep_damage, label .. ": creep forecast")
    end
    local function live(label, hero_damage)
        local before = lost(tower)
        local log = attack(hero, tower)
        same(list(log.attacker) .. "/" .. (lost(tower) - before),
            string.format("%d,%d,%d/%d", hero_damage, hero_damage, hero_damage, 3 * hero_damage), label .. ": hero strikes")
        hero.attacks_left = 1
    end
    -- A tower with no defender: hero 8, creep 2.
    setup()
    strikes("Exposed", 8, 2)
    live("Exposed", 8)
    local log = attack(lane, tower)
    same(list(log.attacker), "2,2,2", "Exposed: creep strikes")
    -- An allied lane creep at distance 3 guards the tower, also with no moves or attacks left.
    local defender = creep(at("s", "s", "s", "s"), 7)
    defender.moves, defender.attacks_left = 0, 0
    strikes("Guarded by a lane creep at distance 3", 2, 2)
    live("Guarded by a lane creep", 2)
    -- The last defender dies: the tower is exposed again.
    defender:erase()
    strikes("Defender died", 8, 2)
    -- An allied hero from a player side guards the tower.
    defender = spawn("Vanguard", 1, at("s", "s", "s"))
    strikes("Guarded by an allied hero", 2, 2)
    -- The defender moves out to distance 4.
    defender:to_map(at("s", "s", "s", "s", "s").x, at("s", "s", "s", "s", "s").y)
    strikes("Defender at distance 4", 8, 2)
    defender:erase()
    -- These units do not guard the tower.
    local others = {
        spawn("Vanguard", 2, at("sw")), creep(at("se"), 8),
        spawn("CP_Inner_Tower", 7, at("s", "s", "s"), nil, "neutral"),
    }
    local camp = creep(at("s", "sw"), 7)
    camp.variables.cp_camp = "test_camp"
    others[#others + 1] = camp
    strikes("Enemies, towers and camp creeps", 8, 2)
    -- The usual modifiers apply to full damage: item damage, then Slow.
    equip(hero, "blade")
    strikes("Exposed with a blade", 10, 2)
    hero.status.slowed = true
    strikes("Exposed with a blade and Slow", 5, 2)
    hero.status.slowed = false
    -- A fallen hero is off the map. Its recall-list copy does not guard.
    local fallen = spawn("Vanguard", 7, at("s", "s", "s", "s"))
    fallen:to_recall()
    strikes("Fallen hero", 10, 2)
    fallen:erase()
    clear()
    -- Barracks and the Crownstone take full damage from heroes and creeps, guarded or not.
    for _, structure_type in ipairs { "CP_Barracks", "CP_Crownstone" } do
        setup()
        tower:erase()
        tower = spawn(structure_type, 7, at("s"), nil, "neutral")
        resist(tower)
        strikes(structure_type .. " unguarded", 8, 8)
        guard(tower)
        strikes(structure_type .. " guarded", 8, 8)
        clear()
    end
    -- The tower specials are hidden: no name or description, also after a save
    -- with the old named specials loads.
    local function named(unit)
        for _, attack in ipairs(unit.attacks) do
            for special in wml.child_range(attack.specials, "damage") do
                local id = tostring(special.id)
                if (id == "cp_structure_damage" or id == "cp_tower_exposed")
                    and (special.name or special.name_inactive or special.description) then
                    return id
                end
            end
        end
    end
    local gameplay_rules = wml.variables.cp_rules
    setup()
    for _, unit in ipairs { hero, lane } do
        same(named(unit), nil, unit.type .. " has a named tower special")
    end
    hero:remove_modifications { id = "cp_combat_auras" }
    hero:add_modification("object", { id = "cp_combat_auras", tag.effect { apply_to = "attack", tag.set_specials {
        mode = "append", tag.damage { id = "cp_structure_damage", name = "Guarded (25%)", add = 0 } } } })
    same(named(hero), "cp_structure_damage", "The old save fixture has no named special")
    hero.variables.cp_rules, wml.variables.cp_rules = 6, 6
    wesnoth.game_events.fire("preload")
    same(named(hero), nil, "A loaded save kept a named tower special")
    strikes("Exposed after the save loads", 8, 2)
    same(wml.variables.cp_rules, gameplay_rules, "The save was not marked as migrated")
    clear()
end

-- Towers and lane creeps explain their damage rules in the ability list. Other
-- units get no such entry, and weapons show no damage-reduction special.
local function check_damage_notes()
    local function abilities(type_id)
        local unit_type = wesnoth.unit_types[type_id]
        assert(unit_type, "Unknown unit type " .. type_id)
        local set = {}
        for _, id in ipairs(unit_type.abilities) do set[id] = true end
        return set
    end
    local creeps = {}
    for _, team in ipairs { "SW", "NE" } do
        for tier = 0, 2 do
            creeps[#creeps + 1] = string.format("CP_%s_Creep_%d", team, tier)
            creeps[#creeps + 1] = string.format("CP_%s_Ranged_%d", team, tier)
        end
    end
    local towers_list = { "CP_Outer_Tower", "CP_Inner_Tower", "CP_Barracks_Gate", "CP_Base_Tower" }
    for _, id in ipairs(towers_list) do
        local set = abilities(id)
        assert(set.cp_tower_guard and set.cp_tower_aura and set.cp_structure_recovery, id .. " abilities")
        assert(not set.cp_creep_glancing, id .. " has the creep entry")
    end
    for _, id in ipairs(creeps) do
        local set, count = abilities(id), 0
        for _ in pairs(set) do count = count + 1 end
        -- Only this entry: the stock abilities of the undead creeps stay removed.
        assert(set.cp_creep_glancing and count == 1, id .. " abilities")
    end
    local others = { "CP_Barracks", "CP_Crownstone", "CP_Fountain", "CP_Camp_Goblin", "CP_Camp_Bat",
        "CP_Camp_Wolf", "CP_Camp_Gryphon" }
    for _, unit_type in pairs(wesnoth.unit_types) do
        if tostring(unit_type.id):match("^CP_Hero_") then others[#others + 1] = unit_type.id end
    end
    for _, id in ipairs(others) do
        local set = abilities(id)
        assert(not set.cp_tower_guard and not set.cp_creep_glancing, id .. " has a damage entry")
    end
    -- Live units on both teams, and no named damage special on their weapons.
    for side, team in ipairs { "SW", "NE" } do
        local tower = spawn("CP_Outer_Tower", 6 + side, at("s"), nil, "neutral")
        assert(tower:matches { ability = "cp_tower_guard" }, team .. " tower lacks the entry")
        for i, id in ipairs { string.format("CP_%s_Creep_2", team), string.format("CP_%s_Ranged_2", team) } do
            local unit = creep(at(i == 1 and "n" or "ne"), 6 + side)
            unit:transform(id)
            assert(unit:matches { ability = "cp_creep_glancing" }, id .. " lacks the entry")
            for _, attack in ipairs(unit.attacks) do
                for _, special in ipairs(attack.specials) do
                    same(special[2].name, nil, id .. " shows a weapon special")
                end
            end
        end
        clear()
    end
end

-- The quarter rounds down before time of day and Slow. The engine then rounds
-- time of day and Slow to the nearest value, with ties toward the base damage.
local function check_structure_order()
    local area = "cp_test_structure_tod"
    local function light(bonus)
        wesnoth.wml_actions.remove_time_area { id = area }
        if bonus then
            local hex = at()
            wesnoth.wml_actions.time_area { id = area, x = hex.x, y = hex.y, radius = 3,
                tag.time { id = "cp_test_tod", name = "test", lawful_bonus = bonus } }
        end
    end
    local function run(name, bonus, slowed, damage, expected, control)
        light(bonus)
        local label = string.format("%s damage %d, bonus %d, slowed %s", name, damage, bonus, tostring(slowed))
        local hero = fighter(name, 2, at())
        weapon(hero, damage, 2)
        hero.status.slowed = slowed
        -- Time of day and Slow apply to this fixture: a creep takes the full value.
        local target = creep(at("n"), 7)
        local _, _, strike = wesnoth.simulate_combat(hero, 1, target)
        same(strike.damage, control, label .. " against a creep")
        target:erase()
        local tower = spawn("CP_Outer_Tower", 7, at("s"), nil, "neutral")
        resist(tower)
        hp(tower, 1000)
        guard(tower)
        _, _, strike = wesnoth.simulate_combat(hero, 1, tower)
        same(strike.damage, expected, label .. " forecast against a tower")
        local log = attack(hero, tower)
        same(list(log.attacker) .. "/" .. lost(tower), expected .. "," .. expected .. "/" .. 2 * expected,
            label .. " real strikes against a tower")
        clear()
    end
    local ok, err = pcall(function()
        -- Lawful at +25%: 10 -> 2 -> 2.5 -> 2. Scaling first would give 12 -> 3.
        run("Lightkeeper", 25, false, 10, 2, 12)
        -- A quarter of 3 clamps to 1 before +25%: 1 -> 1.25 -> 1.
        run("Lightkeeper", 25, false, 3, 1, 4)
        -- Lawful at -25%: 20 -> 5 -> 3.75 -> 4. Scaling first would give 15 -> 3.
        run("Lightkeeper", -25, false, 20, 4, 15)
        -- Chaotic at night (+25%) and at day (-25%).
        run("Frostcaller", -25, false, 10, 2, 12)
        run("Frostcaller", 25, false, 20, 4, 15)
        -- Slow: 12 -> 3 -> 1.5 -> 2. Halving first would give 6 -> 1.
        run("Duelist", 0, true, 12, 2, 6)
        run("Duelist", 0, true, 10, 1, 5)
        run("Duelist", 0, true, 3, 1, 2)
    end)
    light(nil)
    clear()
    assert(ok, err)
end

-- The HP warning shows the share of the split, with the units that the viewer can see.
local function check_tower_warning()
    local interface = wesnoth.interface
    local displayed, viewing = interface.get_displayed_unit, interface.get_viewing_side
    local shown, viewer, full
    interface.get_displayed_unit = function() return shown end
    interface.get_viewing_side = function() return viewer, full end
    local function warning(unit, side, all)
        shown, viewer, full = unit, side, all
        local tips = {}
        for element in wml.child_range(interface.game_display.unit_status(), "element") do
            tips[#tips + 1] = tostring(element.tooltip)
        end
        return table.concat(tips, "\n")
    end
    local ok, err = pcall(function()
        local tower = spawn("CP_Outer_Tower", 8, at(), nil, "neutral")
        local hero = fighter("Vanguard", 1, at("s"))
        local ally = creep(at("n"), 7)
        local outside = creep(at("s", "s", "s", "s"), 7)
        wesnoth.sides.remove_fog(1, { tower.loc, hero.loc, ally.loc, outside.loc }, true)
        local text = warning(hero, 1, true)
        assert(text:find("Tower aura: -4 HP", 1, true) and text:find("Takes 4 damage", 1, true),
            "Two visible targets must share 8 damage: " .. text)
        text = warning(hero, 1, false)
        assert(text:find("Takes up to 4 damage", 1, true), "A player view must show an upper estimate: " .. text)
        -- An enemy that cannot see the ally counts only the hero. Fog the map for side 2
        -- and its allies, then clear only the hero and tower hexes.
        local function seen(unit) return unit:matches { tag.filter_vision { side = 2, visible = true } } end
        for _, side in ipairs(wesnoth.sides.find {}) do
            if not wesnoth.sides.is_enemy(2, side.side) then side:place_fog({}, true) end
        end
        wesnoth.sides.remove_fog(2, { tower.loc, hero.loc }, true)
        assert(seen(hero) and seen(tower) and not seen(ally), string.format(
            "The fog fixture must hide only the ally from side 2: hero %s, tower %s, ally %s, fogged %s",
            seen(hero), seen(tower), seen(ally), wesnoth.sides.is_fogged(2, ally.loc)))
        text = warning(hero, 2, false)
        assert(text:find("Tower aura: -8 HP", 1, true), "A hidden ally changed the enemy's warning: " .. text)
        wesnoth.sides.remove_fog(2, { ally.loc }, true)
        text = warning(hero, 2, false)
        assert(text:find("Tower aura: -4 HP", 1, true), "A visible ally did not change the enemy's warning: " .. text)
        -- Overlap: the Inner Tower gives the hero 6 of 16, more than 4 of 8.
        local inner = spawn("CP_Inner_Tower", 8, at("s", "s"), nil, "neutral")
        text = warning(hero, 1, true)
        assert(text:find("Tower aura: -6 HP", 1, true), "Overlap must show the largest share: " .. text)
        inner:erase()
        -- Zero share: nine targets for 8 damage. The hero is last and takes nothing.
        units.to_map(hero, at("s", "s", "s").x, at("s", "s", "s").y)
        local crowd = {}
        for _, dir in ipairs { "ne", "se", "s", "sw", "nw" } do crowd[#crowd + 1] = creep(at(dir), 7) end
        crowd[#crowd + 1] = creep(at("n", "n"), 7)
        crowd[#crowd + 1] = creep(at("s", "s"), 7)
        assert(towers_share_count(tower) == 9, "The zero share fixture needs nine targets")
        text = warning(hero, 1, true)
        assert(not text:find("Tower aura", 1, true), "A zero share showed a tower warning: " .. text)
    end)
    interface.get_displayed_unit, interface.get_viewing_side = displayed, viewing
    clear()
    wesnoth.wml_actions.redraw { clear_shroud = true } -- Rebuild the fog that the fixture placed.
    assert(ok, err)
end

-- The hero AI counts the hero once at the candidate hex, with its allies in range.
local function check_tower_ai_risk()
    local hero_ai = wesnoth.require(root .. "hero_ai.lua")
    local tower = spawn("CP_Outer_Tower", 8, at(), nil, "neutral")
    local hero = fighter("Vanguard", 1, at("s"))
    local function risk(...)
        local hex = at(...)
        return hero_ai.test.tower_danger(hero_ai.test.context(1, hero), hex.x, hex.y)
    end
    same(risk("se"), 8, "A hero alone in range takes the whole pulse")
    same(risk("s", "s", "s", "s"), 0, "A hex out of range has no tower risk")
    creep(at("n"), 7)
    same(risk("se"), 4, "An ally in range takes half the pulse")
    same(risk("s"), 4, "The hero's own hex counted the hero twice")
    creep(at("nw"), 7)
    creep(at("ne"), 7)
    same(risk("s", "s", "s"), 2, "Four targets share 8 damage")
    clear()
end

-- Each tower splits its pulse evenly. The closest targets get the remainder,
-- then the lowest x, then the lowest y. Targets out of range get nothing.
local function check_tower_split()
    local towers = wesnoth.require(root .. "towers.lua")
    local center = at()
    local function hex(id, ...)
        local h = at(...)
        return { id = id, x = h.x, y = h.y }
    end
    local inner = { type = "CP_Inner_Tower", x = center.x, y = center.y }
    local targets = { hex("far", "n", "n"), hex("east", "ne"), hex("west", "nw"), hex("out", "s", "s", "s", "s") }
    local shares = {}
    for _, entry in ipairs(towers.split(inner, targets)) do shares[#shares + 1] = entry.target.id .. "=" .. entry.share end
    same(table.concat(shares, ","), "west=6,east=5,far=5", "Split of 16 among three targets")
    local outer = { type = "CP_Outer_Tower", x = center.x, y = center.y }
    same(towers.share(outer, targets, "far"), 2, "Split of 8 among three targets, far target")
    same(towers.share(outer, targets, "out"), 0, "A target out of range got a share")
    local crowd = {}
    for index, loc in ipairs(wesnoth.map.find { x = center.x, y = center.y, radius = 2 }) do
        if index <= 10 then crowd[#crowd + 1] = { id = "c" .. index, x = loc.x, y = loc.y } end
    end
    local total, zero = 0, 0
    for _, entry in ipairs(towers.split(outer, crowd)) do
        total = total + entry.share
        if entry.share == 0 then zero = zero + 1 end
    end
    same(total .. "/" .. zero, "8/2", "Ten targets share 8 damage")
end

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
        check_migration, check_duplicates, check_hold_ground_and_command, check_grand_rally_radius,
        check_structure_damage, check_tower_exposure, check_damage_notes, check_structure_order, check_tower_split, check_tower_warning, check_tower_ai_risk } do
        local ok, err = xpcall(check, debug and debug.traceback or function(e) return e end)
        if not ok then wesnoth.log("error", tostring(err)); clear() end
    end
    fixture.finish()
    for side, amount in ipairs(gold) do wesnoth.sides[side].gold = amount end
    assert(traits.SUPPRESSION_RADIUS == 2)
    wesnoth.log("warn", "Crownstone combat rules passed")
end
