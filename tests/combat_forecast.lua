-- Combat forecast regression tests, run once from scenario_smoke.lua.
--
-- The native forecast must show the same damage, hit chance and resistance
-- that the real strikes use. Auras use live positions before combat and the
-- pre attack snapshot during combat. Steady Aim and critical hits are the
-- only strike-dependent exceptions.

local units, tag = wesnoth.units, wml.tag
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local traits = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
local auras = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/combat_auras.lua")
local aura_view = wesnoth.require("~add-ons/wesnoth-crownstone/lua/aura_view.lua")
local effect_status = wesnoth.require("~add-ons/wesnoth-crownstone/lua/effect_status.lua")
local shop_effects = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local damage_types = { "blade", "pierce", "impact", "fire", "cold", "arcane" }

local fixture = wesnoth.require("~add-ons/wesnoth-crownstone/tests/combat_fixture.lua")
local at, spawn, buy, clear, object, specials = fixture.at, fixture.spawn, fixture.buy, fixture.clear, fixture.object, fixture.specials
local force, toughen, forecast, describe = fixture.force, fixture.toughen, fixture.forecast, fixture.describe
local expect_same, fingerprint, expect_clean = fixture.expect_same, fixture.fingerprint, fixture.expect_clean
local attack, expect_strikes, equip = fixture.attack, fixture.expect_strikes, fixture.equip

local function probe(unit, name)
    local before = unit:resistance_against("arcane", true)
    object(unit, "cp_test_probe", { tag.effect { apply_to = "new_ability", tag.abilities { tag.resistance {
        id = "cp_test_probe", affect_self = true, apply_to = "arcane", max_value = 100,
        add = auras.value_formula(name) } } } })
    local value = unit:resistance_against("arcane", true) - before
    unit:remove_modifications { id = "cp_test_probe" }
    return value
end

local function check_aura_parity()
    local cases = {
        { "Vanguard", 1, at(), { intercept = 3 } },
        { "General", 1, at("n"), { leadership = 2, formation = 3, good_fortune = 2 } },
        { "General", 1, at("n", "n", "n"), { leadership = 4, formation = 1, good_fortune = 4, grand_rally = 2 } },
        { "General", 1, at("n", "n", "n", "n"), { leadership = 1, grand_rally = 5 } },
        { "Shieldbearer", 1, at("ne"), { guard_aura = 2 } },
        { "Frostcaller", 1, at("nw"), { rime_armor = 3, winter_dread = 3 } },
        { "Lightkeeper", 1, at("sw"), { beacon = 2, blinding_light = 1 } },
        { "Frostcaller", 2, at("s", "s"), { winter_dread = 3, rime_armor = 1 } },
        { "Lightkeeper", 2, at("se", "se", "se"), { blinding_light = 5, beacon = 4 } },
        { "Shieldbearer", 2, at("se", "se"), { guard_aura = 4 } },
        { "Vanguard", 2, at("se") },
        { "CP_NE_Creep_0", 8, at("s"), nil, "creep" },
        { "Vanguard", 2, at("sw", "sw"), nil, "neutral" },
    }
    local subjects = {}
    for _, case in ipairs(cases) do subjects[#subjects + 1] = spawn(table.unpack(case)) end
    local active = 0
    for index, unit in ipairs(subjects) do
        local expected = traits.auras(unit)
        for _, name in ipairs(auras.FIELDS) do
            local value = probe(unit, name)
            assert(value == expected[name], string.format("WFL aura %s for case %d (%s side %d) is %d, Lua reference %d",
                name, index, unit.type, unit.side, value, expected[name]))
            if value > 0 then active = active + 1 end
        end
    end
    assert(active >= 20, "The aura parity layout does not exercise enough aura values")
    -- The neutral unit and the enemy Vanguard must not receive allied team auras.
    assert(traits.auras(subjects[13]).leadership == 0 and traits.auras(subjects[11]).leadership == 0
        and traits.auras(subjects[11]).dread == 15, "Aura parity layout lost its ally and enemy checks")
    clear()

    local target = spawn("Vanguard", 1, at())
    spawn("General", 1, at("n", "n", "n", "n", "n"),
        { grand_rally = 5, leadership = 2, good_fortune = 2, formation = 2 })
    spawn("Shieldbearer", 1, at("ne"), { guard_aura = 2 })
    local frost = spawn("Frostcaller", 1, at("nw"), { rime_armor = 1, frost_mend = 4 })
    spawn("Lightkeeper", 1, at("sw"), { beacon = 1, radiant_mend = 3 })
    local enemy = spawn("Lightkeeper", 2, at("s", "s"), { blinding_light = 4 })
    local values = traits.auras(target)
    -- Field Command multiplies 10 by 1.25, rounded down.
    assert(values.leadership == 12 and values.formation == 12 and values.fortune == 12, "Wrong Field Command values")
    assert(values.guard == 10 and values.rime == 5 and values.beacon == 5 and values.blind == 20)
    enemy.variables.cp_upgrade_blinding_light = 5
    assert(traits.auras(target).blind == 30)
    for _, key in ipairs(auras.FIELDS) do
        assert(probe(target, key) == traits.auras(target)[key], "WFL aura mismatch: " .. key)
    end
    local amount, cleanse = traits.restoration(target)
    assert(amount == 14 and cleanse, "Mend from two healers must stack")
    frost.variables.cp_upgrade_frost_mend = 0
    amount, cleanse = traits.restoration(target)
    assert(amount == 6 and not cleanse)
    clear()
end

-- Every aura on both sides at once: forecast, in-combat values and real
-- strikes must agree, and both units must be unchanged afterwards.
local function check_full_combat()
    local a = spawn("Vanguard", 1, at())
    local d = spawn("Vanguard", 2, at("s"))
    local clean = forecast(a, d)
    spawn("General", 1, at("n"), { leadership = 2, formation = 2, good_fortune = 2 })
    spawn("Lightkeeper", 1, at("nw"), { beacon = 3 })
    spawn("Shieldbearer", 2, at("s", "s"), { guard_aura = 3 })
    spawn("Frostcaller", 2, at("se"), { rime_armor = 2, winter_dread = 2 })
    spawn("Lightkeeper", 2, at("sw"), { beacon = 3, blinding_light = 1 })
    local a_auras, d_auras = traits.auras(a), traits.auras(d)
    assert(a_auras.leadership == 10 and a_auras.formation == 10 and a_auras.fortune == 10 and a_auras.beacon == 15
        and a_auras.blind == 5 and a_auras.dread == 10, "Unexpected attacker auras in the full combat layout")
    assert(d_auras.guard == 15 and d_auras.beacon == 15 and d_auras.rime == 10 and d_auras.leadership == 0,
        "Unexpected defender auras in the full combat layout")
    local live = forecast(a, d)
    assert(live.a_cth == math.max(20, math.min(90, clean.a_cth + 10) - 5), "Forecast hit chance ignores an aura")
    assert(live.a_res == math.min(100, clean.a_res + 10) and live.d_res == math.min(100, clean.d_res + 25),
        "Forecast resistances ignore Formation, Guard Aura or Rime Armor")
    -- The hidden aura specials must not appear in the weapon special list.
    for special in wml.child_range(wml.get_child(wml.get_child(a.__cfg, "attack"), "specials"), "damage") do
        if tostring(special.id):match("^cp_aura_damage") then assert(not special.name, "The aura damage special is visible") end
    end

    local a_xp, d_xp = a.experience, d.experience
    force(a, true)
    force(d, true)
    toughen(a)
    toughen(d)
    local before = forecast(a, d)
    local a_print, d_print = fingerprint(a), fingerprint(d)
    local result = attack(a, d)
    expect_same(before, result.during, "In-combat values differ from the forecast")
    expect_strikes(result.attacker, before.a_dmg, before.a_blows, "Attacker strikes")
    expect_strikes(result.defender, before.d_dmg, before.d_blows, "Defender strikes")
    assert(fingerprint(a) == a_print and fingerprint(d) == d_print, "Combat changed lasting unit stats")
    expect_same(before, forecast(a, d), "Forecast after combat differs from the forecast before")
    expect_clean(a, "Attacker")
    expect_clean(d, "Defender")
    assert(a.experience == a_xp + progression.xp_level(d) and d.experience == d_xp + progression.xp_level(a), "Fight XP changed")
    clear()
end

-- The engine shows the forecast with the attacker on the attack-from hex.

local function check_move_and_attack()
    spawn("General", 1, at("n"), { leadership = 4, formation = 4 })
    local d = spawn("Vanguard", 2, at("s"))
    local a = spawn("Vanguard", 1, at("s", "sw"))
    local far = forecast(a, d)
    units.to_map(a, at().x, at().y)
    local near = forecast(a, d)
    assert(near.a_dmg > far.a_dmg and near.a_res == far.a_res + 20,
        "Forecast from the attack-from hex ignores Leadership or Formation")
    force(a, true)
    toughen(a)
    toughen(d)
    near = forecast(a, d)
    local result = attack(a, d)
    expect_strikes(result.attacker, near.a_dmg, near.a_blows, "Strikes after move")
    clear()
end

local function check_creep_damage()
    -- All ranks of both armies use the special, but only against a marked hero.
    for _, army in ipairs { "SW", "NE" } do
        for _, role in ipairs { "Creep", "Ranged" } do
            local melee = role == "Creep"
            for rank = 0, 2 do
                local creep = spawn(string.format("CP_%s_%s_%d", army, role, rank), 1, at(), nil, "creep")
                local hero = spawn(melee and "Vanguard" or "Archer", 2, at("s"))
                local base, hero_damage = (melee and 8 or 6) + rank, 8
                local reduced = math.floor(base / 4)
                -- Vanguard takes 115% impact damage, which rounds back to 2 here.
                expect_same({ a_dmg = reduced, d_dmg = hero_damage }, forecast(creep, hero), "Creep offense " .. creep.type)
                expect_same({ a_dmg = hero_damage, d_dmg = reduced }, forecast(hero, creep), "Creep retaliation " .. creep.type)
                clear()
            end
        end
    end

    local function confirm_combat(a, d, a_damage, d_damage, message)
        force(a, true)
        force(d, true)
        toughen(a)
        toughen(d)
        local before = forecast(a, d)
        expect_same({ a_dmg = a_damage, d_dmg = d_damage }, before, message)
        local result = attack(a, d)
        expect_same(before, result.during, message .. " in combat")
        expect_strikes(result.attacker, a_damage, before.a_blows, message .. " attack")
        expect_strikes(result.defender, d_damage, before.d_blows, message .. " retaliation")
        assert(d.hitpoints == 400 - a_damage * before.a_blows and a.hitpoints == 400 - d_damage * before.d_blows,
            message .. ": HP loss differs from the strike log")
        local defender_weapon = d.attacks[1].name
        clear()
        return defender_weapon
    end

    spawn("General", 1, at("n"), { leadership = 4 })
    local hero = spawn("Vanguard", 2, at("s"))
    local creep = spawn("CP_SW_Creep_2", 1, at("s", "sw"), nil, "creep")
    assert(forecast(creep, hero).a_dmg == 2, "Creep starts outside Leadership range")
    units.to_map(creep, at().x, at().y)
    assert(forecast(creep, hero).a_dmg == 3, "Attack-from hex: truncate 12 * 0.25 to 3")
    assert(forecast(hero, creep).d_dmg == 3, "Leadership must boost creep retaliation")
    spawn("Frostcaller", 2, at("ne"), { winter_dread = 2 })
    confirm_combat(creep, hero, 2, 8, "Creep offense with Leadership and Winter Dread")

    hero = spawn("Archer", 1, at())
    -- After 6 * 0.25 truncates to 1, this resistance tests the engine's
    -- minimum of 1 for a positive modified weapon damage.
    object(hero, "cp_test_pierce_resistance", { tag.effect { apply_to = "resistance",
        tag.resistance { pierce = -75 } } })
    assert(hero:resistance_against("pierce", true) == 75, "Pierce resistance fixture")
    creep = spawn("CP_NE_Ranged_0", 2, at("s"), nil, "creep")
    creep.attacks[1].name = "pierce"
    local retaliation = confirm_combat(hero, creep, 8, 1, "Creep retaliation against a resistant hero")
    assert(retaliation == "bow", "An older creep weapon cannot match its stock animation")

    creep = spawn("CP_SW_Creep_0", 1, at(), nil, "creep")
    local barracks = spawn("CP_Barracks", 2, at("se"), nil, "neutral")
    local _, _, weapon = wesnoth.simulate_combat(creep, 1, barracks)
    assert(weapon.damage == 8, "Creeps must deal full damage to a Barracks: " .. weapon.damage)
    barracks:erase()
    local tower = spawn("CP_Inner_Tower", 2, at("se"), nil, "neutral")
    _, _, weapon = wesnoth.simulate_combat(creep, 1, tower)
    assert(weapon.damage == 2, "Creeps must deal 25% damage to a tower: " .. weapon.damage)
    local enemy_creep = spawn("CP_NE_Creep_1", 2, at("s"), nil, "creep")
    confirm_combat(creep, enemy_creep, 8, 9, "Creep versus creep control")

    local corpse = spawn("CP_NE_Creep_0", 8, at(), nil, "creep")
    local victim = spawn("CP_SW_Creep_0", 7, at("s"), nil, "creep")
    -- Simulate a saved corpse from the stock-animation regression.
    specials(corpse, "cp_test_saved_plague", { tag.plague { id = "plague" } })
    force(corpse, true)
    victim.hitpoints = 1
    local x, y = victim.x, victim.y
    attack(corpse, victim)
    assert(not victim.valid and not units.get(x, y), "A saved creep kill spawned a Walking Corpse")
    clear()
end


local function check_snapshot_frozen()
    local general = spawn("General", 1, at("n"), { leadership = 4, formation = 2 })
    local guard = spawn("Shieldbearer", 2, at("s", "s"), { guard_aura = 4 })
    local a = spawn("Vanguard", 1, at())
    local d = spawn("Vanguard", 2, at("s"))
    local light = spawn("Lightkeeper", 2, at("n", "n", "n", "n"), { blinding_light = 5 })
    force(a, true)
    force(d, true)
    toughen(a)
    toughen(d)
    local before = forecast(a, d)
    local mid
    local result = attack(a, d, function(side, count, attacker, defender)
        if side ~= "attacker" or count ~= 1 then return end
        general:erase()
        guard:erase()
        units.to_map(light, at("sw").x, at("sw").y)
        mid = forecast(attacker, defender)
        assert(attacker.variables.cp_snap_leadership == 20 and defender.variables.cp_snap_guard == 20,
            "Snapshot values are missing during combat")
    end)
    expect_same(before, mid, "A source that died or arrived changed the running combat")
    expect_strikes(result.attacker, before.a_dmg, before.a_blows, "Attacker strikes after the source died")
    expect_strikes(result.defender, before.d_dmg, before.d_blows, "Defender strikes after the source died")
    expect_clean(a, "Attacker")
    expect_clean(d, "Defender")
    local after = forecast(a, d)
    assert(after.a_res == before.a_res - 10 and after.d_res == before.d_res - 20
        and traits.auras(a).leadership == 0 and traits.auras(a).blind == 30,
        "Live auras did not return after combat\n  before " .. describe(before) .. "\n  after  " .. describe(after))
    clear()
end

local function check_accuracy_limits()
    local map = wesnoth.current.map
    local target_hex = at("s")
    local original = map[target_hex]
    local function case(terrain, attacker, aim, sources, expected_of, message)
        map[target_hex] = terrain
        local a = spawn(attacker, 1, at())
        if aim > 0 then buy(a, "aimed_shot", aim) end
        local d = spawn("Vanguard", 2, target_hex)
        local base = 100 - d:defense_on(target_hex)
        for _, source in ipairs(sources) do spawn(table.unpack(source)) end
        local live = forecast(a, d)
        local expected = expected_of(base)
        assert(live.a_cth == expected, string.format("%s: hit chance %d, expected %d (base %d)",
            message, live.a_cth, expected, base))
        wesnoth.game_events.fire("pre attack", a.x, a.y, d.x, d.y)
        assert(forecast(a, d).a_cth == expected, message .. ": snapshot hit chance differs")
        wesnoth.game_events.fire("attack end", a.x, a.y, d.x, d.y)
        expect_clean(a, message)
        clear()
    end
    local fortune = { "General", 1, at("n"), { good_fortune = 4 } }
    local blind = { "Lightkeeper", 2, at("ne", "ne"), { blinding_light = 5 } }
    case("Mm", "Vanguard", 0, { fortune }, function(b) return math.min(90, b + 20) end, "Good Fortune")
    case("Mm", "Archer", 4, {}, function(b) return math.min(90, b + 40) end, "Aimed Shot")
    case("Gt", "Archer", 4, { fortune }, function() return 90 end, "Hit chance cap")
    case("Gt", "Archer", 4, { fortune, blind }, function() return 60 end, "Blinding Light after the cap")
    case("Mm", "Vanguard", 0, { blind }, function(b) return math.max(20, b - 30) end, "Blinding Light floor")
    map[target_hex] = original
end

local function check_inspect_attributes()
    local inspect = wesnoth.require("~add-ons/wesnoth-crownstone/lua/inspect_unit.lua")
    local unit = spawn("Vanguard", 1, at())
    local native = unit.attacks[1].damage
    local a = inspect.attributes(unit, 3)
    assert(a.crit == 0 and a.vampirism == 0 and a.recovery == 3)
    equip(unit, "keen-fang", "keen-fang", "duelists-edge")
    a = inspect.attributes(unit)
    assert(a.crit == 40 and a.item_crit == 40, "Inspect lost stacked critical chance")
    local weapons = inspect.weapons(unit, unit.__cfg)
    assert(#weapons == #unit.attacks and #weapons > 0, "Inspect lost a hero weapon")
    local bowman = wesnoth.units.create { type = "Bowman", side = 1, random_traits = false }
    assert(#inspect.weapons(bowman, bowman.__cfg) == 2, "Inspect lost a second weapon")
    assert(weapons[1].attack.damage == unit.attacks[1].damage and weapons[1].damage_bonus == unit.attacks[1].damage - native)
    equip(unit, "crimson-blade", "crimson-blade", "siphon-vial")
    a = inspect.attributes(unit)
    assert(a.vampirism == 25 and inspect.weapons(unit, unit.__cfg)[1].damage_bonus == 2,
        "Inspect stacked duplicate items or lower vampirism")
    equip(unit, "field-dressing", "field-dressing", "banner-buckler")
    a = inspect.attributes(unit)
    assert(a.item_recovery == 4 and a.ally_heal == 2 and not a.cleanse)
    local original, viewing = gui.show_dialog, wesnoth.interface.get_viewing_side
    local show_count, slots, skills = 0, 3, 1
    gui.show_dialog = function(cfg)
        local count, cards, labels = 0, 0, {}
        local function visit(node, kind)
            if node.linked_group == "inventory_slot" then count = count + 1 end
            if node.linked_group == "skill_card" then cards = cards + 1 end
            if kind == "label" and node.label then labels[#labels + 1] = tostring(node.label) end
            local columns
            for _, child in ipairs(node) do
                if child[1] == "row" and (kind == "grid" or kind == "definition") then
                    columns = columns or #child[2]
                    assert(#child[2] == columns, "Inspect GUI2 grid has inconsistent columns")
                    assert(columns <= 4, "Inspect put too many cells in one row")
                end
                visit(child[2], child[1])
            end
        end
        visit(cfg)
        assert(count == slots, "Inspect showed the wrong number of inventory slots")
        assert(cards == skills, "Inspect showed the wrong number of skill cards")
        local text = table.concat(labels, "\n")
        local function has(needle) return text:find(needle, 1, true) ~= nil end
        assert(not has("Critical damage") and has("Combat resistances") and has("0%")
                and has("Terrain defense") and has("Shallow water"),
            "Inspect should omit the fixed multiplier but keep zero resistances")
        if slots == 0 then
            assert(has("Glancing Blows"), "Inspect lost a creep ability")
            assert(not has("Learned skills") and not has("Inventory") and not has("Recovery"),
                "Inspect showed hero sections for a creep")
        elseif skills == 5 then
            assert(has("Learned skills"))
        elseif show_count == 0 then
            assert(has("critical hit chance") and has("+45%") and has("vampirism") and has("+25%")
                and has("Recovery") and has("+3 HP"), "Inspect lost a hero attribute")
            assert(not has("Item critical hit"), "Inspect repeated a bonus as a weapon special")
            assert(has("Iron Constitution 2") and has("Iron Constitution 2") and has("Crownbreaker"),
                "Inspect did not show the current learned rank or full inventory")
        else
            assert(not has("critical hit chance") and not has("vampirism")
                and not has("Recovery") and has("No skills learned yet."),
                "Inspect displayed zero stats, or showed hidden enemy recovery")
        end
        show_count = show_count + 1
    end
    wesnoth.interface.get_viewing_side = function() return 1, true end
    local ok, err = pcall(function()
        local shop = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop.lua")
        equip(unit, "crownbreaker", "duelists-edge", "crimson-blade")
        buy(unit, "iron_constitution", 2)
        local enemy = spawn("Archer", 2, at("s"))
        wesnoth.sides.remove_fog(1, { unit.loc, enemy.loc }, true)
        inspect.show(unit, shop, 3)
        skills = 0
        inspect.show(enemy, shop)
        assert(show_count == 2, "Visible enemy or allied Inspect did not open")
        local creep = wesnoth.units.create { type = "CP_SW_Creep_1", side = 1, random_traits = false }
        wesnoth.units.to_map(creep, at("n").x, at("n").y)
        slots = 0
        inspect.show(creep, shop)
        creep:erase()
        for _, branch in ipairs(wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_progression.lua").catalog[unit.type].branches) do
            buy(unit, branch.id, 1)
        end
        slots, skills = 3, 5
        inspect.show(unit, shop, 3)
        assert(show_count == 4, "Creep or five-skill Inspect did not open")
        for _, side in ipairs(wesnoth.sides.find {}) do
            if not wesnoth.sides.is_enemy(1, side.side) then side:place_fog({}, true) end
        end
        inspect.show(enemy, shop)
        assert(show_count == 4, "Inspect exposed a fogged enemy")
    end)
    gui.show_dialog, wesnoth.interface.get_viewing_side = original, viewing
    assert(ok, err)
    clear()
end

-- The terrain table must show the engine's defense, with Evasion included.
local function check_inspect_terrain()
    local inspect = wesnoth.require("~add-ons/wesnoth-crownstone/lua/inspect_unit.lua")
    local function defenses(unit)
        local result = {}
        for _, entry in ipairs(inspect.terrain_defense(unit)) do result[tostring(entry.name)] = entry.defense or "none" end
        return result
    end
    local unit = spawn("Duelist", 1, at())
    local before = defenses(unit)
    assert(before.Flat == 40 and before.Forest == 30 and before["Shallow water"] == 30, "Wrong Duelist terrain defense")
    buy(unit, "evasion", 2)
    for name, value in pairs(defenses(unit)) do assert(value == 50, "Evasion 2 is not in the defense for " .. name) end
    local rider = wesnoth.units.create { type = "Cavalryman", side = 1, random_traits = false }
    assert(defenses(rider).Mountains == "none" and defenses(rider).Flat == 40, "Wrong impassable terrain entry")
    clear()
end

local function check_ghost_step_movement()
    local map = wesnoth.current.map
    local old_terrain = {}
    for _, hex in ipairs(wesnoth.map.find { x = at().x, y = at().y, radius = 4 }) do
        old_terrain[#old_terrain + 1] = { hex, map[hex] }
        map[hex] = "Qxu"
    end
    local start, gate, next_hex, goal = at(), at("s"), at("s", "s"), at("s", "s", "s")
    local flank, cliff = at("s", "se"), at("n")
    assert(wesnoth.map.distance_between(flank, gate) == 1 and wesnoth.map.distance_between(flank, next_hex) == 1)
    for _, hex in ipairs { start, gate, next_hex, goal, flank } do map[hex] = "Gg" end
    local function reach(unit, hex, see_all)
        for _, step in ipairs(wesnoth.paths.find_reach(unit, { ignore_visibility = see_all or false })) do
            if step.x == hex.x and step.y == hex.y then return step.moves_left end
        end
    end
    local function move(unit, destination)
        local path = wesnoth.paths.find_path(unit, destination, { viewing_side = unit.side })
        assert(#path > 1, "Expected a native Ghost Step route")
        local x, y = {}, {}
        for i, step in ipairs(path) do x[i], y[i] = step.x, step.y end
        wesnoth.sync.invoke_command("move", { x = table.concat(x, ","), y = table.concat(y, ","), skip_sighted = "all" })
    end
    local function expect(unit, hex, moves)
        assert(unit.x == hex.x and unit.y == hex.y and unit.moves == moves,
            string.format("Ghost Step rank %d used a different native movement result: %d,%d, %d moves (expected %d,%d, %d)",
                progression.rank(unit, "ghost_step"), unit.x, unit.y, unit.moves, hex.x, hex.y, moves))
    end
    local night = wml.variables.cp_night
    wml.variables.cp_night = true
    for rank = 0, 4 do
        local unit = spawn("Duelist", 1, start)
        traits.update_night_vision(unit)
        if rank > 0 then buy(unit, "ghost_step", rank) end
        local max = 5 + math.min(rank, 3)
        assert(unit.max_moves == max and unit.vision == max - 2, "Ghost Step night movement/vision mismatch")
        unit.moves = unit.max_moves
        assert(not reach(unit, cliff) and unit:movement_on(map[cliff]) > unit.max_moves,
            "Ghost Step preview included an impassable cliff/chasm hex")
        local ordinary = reach(unit, goal)
        assert(ordinary == max - 3, "Ghost Step preview charged extra movement on ordinary hexes")
        move(unit, goal)
        expect(unit, goal, ordinary)
        units.to_map(unit, start.x, start.y)
        unit.moves = unit.max_moves
        local enemy = spawn("Vanguard", 2, flank)
        wesnoth.sides.remove_fog(1, { flank }, true)
        local controlled = rank < 4 and gate or goal
        local expected = rank < 4 and 0 or max - 3
        assert(reach(unit, controlled) == expected, "Visible enemy ZoC was wrong in the native preview")
        if rank < 4 then assert(not reach(unit, goal), "Native preview allowed move past enemy ZoC") end
        move(unit, controlled)
        expect(unit, controlled, expected)
        units.to_map(unit, start.x, start.y)
        unit.moves = unit.max_moves
        for _, side in ipairs(wesnoth.sides.find {}) do
            if not wesnoth.sides.is_enemy(1, side.side) then side:place_fog({}, true) end
        end
        assert(not enemy:matches { tag.filter_vision { side = 1, visible = true } }, "Ghost Step fog fixture was visible")
        assert(reach(unit, goal) == max - 3, "Native Ghost Step preview leaked a fogged enemy's ZoC")
        if rank < 4 then assert(not reach(unit, goal, true), "Fog fixture enemy did not exert ZoC") end
        move(unit, goal)
        -- The preview cannot reveal the unseen enemy. Normal ZoC stops the move once it is sighted.
        expect(unit, controlled, expected)
        units.to_map(unit, start.x, start.y)
        unit.moves = unit.max_moves
        wesnoth.sides.remove_fog(1, { flank }, true)
        assert(reach(unit, controlled) == expected, "Ghost Step preview did not update after clearing fog")
        move(unit, controlled)
        expect(unit, controlled, expected)
        units.to_map(unit, start.x, start.y)
        map[start] = "Gg"
        clear()
    end
    wml.variables.cp_night = night
    for _, cell in ipairs(old_terrain) do map[cell[1]] = cell[2] end
    wesnoth.wml_actions.redraw { clear_shroud = true }
end

local function check_coverage_radii()
    local overlay = wesnoth.require("~add-ons/wesnoth-crownstone/lua/aura_overlay.lua")
    local cases = {
        { "General", { grand_rally = 5 }, 0, 0 },
        { "General", { leadership = 1 }, 1, 0 },
        { "General", { grand_rally = 2, formation = 1 }, 3, 0 },
        { "General", { grand_rally = 5, good_fortune = 1 }, 5, 0 },
        { "Shieldbearer", { guard_aura = 2 }, 1, 0 },
        { "Vanguard", { intercept = 2 }, 1, 0 },
        { "Frostcaller", { rime_armor = 1, winter_dread = 1 }, 1, 2 },
        { "Frostcaller", { winter_dread = 5 }, 0, 2 },
        { "Lightkeeper", { beacon = 1, blinding_light = 5 }, 1, 2 },
    }
    for _, kind in ipairs { "CP_Outer_Tower", "CP_Inner_Tower", "CP_Base_Tower" } do
        local ally, enemy = overlay.radii(units.create { type = kind, side = 1 })
        assert(ally == 0 and enemy == 3, "Attack area differs for " .. kind)
    end
    for _, kind in ipairs { "CP_Barracks", "CP_Crownstone", "CP_Fountain" } do
        local ally, enemy = overlay.radii(units.create { type = kind, side = 1 })
        assert(ally == 0 and enemy == 0, kind .. " must not show an attack area")
    end
    local function applied(unit)
        for _, value in pairs(traits.auras(unit)) do
            if value > 0 then return true end
        end
        return false
    end
    for _, case in ipairs(cases) do
        local name, ranks, ally_radius, enemy_radius = table.unpack(case)
        local source = spawn(name, 1, at(), ranks)
        local ally, enemy = overlay.radii(source)
        assert(ally == ally_radius and enemy == enemy_radius, "Coverage radius differs for " .. name)
        assert(not applied(source), "An aura covers its source")
        for distance = 1, 5 do
            local path = {}
            for i = 1, distance do path[i] = "n" end
            local hex = at(table.unpack(path))
            for side = 1, 2 do
                local recipient = spawn("Duelist", side, hex)
                assert(applied(recipient) == (distance <= (side == 1 and ally or enemy)),
                    "Coverage and combat differ for " .. name .. " at distance " .. distance)
                recipient:erase()
            end
        end
        clear()
    end
end

local function check_inspect_aura_visibility()
    local a = spawn("Vanguard", 1, at())
    local d = spawn("Vanguard", 2, at("s"))
    local guard = spawn("Shieldbearer", 2, at("s", "s"), { guard_aura = 4 })
    local strong = spawn("Frostcaller", 2, at("n", "n"), { winter_dread = 5 })
    local weak = spawn("Frostcaller", 2, at("ne"), { winter_dread = 2 })
    local general = spawn("General", 1, at("nw"), { leadership = 3, good_fortune = 2 })
    local function reveal(unit)
        wesnoth.sides.remove_fog(1, { unit.loc }, true)
    end
    local function visible(unit)
        return unit:matches { tag.filter_vision { side = 1, visible = true } }
    end
    for _, side in ipairs(wesnoth.sides.find {}) do
        if not wesnoth.sides.is_enemy(1, side.side) then side:place_fog({}, true) end
    end
    reveal(a)
    reveal(d)
    reveal(weak)
    reveal(general)
    assert(not visible(strong) and not visible(guard), "Aura privacy fixture is not fogged")
    assert(not aura_view.values(strong, 1) and not aura_view.values(a, 0), "Inspect accepted a hidden subject or invalid viewer")
    local function shown_dread(expected)
        local values, sources = aura_view.values(a, 1)
        assert(sources.dread == (expected == 30 and strong.id or weak.id) and sources.leadership == general.id,
            "Inspect did not identify the strongest visible aura source")
        assert(values.dread == expected)
        assert(values.leadership == 15)
        local tips = {}
        for _, entry in ipairs(effect_status.read(a, 1)) do tips[#tips + 1] = entry.tooltip end
        local tooltip = table.concat(tips, "\n")
        assert(tostring(tooltip):find("<b>Winter Dread</b>\n-" .. expected .. "%", 1, true))
        assert(not tostring(tooltip):find(strong.id, 1, true), "Tooltip reveals a source ID")
        return tostring(tooltip)
    end
    local fog_tooltip = shown_dread(10)
    assert(traits.auras(a).dread == 30, "Fog excluded the strong aura from combat")
    local function inspect_resistance()
        return aura_view.resistance_unit(d, aura_view.values(d, 1))
    end
    local before = fingerprint(d)
    local fog_res = inspect_resistance():resistance_against("blade", false)
    assert(d:resistance_against("blade", false) == fog_res + 20, "Inspect leaked the fogged Guard Aura")
    assert(#effect_status.read(d, 1) == 0, "An exclusively hidden effect added a sidebar icon")
    reveal(guard)
    assert(visible(guard))
    for _, kind in ipairs(damage_types) do
        for _, attacking in ipairs { true, false } do
            assert(inspect_resistance():resistance_against(kind, attacking) == d:resistance_against(kind, attacking),
                "Projected resistance differs from native resistance with all sources visible")
        end
    end
    assert(fingerprint(d) == before, "Inspect changed live unit stats or objects")
    object(d, "cp_test_inspect_resistance_cap", { tag.effect { apply_to = "resistance", replace = true,
        tag.resistance { blade = 5 },
    } })
    assert(aura_view.values(d, 1).guard == 20, "Inspect truncated the nominal aura modifier")
    assert(inspect_resistance():resistance_against("blade", false) == 100
        and d:resistance_against("blade", false) == 100, "Inspect did not preserve the native resistance cap")
    d:remove_modifications { id = "cp_test_inspect_resistance_cap" }
    reveal(strong)
    assert(visible(strong))
    shown_dread(30)
    object(strong, "cp_test_aura_ambush", { tag.effect { apply_to = "new_ability", tag.abilities {
        tag.hides { id = "cp_test_aura_ambush", affect_self = true },
    } } })
    -- Native invisibility caches are invalidated by movement, not by adding an ability.
    wesnoth.wml_actions.teleport { x = at("n", "n", "n").x, y = at("n", "n", "n").y,
        clear_shroud = false, tag.filter { id = strong.id } }
    local origin = at("n", "n")
    wesnoth.wml_actions.teleport { x = origin.x, y = origin.y,
        clear_shroud = false, tag.filter { id = strong.id } }
    assert(not wesnoth.sides[1]:is_fogged(strong.loc) and not visible(strong), "Aura privacy fixture is not concealed")
    assert(shown_dread(10) == fog_tooltip, "Concealment is distinguishable from fog in the tooltip")

    force(a, true)
    force(d, true)
    toughen(d)
    toughen(a)
    local full = forecast(a, d)
    strong.variables.cp_upgrade_winter_dread = 0
    assert(forecast(a, d).a_dmg > full.a_dmg, "Hidden source does not affect the native forecast")
    strong.variables.cp_upgrade_winter_dread = 5
    local result = attack(a, d)
    expect_same(full, result.during, "Hidden-source combat snapshot changed the forecast")
    expect_strikes(result.attacker, full.a_dmg, full.a_blows, "Hidden aura attack")
    expect_strikes(result.defender, full.d_dmg, full.d_blows, "Hidden aura retaliation")
    expect_clean(a, "Inspect aura fixture")
    clear()
    wesnoth.wml_actions.redraw { clear_shroud = true }
end

-- The level shows the hero level. It must not change XP or the zone of control.
local function check_level_rewards()
    local gold = { wesnoth.sides[1].gold, wesnoth.sides[2].gold }
    local function set_level(unit, level)
        unit.variables.cp_hero_rank, unit.level = level, level
        unit.experience, unit.max_experience = 0, 9999
    end
    local expected = { [0] = 1, [1] = 1, [9] = 1, [10] = 2, [19] = 2, [20] = 3 }
    for level, tier in pairs(expected) do
        local a = spawn("Vanguard", 1, at())
        local d = spawn("Vanguard", 2, at("s"))
        assert(a.level == 0, "A drafted hero must start at level 0")
        set_level(a, 0)
        set_level(d, level)
        force(a, true)
        force(d, false)
        toughen(d)
        attack(a, d)
        assert(a.experience == tier and d.experience == 1,
            string.format("Level %d fight paid %d and %d XP", level, a.experience, d.experience))
        a.experience, d.hitpoints = 0, 1
        attack(a, d)
        assert(not d.valid and a.experience == 8 * tier,
            string.format("Level %d attack kill paid %d XP", level, a.experience))
        clear()

        -- The defending hero kills the attacking hero.
        a = spawn("Vanguard", 1, at())
        d = spawn("Vanguard", 2, at("s"))
        set_level(a, level)
        set_level(d, 0)
        force(a, false)
        force(d, true)
        a.hitpoints = 1
        attack(a, d)
        assert(not a.valid and d.experience == 8 * tier,
            string.format("Level %d retaliation kill paid %d XP", level, d.experience))
        clear()

        -- A creep must not gain extra XP from a high-level hero.
        a = spawn("Vanguard", 1, at())
        d = spawn("CP_NE_Creep_0", 8, at("s"), nil, "creep")
        set_level(a, level)
        toughen(d)
        local xp = a.experience
        attack(a, d)
        assert(d.experience == tier and a.experience == xp, "Creep fight XP changed")
        clear()
    end

    -- Item critical hits kill inside the hit event. They must pay the same XP.
    local a = spawn("Duelist", 1, at())
    local d = spawn("Vanguard", 2, at("s"))
    equip(a, "crownbreaker")
    set_level(a, 0)
    set_level(d, 20)
    force(a, true)
    force(d, false)
    d.hitpoints = forecast(a, d).a_dmg + 1
    fixture.with_roll(1, function() attack(a, d) end)
    assert(not d.valid and a.experience == 24, "Level 20 critical kill paid " .. a.experience .. " XP")
    clear()

    local walker = spawn("Vanguard", 1, at("n", "n"))
    local blocker = spawn("Vanguard", 2, at())
    assert(blocker.level == 0 and blocker.__cfg.zoc ~= false)
    local near = at("n")
    walker.moves = walker.max_moves
    wesnoth.sides.remove_fog(1, { blocker.loc }, true) -- Pathfinding ignores hidden enemies.
    local free = {}
    for _, hex in ipairs(wesnoth.paths.find_reach(walker, { ignore_units = true })) do free[hex[1] .. "," .. hex[2]] = hex[3] end
    local found
    for _, hex in ipairs(wesnoth.paths.find_reach(walker)) do
        if hex[1] == near.x and hex[2] == near.y then
            found = true
            assert(hex[3] == 0 and free[near.x .. "," .. near.y] > 0, "A level-0 hero lost its zone of control")
        end
    end
    assert(found, "Zone of control fixture hex is out of reach")
    clear()
    for side, amount in ipairs(gold) do wesnoth.sides[side].gold = amount end -- Kills paid bounties.
end

-- The unit panel lists each named special. Stacked items must give one line.
local function check_unique_special_names()
    local catalog = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop_catalog.lua")
    local unit = spawn("Duelist", 1, at())
    for i, first in ipairs(catalog.items) do
        for j = i, #catalog.items do
            unit.variables.cp_shop_inventory = { slot1 = first.id, slot2 = catalog.items[j].id, slot3 = "cp254-keen-fang" }
            shop_effects.refresh(unit)
            local seen, count = {}, 0
            for _, spec in ipairs(wml.get_child(wml.get_child(unit.__cfg, "attack"), "specials")) do
                local name = spec[2].name and tostring(spec[2].name) or ""
                if name ~= "" then
                    assert(not seen[name], name .. " appears twice with " .. first.id .. " and " .. catalog.items[j].id)
                    seen[name], count = true, count + 1
                end
            end
            assert(seen["Item critical hit"], "Stacked critical chance lost its label")
        end
    end
    clear()
end

-- Each adjacent healer adds its own line and HP, on the same side or not.
local function check_stacked_mend()
    local interface = wesnoth.interface
    local displayed, viewing = interface.get_displayed_unit, interface.get_viewing_side
    local unit = spawn("Vanguard", 1, at())
    local healers = {
        spawn("Lightkeeper", 3, at("n"), { radiant_mend = 1 }),
        spawn("Frostcaller", 5, at("ne"), { frost_mend = 2 }),
        spawn("Frostcaller", 5, at("nw"), { frost_mend = 3 }),
    }
    healers[1].variables.cp_shop_inventory = { slot1 = "cp254-menders-staff" }
    unit.variables.cp_took_damage = true
    interface.get_displayed_unit = function() return unit end
    interface.get_viewing_side = function() return 1, false end
    wesnoth.sides.remove_fog(1, { unit.loc, healers[1].loc, healers[2].loc, healers[3].loc }, true)
    local ok, err = pcall(function()
        local text = tostring(wml.get_child(interface.game_display.unit_status(), "element").tooltip)
        assert(text:find("Health regen: +16 HP", 1, true) and text:find("+2 HP: Radiant Mend", 1, true)
            and text:find("+4 HP: Frost Mend", 1, true) and text:find("+6 HP: Frost Mend", 1, true)
            and text:find("+4 HP: Item healing", 1, true), "Healers do not stack: " .. text)
    end)
    interface.get_displayed_unit, interface.get_viewing_side = displayed, viewing
    assert(ok, err)
    clear()
end

local function check_health_status()
    local interface = wesnoth.interface
    local displayed, viewing = interface.get_displayed_unit, interface.get_viewing_side
    local unit = spawn("Vanguard", 1, at())
    local healer = spawn("Lightkeeper", 3, at("n"), { radiant_mend = 3 })
    local viewer = 1
    interface.get_displayed_unit = function() return unit end
    interface.get_viewing_side = function() return viewer, false end
    wesnoth.sides.remove_fog(1, { unit.loc, healer.loc }, true)
    wesnoth.sides.remove_fog(2, { unit.loc, healer.loc }, true)
    local function read()
        local tips, count = {}, 0
        for element in wml.child_range(interface.game_display.unit_status(), "element") do
            tips[#tips + 1] = tostring(element.tooltip)
            assert(element.image and not element.text, "The health row must show only icons")
            count = count + 1
        end
        return table.concat(tips, "\n"), count
    end
    local ok, err = pcall(function()
        unit.variables.cp_shop_inventory = { slot1 = "cp254-field-dressing", slot2 = "cp254-field-dressing", slot3 = "cp254-bastion-shield" }
        shop_effects.refresh(unit)
        unit.variables.cp_safe_turns = 2
        local text, icons = read()
        local dressing = 0
        for _, item in ipairs(shop_effects.recovery_sources(unit)) do dressing = dressing + item.amount end
        assert(#shop_effects.recovery_sources(unit) == 2 and dressing == 4, "Stacked items must share one regen line")
        local total = 3 + dressing + 6
        assert(icons == 1 and text:find("Health regen: +" .. total .. " HP", 1, true)
            and text:find("+3 HP: Safe Recovery 3.", 1, true) and text:find("Field Dressing", 1, true)
            and text:find("Bastion Shield", 1, true) and text:find("Radiant Mend", 1, true), "Wrong regen: " .. text)
        assert(unit.variables.cp_safe_turns == 2, "The regen preview changed the hero")
        -- Other effects stay out of the health icons.
        unit.variables.cp_shop_pin_turn, unit.variables.cp_frozen_crossing = wesnoth.current.turn + 1, 2
        local _, same = read()
        assert(same == 1, "A movement effect appeared as a health icon")
        unit.variables.cp_shop_pin_turn, unit.variables.cp_frozen_crossing = nil, nil

        unit.variables.cp_burn_turns, unit.variables.cp_burn_damage = 2, 5
        -- A healer whose turn comes first removes Burn before it ticks, so safe recovery continues.
        healer.variables.cp_upgrade_radiant_mend = 4
        text = read()
        assert(text:find("Health regen: +" .. 3 + dressing + 8 .. " HP per turn", 1, true)
            and text:find("At the start of its turn: +" .. 3 + dressing .. " HP", 1, true)
            and text:find("At the start of each healer's turn: +8 HP", 1, true)
            and text:find("+3 HP: Safe Recovery 3.", 1, true), "The regen preview ignored a cleanse: " .. text)
        -- On side 1's turn, side 3 acts before side 5. Burn ticks before that healer cleanses it.
        unit.side, healer.side = 3, 5
        text = read()
        assert(text:find("+0 HP: Safe Recovery 0.", 1, true),
            "The regen preview used a cleanse that comes after the Burn tick: " .. text)
        unit.side, healer.side = 1, 3
        healer.variables.cp_upgrade_radiant_mend = 3
        text, icons = read()
        assert(icons == 2 and text:find("Ember Brand: -5 HP", 1, true) and text:find("Turns left: 2", 1, true)
            and text:find("+0 HP: Safe Recovery 0. Gives", 1, true) and not text:find("No safe recovery", 1, true)
            and text:find("Health regen: +10 HP", 1, true), "Wrong Burn status: " .. text)
        -- The fountain adds to every other source, also when damage stops safe recovery.
        local fountain = wesnoth.current.map.special_locations.sw_fountain
        local x, y = wesnoth.paths.find_vacant_hex(fountain[1], fountain[2], unit)
        wesnoth.units.extract(unit)
        wesnoth.units.to_map(unit, x, y)
        text = read()
        assert(text:find("Health regen: +14 HP", 1, true) and text:find("+0 HP: Safe Recovery 0. Gives", 1, true)
            and not text:find("No safe recovery", 1, true),
            "Wrong regen at the fountain with Burn: " .. text)
        unit.variables.cp_burn_turns, unit.variables.cp_burn_damage = nil, nil
        -- Damage already taken gives the same line, with no extra notice.
        unit.variables.cp_took_damage = true
        text = read()
        assert(text:find("+0 HP: Safe Recovery 0. Gives 1, 2, 3, 5, then 8 HP per turn. Damage from a hero or tower restarts it.", 1, true)
            and not text:find("No safe recovery", 1, true), "Wrong regen after damage: " .. text)
        unit.variables.cp_took_damage = nil
        unit.variables.cp_safe_turns = 4
        text = read()
        assert(text:find("Health regen: +" .. 8 + dressing + 10 .. " HP", 1, true)
            and text:find("+8 HP: Safe Recovery 5. Gives 1, 2, 3, 5, then 8 HP per turn. Damage from a hero or tower restarts it.", 1, true) and text:find("+10 HP: Fountain", 1, true),
            "Fountain regen does not stack: " .. text)
        unit.variables.cp_burn_turns, unit.variables.cp_burn_damage = 2, 5
        viewer = 2
        wesnoth.sides.remove_fog(2, { unit.loc }, true)
        text, icons = read()
        assert(icons == 1 and not text:find("Health regen", 1, true), "An enemy can read the hidden recovery state")
    end)
    interface.get_displayed_unit, interface.get_viewing_side = displayed, viewing
    assert(ok, err)
    clear()
end

-- Effects from heroes have one framed icon each, below the health icons.
local function check_hero_effect_icons()
    local interface = wesnoth.interface
    local displayed, viewing = interface.get_displayed_unit, interface.get_viewing_side
    local unit = spawn("Vanguard", 1, at())
    local others = {
        spawn("General", 1, at("nw"), { leadership = 3, good_fortune = 2 }),
        spawn("Shieldbearer", 1, at("ne"), { guard_aura = 3 }),
        spawn("Frostcaller", 2, at("n"), { winter_dread = 2 }),
    }
    interface.get_displayed_unit = function() return unit end
    interface.get_viewing_side = function() return 1, false end
    wesnoth.sides.remove_fog(1, { unit.loc, others[1].loc, others[2].loc, others[3].loc }, true)
    local function rows()
        local clock = interface.game_display.report_clock()
        local lists = { {} }
        for element in wml.child_range(interface.game_display.unit_xp_effects(), "element") do
            if element.text then lists[#lists + 1] = {}
            elseif element.tooltip then table.insert(lists[#lists], element) end
        end
        return lists, clock
    end
    local ok, err = pcall(function()
        unit.variables.cp_shop_inventory = { slot1 = "cp254-blade", slot2 = "cp254-keen-fang" }
        shop_effects.refresh(unit)
        local lists, items = rows()
        assert(#lists == 2 and #lists[1] == 3 and #lists[2] == 1, "Wrong hero effect rows")
        assert(wml.child_count(items, "element") == 2, "The bottom row must show only items")
        local first, second = lists[1][1], lists[1][2]
        assert(first.tooltip:find("<b>Winter Dread</b>\n-10%", 1, true) and first.image:find("205,50,45", 1, true),
            "Harmful effects must come first with a red frame")
        assert(second.tooltip:find("<b>Leadership</b>\n+15%", 1, true) and second.image:find("60,170,70", 1, true)
            and second.tooltip:find("Source: Crownstone General", 1, true), "Wrong Leadership icon: " .. second.tooltip)
        -- Control effects join them. The last place holds the rest.
        unit.variables.cp_shop_pin_turn, unit.variables.cp_shop_daze_turn = wesnoth.current.turn + 1, wesnoth.current.turn + 1
        unit.variables.cp_frozen_crossing = 2
        lists = rows()
        assert(#lists == 2 and #lists[1] == 3 and #lists[2] == 3, "Hero effects do not fit in two rows")
        assert(lists[1][1].tooltip:find("Pinned", 1, true) and lists[1][2].tooltip:find("Dazed", 1, true)
            and lists[2][3].tooltip:find("Guard Aura", 1, true) and lists[2][3].tooltip:find("Good Fortune", 1, true),
            "Overflow lost a hero effect")
        local max = unit.max_hitpoints
        unit.max_hitpoints = 100
        lists = rows()
        assert(#lists[1] == 2 and #lists[2] == 3 and lists[2][3].tooltip:find("Guard Aura", 1, true),
            "A long HP value covers a hero effect")
        unit.max_hitpoints = max
        others[1]:erase()
        unit.variables.cp_shop_pin_turn, unit.variables.cp_shop_daze_turn, unit.variables.cp_frozen_crossing = nil, nil, nil
        lists = rows()
        assert(#lists == 1 and #lists[1] == 2, "Leadership stayed after its source left")

        -- Item icons from an older save go away when it loads. Items stay.
        local hero = wesnoth.units.find_on_map { side = 1, canrecruit = true }[1]
        hero:add_modification("object", { id = "cp_shop_effects", tag.effect { apply_to = "overlay",
            add = "misc/blank-hex.png~BLIT(items/cp254-blade.png~SCALE(10,10),60,19)" } })
        hero.variables.cp_rules, wml.variables.cp_rules = nil, nil
        wesnoth.game_events.fire("preload")
        assert(not table.concat(hero.overlays, ","):find("items/", 1, true), "An older save kept item icons on the map")
    end)
    interface.get_displayed_unit, interface.get_viewing_side = displayed, viewing
    assert(ok, err)
    clear()
end

return function()
    fixture.start()
    check_aura_parity()
    check_full_combat()
    check_move_and_attack()
    check_creep_damage()
    check_snapshot_frozen()
    check_accuracy_limits()
    check_ghost_step_movement()
    check_coverage_radii()
    check_level_rewards()
    check_unique_special_names()
    check_health_status()
    check_stacked_mend()
    check_hero_effect_icons()
    check_inspect_attributes()
    check_inspect_terrain()
    check_inspect_aura_visibility()
    fixture.finish()
end
