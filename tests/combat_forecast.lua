-- Combat forecast regression tests, run once from scenario_smoke.lua.
--
-- The native forecast must show the same damage, hit chance and resistance
-- that the real strikes use. Auras use live positions before combat and the
-- pre attack snapshot during combat. Shock and critical hits are the only
-- strike-dependent exceptions.

local units, tag = wesnoth.units, wml.tag
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local traits = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
local auras = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/combat_auras.lua")
local aura_view = wesnoth.require("~add-ons/wesnoth-crownstone/lua/aura_view.lua")
local effect_status = wesnoth.require("~add-ons/wesnoth-crownstone/lua/effect_status.lua")
local shop_effects = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local damage_types = { "blade", "pierce", "impact", "fire", "cold", "arcane" }

local placed, center = {}, nil

local function free_center(radius)
    local map = wesnoth.current.map
    for x = radius + 2, map.playable_width - radius - 2 do
        for y = radius + 2, map.playable_height - radius - 2 do
            if not units.find_on_map { tag.filter_location { x = x, y = y, radius = radius } }[1] then
                return { x = x, y = y }
            end
        end
    end
    error("No free area for the combat forecast tests")
end

-- A hex reached from the test center through the given directions.
local function at(...)
    local hex = { x = center.x, y = center.y }
    for _, dir in ipairs { ... } do
        local next_hex = wesnoth.map.get_direction(hex.x, hex.y, dir)
        hex = { x = next_hex.x, y = next_hex.y }
    end
    return hex
end

-- `ranks` sets upgrade variables directly. Aura code reads only these variables.
local function spawn(name, side, hex, ranks, kind)
    assert(not units.get(hex.x, hex.y), "Occupied combat forecast fixture")
    local unit = units.create { type = name:match("^CP_") and name or "CP_Hero_" .. name, side = side,
        random_traits = false }
    if kind == "creep" then
        unit.variables.cp_lane = "north"
        auras.attach(unit)
    elseif kind ~= "neutral" then
        unit.variables.cp_hero = true
        progression.initialize(unit, kind == "rework")
    else
        unit.level = 1 -- A level-1 combat unit without the hero rules.
    end
    for id, rank in pairs(ranks or {}) do unit.variables["cp_upgrade_" .. id] = rank end
    units.to_map(unit, hex.x, hex.y)
    placed[#placed + 1] = unit
    return unit
end

local stage_pick = wesnoth.require("~add-ons/wesnoth-crownstone/tests/stage_hero_pick.lua")
local function buy(unit, id, ranks)
    unit.experience = 700
    for _ = 1, ranks do
        stage_pick(progression, unit, id)
        assert(progression.purchase(unit, id), "Cannot purchase " .. id)
    end
    unit.experience = 0
end

local function clear()
    for _, unit in ipairs(placed) do
        if unit.valid then unit:erase() end
    end
    placed = {}
end

local function object(unit, id, effects)
    local cfg = { id = id }
    for _, effect in ipairs(effects) do cfg[#cfg + 1] = effect end
    unit:add_modification("object", cfg)
end

local function specials(unit, id, list)
    object(unit, id, { tag.effect { apply_to = "attack", tag.set_specials { mode = "append", table.unpack(list) } } })
end

-- Make every strike of this unit hit, or miss. Add before setting test HP.
local function force(unit, hit)
    local change = { id = "cp_test_force" }
    change[hit and "add" or "sub"] = 100
    specials(unit, "cp_test_force", { tag.chance_to_hit(change) })
end

local function toughen(unit)
    unit.hitpoints = 400
end

local function forecast(a, d)
    local _, _, aw, dw = wesnoth.simulate_combat(a, 1, d, 1)
    return {
        a_dmg = aw.damage, a_cth = aw.chance_to_hit, a_blows = aw.num_blows,
        d_dmg = dw.damage, d_cth = dw.chance_to_hit, d_blows = dw.num_blows,
        a_res = a:resistance_against(d.attacks[1].type, true),
        d_res = d:resistance_against(a.attacks[1].type, false),
    }
end

local function describe(values)
    local parts = {}
    for _, key in ipairs { "a_dmg", "a_cth", "a_blows", "d_dmg", "d_cth", "d_blows", "a_res", "d_res" } do
        if values[key] then parts[#parts + 1] = key .. "=" .. tostring(values[key]) end
    end
    return table.concat(parts, " ")
end

local function expect_same(expected, actual, message)
    for key, value in pairs(expected) do
        assert(actual[key] == value, string.format("%s: %s differs\n  expected %s\n  actual   %s",
            message, key, describe(expected), describe(actual)))
    end
end

-- Stats that combat must not change.
local function fingerprint(unit)
    local parts = { unit.max_hitpoints, unit.max_moves, unit.vision, unit.level, unit.max_experience,
        tostring(unit.upkeep), unit.halo or "", unit.attacks[1].damage, unit.attacks[1].number }
    for _, damage_type in ipairs(damage_types) do
        parts[#parts + 1] = unit:resistance_against(damage_type, false) .. "/" .. unit:resistance_against(damage_type, true)
    end
    for item in wml.child_range(wml.get_child(unit.__cfg, "modifications") or {}, "object") do
        parts[#parts + 1] = item.id
    end
    local vars = unit.variables
    parts[#parts + 1] = tostring(vars.cp_combat_snapshot) .. tostring(vars.cp_shock_chain)
        .. tostring(vars.cp_before_attack_moves) .. tostring(vars.cp_battle_effects)
    return table.concat(parts, " ")
end

local function expect_clean(unit, message)
    local vars = unit.variables
    assert(not vars.cp_combat_snapshot and not vars.cp_shock_chain and not vars.cp_before_attack_moves,
        message .. ": combat state was not cleared")
    for _, name in ipairs(auras.FIELDS) do
        assert(vars["cp_snap_" .. name] == nil, message .. ": snapshot field remains: " .. name)
    end
end

-- Real combat through the synced attack command. The log keeps every strike
-- and the forecast that the engine rebuilt after the attack event.
local log
local EVENTS = { "cp_test_attack", "cp_test_attacker_hits", "cp_test_defender_hits" }

local function record_events()
    local function pair()
        local ctx = wesnoth.current.event_context
        return units.get(ctx.x1, ctx.y1), units.get(ctx.x2, ctx.y2)
    end
    wesnoth.game_events.add { id = EVENTS[1], name = "attack", first_time_only = false, action = function()
        if not log then return end
        local a, d = pair()
        if d.attacks[1] then log.during = forecast(a, d) end
    end }
    for index, name in ipairs { "attacker_hits", "defender_hits" } do
        wesnoth.game_events.add { id = EVENTS[index + 1], name = name, first_time_only = false, action = function()
            if not log then return end
            local strikes = index == 1 and log.attacker or log.defender
            strikes[#strikes + 1] = tonumber(wml.variables.damage_inflicted)
            if log.on_hit then log.on_hit(index == 1 and "attacker" or "defender", #strikes, pair()) end
        end }
    end
end

local function attack(a, d, on_hit, defender_weapon)
    log = { attacker = {}, defender = {}, on_hit = on_hit }
    a.attacks_left = 1
    wesnoth.sync.invoke_command("attack", { weapon = 0, defender_weapon = defender_weapon or 0,
        tag.source { x = a.x, y = a.y }, tag.destination { x = d.x, y = d.y } })
    local result = log
    log = nil
    return result
end

local function expect_strikes(strikes, damage, count, message)
    assert(#strikes == count, string.format("%s: expected %d strikes, got %d", message, count, #strikes))
    for index, value in ipairs(strikes) do
        assert(value == damage, string.format("%s: strike %d dealt %s, forecast %d", message, index, value, damage))
    end
end

-- Read one WFL aura field through a probe resistance on arcane damage.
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
        { "Vanguard", 1, at() },
        { "General", 1, at("n"), { leadership = 2, formation = 3, good_fortune = 2 } },
        { "General", 1, at("n", "n", "n"), { leadership = 4, formation = 1, good_fortune = 4, grand_rally = 1 } },
        { "General", 1, at("n", "n", "n", "n"), { leadership = 1, grand_rally = 1 } },
        { "Shieldbearer", 1, at("ne"), { guard_aura = 2 } },
        { "Frostcaller", 1, at("nw"), { sanctuary = 3, winter_dread = 3 } },
        { "Lightkeeper", 1, at("sw"), { sanctuary = 2, blinding_light = 1 } },
        { "Frostcaller", 2, at("s", "s"), { winter_dread = 3, sanctuary = 1 } },
        { "Lightkeeper", 2, at("se", "se", "se"), { blinding_light = 5, sanctuary = 4 } },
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
    local general = spawn("General", 1, at("n", "n", "n", "n", "n"),
        { grand_rally = 5, leadership = 2, good_fortune = 2, formation = 2 })
    local guard = spawn("Shieldbearer", 1, at("ne"), { guard_aura = 2 })
    local frost = spawn("Frostcaller", 1, at("nw"), { rime_armor = 1, frost_mend = 4 })
    local light = spawn("Lightkeeper", 1, at("sw"), { beacon = 1, radiant_mend = 3 })
    local enemy = spawn("Lightkeeper", 2, at("s", "s"), { blinding_light = 4 })
    for _, source in ipairs { general, guard, frost, light, enemy } do source.variables.cp_hero_rework = true end
    local rework = traits.auras(target)
    assert(rework.leadership == 10 and rework.formation == 10 and rework.defense_fortune == 10)
    assert(rework.guard == 10 and rework.rime == 5 and rework.beacon == 5 and rework.blind == 0)
    enemy.variables.cp_upgrade_blinding_light = 5
    assert(traits.auras(target).defense_blind == 30)
    for _, key in ipairs(auras.FIELDS) do
        assert(probe(target, key) == traits.auras(target)[key], "Revised WFL aura mismatch: " .. key)
    end
    local amount, cleanse = traits.restoration(target)
    assert(amount == 14 and cleanse, "Mend from two healers must stack")
    frost.variables.cp_upgrade_frost_mend = 0
    amount, cleanse = traits.restoration(target)
    assert(amount == 6 and not cleanse)
    local revised_combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
    local weaker = spawn("Frostcaller", 7, at("s"), { cold_snap = 2 }, "rework")
    frost.variables.cp_upgrade_cold_snap = 4
    frost.variables.cp_upgrade_frozen_crossing = 3
    revised_combat.direct_rework_hit(frost, enemy, 1, true, "fire")
    assert(not enemy.variables.cp_cold_snap and not enemy.variables.cp_frozen_crossing)
    revised_combat.direct_rework_hit(weaker, enemy, 1, true, "cold")
    revised_combat.direct_rework_hit(frost, enemy, 1, true, "cold")
    assert(enemy.variables.cp_frozen_crossing == 3)
    local variables = wml.get_child(enemy.__cfg, "variables")
    local serialized_marks = wml.get_child(variables, "cp_cold_snap")
    local count = 0
    for _ in wml.child_range(serialized_marks, "mark") do count = count + 1 end
    assert(count == 2, "Cold Snap did not serialize both sources")
    for _, strength in ipairs { 4, 2, 0 } do
        local hp = enemy.hitpoints
        local damage = math.floor(strength * (100 - enemy:resistance_against("cold", true)) / 100 + .5)
        local get_viewer, animator = wesnoth.interface.get_viewing_side, wesnoth.units.create_animator
        local label
        if strength == 2 then
            for _, side in ipairs(wesnoth.sides.find {}) do
                if not wesnoth.sides.is_enemy(1, side.side) then side:place_fog({}, true) end
            end
            assert(wesnoth.sides[1]:is_fogged(enemy.loc)
                and not enemy:matches { tag.filter_vision { side = 1, visible = true } }, "Cold Snap fog fixture was visible")
        end
        -- Exercise local feedback without depending on the headless renderer.
        wesnoth.interface.get_viewing_side = function() return 1, strength ~= 2 end
        wesnoth.units.create_animator = function()
            return { add = function(_, _, flag, _, options)
                assert(flag == "cp_cold_snap_hit")
                label = options.text
            end, run = function() end }
        end
        revised_combat.direct_rework_hit(guard, enemy, 1, false)
        wesnoth.interface.get_viewing_side, wesnoth.units.create_animator = get_viewer, animator
        assert(label == (strength == 4 and "-" .. damage or nil), "Cold Snap label leaked through fog or showed the wrong amount")
        assert(enemy.hitpoints == hp - damage, "Cold Snap did not use the strongest active mark")
        if strength == 4 then revised_combat.refresh_rework_control(1) end
        if strength == 2 then revised_combat.refresh_rework_control(7) end
    end
    enemy.moves = 2
    revised_combat.apply_frozen_moves(enemy.side)
    assert(enemy.moves == 1 and enemy.variables.cp_frozen_moves_lost == 1 and not enemy.status.slowed)
    revised_combat.clear_rework_debuffs(enemy)
    assert(not enemy.variables.cp_cold_snap and not enemy.variables.cp_frozen_crossing
        and not enemy.variables.cp_frozen_move_limit and not enemy.variables.cp_frozen_moves_lost)
    clear()
end

-- Every aura on both sides at once: forecast, in-combat values and real
-- strikes must agree, and both units must be unchanged afterwards.
local function check_full_combat()
    local a = spawn("Vanguard", 1, at())
    local d = spawn("Vanguard", 2, at("s"))
    local clean = forecast(a, d)
    spawn("General", 1, at("n"), { leadership = 2, formation = 2, good_fortune = 2 })
    spawn("Lightkeeper", 1, at("nw"), { sanctuary = 3 })
    spawn("Shieldbearer", 2, at("s", "s"), { guard_aura = 3 })
    spawn("Frostcaller", 2, at("se"), { sanctuary = 2, winter_dread = 2 })
    spawn("Lightkeeper", 2, at("sw"), { sanctuary = 3, blinding_light = 1 })
    local a_auras, d_auras = traits.auras(a), traits.auras(d)
    assert(a_auras.leadership == 15 and a_auras.resistance == 10 and a_auras.fortune == 10 and a_auras.sanctuary == 15
        and a_auras.blind == 5 and a_auras.dread == 10, "Unexpected attacker auras in the full combat layout")
    assert(d_auras.resistance == 15 and d_auras.sanctuary == 15 and d_auras.frost_ward == 10 and d_auras.leadership == 0,
        "Unexpected defender auras in the full combat layout")
    local live = forecast(a, d)
    assert(live.a_cth == math.max(20, math.min(90, clean.a_cth + 10) - 15),
        "Forecast hit chance ignores Good Fortune, Sanctuary or Blinding Light")
    assert(live.d_cth == math.max(20, clean.d_cth - 15), "Retaliation forecast ignores the attacker's Sanctuary")
    assert(live.a_res == math.min(100, clean.a_res + 10) and live.d_res == math.min(100, clean.d_res + 15),
        "Forecast resistances ignore Formation or Guard")
    -- The hidden aura specials must not appear in the weapon special list.
    for special in wml.child_range(wml.get_child(wml.get_child(a.__cfg, "attack"), "specials"), "damage") do
        if special.id == "cp_aura_damage" then assert(not special.name, "The aura damage special is visible") end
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
-- Moving the unit there must give the same values the attack then uses.
local function check_move_and_attack()
    spawn("General", 1, at("n"), { leadership = 4, formation = 4 })
    local d = spawn("Vanguard", 2, at("s"))
    local a = spawn("Vanguard", 1, at("s", "sw"))
    local far = forecast(a, d)
    units.to_map(a, center.x, center.y)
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
    units.to_map(creep, center.x, center.y)
    assert(forecast(creep, hero).a_dmg == 3, "Attack-from hex: truncate 10 * 1.25 * 0.25 to 3")
    assert(forecast(hero, creep).d_dmg == 2, "Leadership must not boost creep retaliation")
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
    assert(weapon.damage == 8, "Barracks forecast reduced creep damage")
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

-- A source that dies or arrives during combat must not change that combat.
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
        assert(attacker.variables.cp_snap_leadership == 25 and defender.variables.cp_snap_resistance == 20,
            "Snapshot values are missing during combat")
    end)
    expect_same(before, mid, "A source that died or arrived changed the running combat")
    expect_strikes(result.attacker, before.a_dmg, before.a_blows, "Attacker strikes after the source died")
    expect_strikes(result.defender, before.d_dmg, before.d_blows, "Defender strikes after the source died")
    expect_clean(a, "Attacker")
    expect_clean(d, "Defender")
    local after = forecast(a, d)
    assert(after.d_dmg > before.d_dmg and after.a_res == before.a_res - 10 and after.d_res == before.d_res - 20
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
    local sanctuary = { "Lightkeeper", 2, at("s", "s"), { sanctuary = 4 } }
    local blind = { "Lightkeeper", 2, at("n", "n", "n"), { blinding_light = 5 } }
    case("Mm", "Archer", 0, {}, function(b) return math.max(50, math.min(90, b)) end, "Steady Aim floor")
    case("Mm", "Archer", 0, { fortune }, function(b) return math.min(90, math.max(50, b) + 20) end,
        "Good Fortune after Steady Aim")
    case("Mm", "Archer", 0, { fortune, sanctuary }, function(b)
        return math.max(20, math.min(90, math.max(50, b) + 20) - 20)
    end, "Sanctuary after Good Fortune")
    case("Gt", "Archer", 4, { fortune, sanctuary, blind }, function(b)
        return math.max(20, math.min(90, math.min(90, b + 40) + 20) - 30)
    end, "Aimed Shot cap with Blinding Light")
    case("Mm", "Vanguard", 0, { blind }, function(b) return math.max(20, b - 30) end, "Blinding Light floor")
    map[target_hex] = original
end

local function check_revised_aimed_shot()
    local a = spawn("Archer", 1, at(), nil, "rework")
    local d = spawn("Pyromancer", 2, at("s"), nil, "rework")
    local map, tile = wesnoth.current.map, at("s")
    local original = map[tile]
    local function defense(chance)
        object(d, "cp_test_aimed_defense_" .. chance, {
            tag.effect { apply_to = "defense", replace = true, tag.defense { mountains = chance } },
        })
    end
    map[tile] = "Mm"
    defense(35)
    local reply = forecast(d, a).d_cth
    for rank = 0, 4 do
        if rank > 0 then buy(a, "aimed_shot", 1) end
        assert(forecast(a, d).a_cth == 35 + 10 * rank, "Incorrect rework Aimed Shot rank bonus")
        assert(forecast(d, a).d_cth == reply, "Aimed Shot altered retaliation accuracy")
    end
    local general = spawn("General", 1, at("n"), { good_fortune = 4 }, "rework")
    assert(forecast(a, d).a_cth == 90, "Aimed Shot with Good Fortune should cap at 90%")
    defense(95)
    assert(forecast(a, d).a_cth == 95, "Aimed Shot with Good Fortune lowered higher base accuracy")
    general:erase()
    assert(forecast(a, d).a_cth == 95, "Aimed Shot lowered higher base accuracy")
    map[tile] = original
    clear()
end

-- Item damage specials against each target kind. effects.damage() is the reference rule.
local function check_item_damage()
    local a = spawn("Vanguard", 1, at())
    a.variables.cp_shop_inventory = { slot1 = "militia-edge", slot2 = "dueling-edge", slot3 = "whetstone" }
    shop_effects.refresh(a)
    local targets = {
        spawn("Vanguard", 2, at("s")),
        spawn("CP_NE_Creep_0", 8, at("se"), nil, "creep"),
        spawn("Vanguard", 2, at("sw"), nil, "neutral"),
    }
    -- Militia Edge (2, creeps 3), Dueling Edge (1, heroes 3) and Whetstone (1).
    local expected = { 6, 5, 4 }
    local with_items = {}
    for index, d in ipairs(targets) do
        assert(shop_effects.damage(a, d) == expected[index], "Item damage reference changed for target " .. index)
        with_items[index] = forecast(a, d).a_dmg
    end
    a.variables.cp_shop_inventory = nil
    shop_effects.refresh(a)
    for index, d in ipairs(targets) do
        specials(a, "cp_test_reference", { tag.damage { id = "cp_test_reference", add = expected[index],
            active_on = "offense" } })
        assert(forecast(a, d).a_dmg == with_items[index], "Forecast item damage is wrong for target " .. index)
        a:remove_modifications { id = "cp_test_reference" }
    end
    -- Real combat with items against an enemy hero, and no item damage on defense.
    a.variables.cp_shop_inventory = { slot1 = "dueling-edge" }
    shop_effects.refresh(a)
    local _, _, _, plain_defense = wesnoth.simulate_combat(targets[1], 1, a, 1)
    a.variables.cp_shop_inventory = nil
    shop_effects.refresh(a)
    local _, _, _, no_items = wesnoth.simulate_combat(targets[1], 1, a, 1)
    assert(plain_defense.damage == no_items.damage, "Item damage applied to retaliation")
    a.variables.cp_shop_inventory = { slot1 = "dueling-edge" }
    shop_effects.refresh(a)
    force(a, true)
    toughen(a)
    toughen(targets[1])
    local before = forecast(a, targets[1])
    local result = attack(a, targets[1])
    expect_strikes(result.attacker, before.a_dmg, before.a_blows, "Item damage strikes")
    clear()
end

local function equip(unit, ...)
    local slots = {}
    for i, id in ipairs { ... } do slots["slot" .. i] = "cp254-" .. id end
    unit.variables.cp_shop_inventory = slots
    shop_effects.refresh(unit)
end

local function check_inspect_attributes()
    local inspect = wesnoth.require("~add-ons/wesnoth-crownstone/lua/inspect_unit.lua")
    local unit = spawn("Vanguard", 1, at(), nil, "rework")
    local native = unit.attacks[1].damage
    local a = inspect.attributes(unit, 3)
    assert(a.crit_attack == 0 and a.vampirism == 0 and a.recovery == 3)
    equip(unit, "keen-fang", "keen-fang", "duelists-edge")
    a = inspect.attributes(unit)
    assert(a.crit_attack == 40 and a.crit_defense == 40, "Inspect lost stacked critical chance")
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
    assert(a.safe_heal == shop_effects.recovery(unit) and a.safe_heal > 0 and a.ally_heal == 3)
    local original, viewing = gui.show_dialog, wesnoth.interface.get_viewing_side
    local show_count = 0
    gui.show_dialog = function(cfg)
        local count, labels = 0, {}
        local function visit(node, kind)
            if node.linked_group == "inventory_slot" then count = count + 1 end
            if kind == "label" and node.label then labels[#labels + 1] = tostring(node.label) end
            local columns
            for _, child in ipairs(node) do
                if child[1] == "row" and (kind == "grid" or kind == "definition") then
                    columns = columns or #child[2]
                    assert(#child[2] == columns, "Inspect GUI2 grid has inconsistent columns")
                end
                visit(child[2], child[1])
            end
        end
        visit(cfg)
        assert(count == 3, "Inspect did not show all three inventory slots")
        local text = table.concat(labels, "\n")
        local function has(needle) return text:find(needle, 1, true) ~= nil end
        assert(not has("Critical damage") and has("Combat resistances") and has("0%"),
            "Inspect should omit the fixed multiplier but keep zero resistances")
        if show_count == 0 then
            assert(has("Combat attributes") and has("Critical chance") and has("55%")
                and has("Lifesteal") and has("25%") and has("Self recovery here"))
            assert(has("Iron Constitution 2") and has("+8 HP") and has("Crownbreaker"),
                "Inspect did not show the current learned rank or full inventory")
        else
            assert(not has("Combat attributes") and not has("Critical chance") and not has("Lifesteal")
                and not has("Self recovery here") and has("No skills learned yet."),
                "Inspect displayed zero stats, or showed hidden enemy recovery")
        end
        show_count = show_count + 1
    end
    wesnoth.interface.get_viewing_side = function() return 1, true end
    local ok, err = pcall(function()
        local shop = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop.lua")
        equip(unit, "crownbreaker", "duelists-edge", "crimson-blade")
        buy(unit, "iron_constitution", 2)
        local enemy = spawn("Archer", 2, at("s"), nil, "rework")
        wesnoth.sides.remove_fog(1, { unit.loc, enemy.loc }, true)
        inspect.show(unit, shop, 3)
        inspect.show(enemy, shop)
        assert(show_count == 2, "Visible enemy or allied Inspect did not open")
        for _, side in ipairs(wesnoth.sides.find {}) do
            if not wesnoth.sides.is_enemy(1, side.side) then side:place_fog({}, true) end
        end
        inspect.show(enemy, shop)
        assert(show_count == 2, "Inspect exposed a fogged enemy")
    end)
    gui.show_dialog, wesnoth.interface.get_viewing_side = original, viewing
    assert(ok, err)
    clear()
end

local function check_replacement_damage_scope()
    local a = spawn("Vanguard", 1, at())
    local hero = spawn("Vanguard", 2, at("s"))
    local creep = spawn("CP_NE_Creep_0", 8, at("se"), nil, "creep")
    local tower = spawn("CP_Outer_Tower", 8, at("sw"), nil, "neutral")
    equip(a, "crownbreaker", "siege-bow", "soulleech-staff") -- +6 to all strikes.
    local damage = a.attacks[1].damage
    for _, target in ipairs { { hero, 1 }, { creep, 2 }, { tower, 0 } } do
        local unit, bonus = table.unpack(target)
        assert(shop_effects.damage(a, unit) == bonus, "Incorrect target-specific initiation bonus")
        local _, _, weapon = wesnoth.simulate_combat(a, 1, unit)
        assert(weapon.drains == (unit ~= tower), "Vampirism has incorrect target scope")
        local resistance = unit:resistance_against(a.attacks[1].type, false)
        local rounded = math.floor((damage + bonus) * (100 - resistance) / 100 + 0.5)
        assert(weapon.damage == rounded, "Initiation damage did not match forecast")
    end
    local _, _, _, retaliation = wesnoth.simulate_combat(hero, 1, a, 1)
    local resistance = hero:resistance_against(a.attacks[1].type, true)
    assert(retaliation.damage == math.floor(damage * (100 - resistance) / 100 + 0.5),
        "Initiation damage applied during retaliation")
    clear()
end

local function check_replacement_forecast()
    local a = spawn("Archer", 1, at())
    local d = spawn("Archer", 2, at("s"))
    local map, hex = wesnoth.current.map, at("s")
    local original = map[hex]
    map[hex] = "Gg"
    local base = forecast(a, d)
    equip(a, "harrier-bow", "twinfang-blade", "soulleech-staff")
    local equipped = forecast(a, d)
    assert(equipped.a_cth == math.min(90, base.a_cth + 5), "Harrier accuracy missing")
    assert(equipped.a_blows == base.a_blows + 1 and a.attacks[1].damage == 10, "Flat strike stats missing")
    local _, _, weapon = wesnoth.simulate_combat(a, 1, d, 1)
    assert(weapon.drains and weapon.drain_percent == 30, "Soulleech drain missing")
    buy(a, "aimed_shot", 4)
    assert(forecast(a, d).a_cth == 90, "Harrier raised Aimed Shot past 90%")
    buy(d, "woodcraft", 3)
    map[hex] = "Gg^Fet"
    local with_harrier = forecast(a, d).a_cth
    equip(a)
    local without_harrier = forecast(a, d).a_cth
    assert(with_harrier == math.min(90, without_harrier + 5), "Harrier miscounted Woodcraft")
    map[hex] = original

    equip(a, "frostbite-bow", "snare-staff", "breaker-blade")
    local _, _, slow = wesnoth.simulate_combat(a, 1, d, 1)
    assert(slow.slows, "Frostbite absent from forecast")
    d.variables.cp_shop_slow_immune = 2
    local _, _, immune = wesnoth.simulate_combat(a, 1, d, 1)
    assert(not immune.slows, "Forecast ignored Slow immunity")
    d.variables.cp_shop_slow_immune = nil
    force(a, true)
    force(d, true)
    toughen(d)
    toughen(a)
    attack(a, d)
    assert(d.status.slowed and d.variables.cp_shop_slow_turn and d.variables.cp_shop_pin_turn
        and d.variables.cp_shop_daze_turn, "Combat did not apply shop control")
    clear()

    a = spawn("Vanguard", 1, at())
    d = spawn("Vanguard", 2, at("s"))
    map[hex] = "Gg"
    object(d, "cp_test_low_defense", { tag.effect { apply_to = "defense", replace = true,
        tag.defense { flat = 93 } } })
    assert(forecast(a, d).a_cth == 93, "Invalid accuracy ceiling fixture")
    equip(a, "harrier-bow")
    assert(forecast(a, d).a_cth == 93, "Harrier lowered a higher chance to hit")
    map[hex] = original
    clear()
end

local function check_item_critical_and_drain()
    local gold1, gold2 = wesnoth.sides[1].gold, wesnoth.sides[2].gold
    local a = spawn("Duelist", 1, at())
    local d = spawn("Duelist", 2, at("s"))
    buy(a, "critical_strike", 4)
    equip(a, "crownbreaker", "duelists-edge", "harrier-bow") -- 110% with the offensive hero perk.
    equip(d, "keen-fang", "keen-fang", "keen-fang") -- 30% on retaliation.
    force(a, true)
    force(d, true)
    toughen(a)
    toughen(d)
    local base = forecast(a, d)
    local rolls, random = 0, mathx.random
    mathx.random = function(upper)
        assert(upper == 100, "Wrong critical roll range")
        rolls = rolls + 1
        return 99 -- Offense succeeds; retaliation does not.
    end
    local ok, result = pcall(attack, a, d)
    mathx.random = random
    assert(ok, result)
    assert(rolls == #result.attacker + #result.defender, "Critical chance did not use one roll per strike")
    assert(d.hitpoints == 400 - 2 * base.a_dmg * #result.attacker, "Critical chance was capped below 100%")
    assert(a.hitpoints == 400 - base.d_dmg * #result.defender, "Failed critical roll changed the damage")
    clear()

    a = spawn("Vanguard", 1, at())
    d = spawn("CP_NE_Creep_0", 8, at("s"), nil, "creep")
    equip(a, "siphon-vial", "soulleech-staff", "harrier-bow")
    force(a, true)
    force(d, false)
    a.hitpoints = 1
    d.hitpoints = 7
    local _, _, weapon = wesnoth.simulate_combat(a, 1, d, 1)
    assert(weapon.drains and weapon.drain_percent == 30 and weapon.damage >= 7, "Invalid lethal drain fixture")
    local stock_sound, make_animator = wesnoth.wml_actions.sound, units.create_animator
    local get_viewing_side = wesnoth.interface.get_viewing_side
    local function attack_feedback(source, target, fog_viewer)
        -- The headless display can report full vision and a real side whose
        -- fog is still set by earlier cases. Select the local view explicitly.
        wesnoth.interface.get_viewing_side = function() return fog_viewer or 0, not fog_viewer end
        local sounds, bonus = 0, nil
        wesnoth.wml_actions.sound = function(cfg)
            if cfg.name == "heal.wav" then sounds = sounds + 1 end
            stock_sound(cfg)
        end
        units.create_animator = function()
            local animator = make_animator()
            return {
                add = function(_, unit, flag, hit, opts)
                    if flag == "cp_critical_extra" then
                        bonus = tostring(opts.text)
                        assert(opts.color[1] == 255 and opts.color[2] == 104 and opts.color[3] == 79)
                    end
                    animator:add(unit, flag, hit, opts)
                end,
                run = function() animator:run() end,
            }
        end
        local success, strikes = pcall(attack, source, target)
        wesnoth.wml_actions.sound, units.create_animator = stock_sound, make_animator
        wesnoth.interface.get_viewing_side = get_viewing_side
        assert(success, strikes)
        return sounds, bonus
    end
    local sounds, bonus = attack_feedback(a, d)
    assert(sounds == 1 and not bonus, "Native drain needs one sound and no extra damage label")
    assert(not d.valid and a.hitpoints == 3 and a.moves == 4, "Native kill did not cap drain or set four moves")
    assert(a.experience == 4, "Native kill gave the wrong XP")
    d = spawn("CP_NE_Creep_0", 8, at("s"), nil, "creep")
    d.hitpoints = 7
    a.hitpoints = a.max_hitpoints
    assert(attack_feedback(a, d) == 0 and not d.valid and a.hitpoints == a.max_hitpoints,
        "Drain at full HP must not play the heal sound")

    d = spawn("CP_NE_Creep_0", 8, at("s"), nil, "creep")
    d.hitpoints = 7
    a.hitpoints = 1
    for _, side in ipairs(wesnoth.sides.find {}) do
        if not wesnoth.sides.is_enemy(1, side.side) then side:place_fog({}, true) end
    end
    assert(wesnoth.sides[1]:is_fogged(a.loc), "Native drain fog fixture was visible")
    sounds, bonus = attack_feedback(a, d, 1)
    assert(sounds == 0 and not bonus and not d.valid and a.hitpoints == 3,
        "Fog must suppress the drain sound, not the heal")
    clear()
    wesnoth.wml_actions.redraw { clear_shroud = true }

    a = spawn("Vanguard", 1, at())
    d = spawn("CP_NE_Creep_0", 8, at("s"), nil, "creep")
    equip(a, "crimson-blade", "harrier-bow")
    force(a, true)
    force(d, false)
    a.hitpoints = 1
    local strike = forecast(a, d).a_dmg
    d.hitpoints = strike + 1 -- The base strike survives; only the critical damage is lethal.
    mathx.random = function() return 1 end
    ok, sounds, bonus = pcall(attack_feedback, a, d)
    mathx.random = random
    assert(ok, sounds)
    assert(sounds == 1 and bonus == "-1 bonus", "Bonus-lethal item crit needs one drain sound and capped bonus damage")
    assert(not d.valid and a.hitpoints == 1 + strike * 25 // 100 and a.moves == 4,
        "Critical kill did not drain from the native strike only or refund moves")
    assert(a.experience == 4, "Critical kill gave the wrong XP")
    clear()

    a = spawn("CP_SW_Creep_0", 1, at(), nil, "creep")
    d = spawn("Vanguard", 2, at("s"))
    equip(d, "keen-fang", "crimson-blade")
    force(a, false)
    force(d, true)
    d.hitpoints = 1
    local retaliation = forecast(a, d).d_dmg
    a.hitpoints = retaliation + 1
    mathx.random = function() return 1 end
    ok, result = pcall(attack, a, d)
    mathx.random = random
    assert(ok, result)
    assert(not a.valid and d.hitpoints == 1 + retaliation * 25 // 100, "Retaliation critical kill or drain missing")
    assert(d.experience == 4, "Retaliation critical kill gave the wrong XP")
    clear()

    a = spawn("Duelist", 1, at())
    d = spawn("Vanguard", 2, at("s"))
    buy(a, "critical_strike", 4)
    buy(a, "vitality", 5)
    buy(a, "mobility", 1)
    buy(a, "critical_strike", 1)
    equip(a, "crownbreaker")
    force(a, true)
    force(d, false)
    toughen(d)
    strike = forecast(a, d).a_dmg
    rolls = 0
    mathx.random = function()
        rolls = rolls + 1
        return 1
    end
    ok, result = pcall(attack, a, d)
    mathx.random = random
    assert(ok, result)
    assert(rolls == 0 and d.hitpoints == 400 - strike * #result.attacker,
        "Killing Frenzy allowed an item critical roll")
    clear()
    wesnoth.sides[1].gold, wesnoth.sides[2].gold = gold1, gold2
end

local function check_revised_killing_frenzy()
    local function train(unit)
        buy(unit, "critical_strike", 4)
        buy(unit, "flurry", 4)
        buy(unit, "evasion", 2)
        buy(unit, "critical_strike", 1)
    end
    local function combat_with_roll(a, d, value)
        local count, random = 0, mathx.random
        mathx.random = function(limit)
            assert(limit == 100, "Unexpected random roll during Killing Frenzy test")
            count = count + 1
            return value
        end
        local ok, result = pcall(attack, a, d)
        mathx.random = random
        assert(ok, result)
        return result, count
    end
    local duelist = spawn("Duelist", 1, at(), nil, "rework")
    local target = spawn("Vanguard", 2, at("s"))
    train(duelist)
    force(duelist, true)
    force(target, false)
    local function check_offense(threshold)
        local predicted = forecast(duelist, target)
        local native = duelist.attacks[1].number
        for _, roll in ipairs { threshold, threshold + 1 } do
            toughen(target)
            local result, rolls = combat_with_roll(duelist, target, roll)
            assert(predicted.a_blows == native and rolls == native)
            expect_strikes(result.attacker, predicted.a_dmg, native, "Killing Frenzy offense")
            local multiplier = roll == threshold and 2 or 1
            assert(400 - target.hitpoints == predicted.a_dmg * native * multiplier,
                "Killing Frenzy offense did not use the expected critical chance")
        end
    end
    check_offense(50)
    equip(duelist, "crownbreaker")
    check_offense(85)
    clear()

    local attacker = spawn("Vanguard", 1, at())
    duelist = spawn("Duelist", 2, at("s"), nil, "rework")
    train(duelist)
    equip(duelist, "crownbreaker")
    force(attacker, false)
    force(duelist, true)
    toughen(duelist)
    local strike = forecast(attacker, duelist).d_dmg
    local strikes = duelist.attacks[1].number
    for _, value in ipairs { 85, 86 } do
        toughen(attacker)
        local result, rolls = combat_with_roll(attacker, duelist, value)
        expect_strikes(result.defender, strike, strikes, "Killing Frenzy retaliation")
        local multiplier = value == 85 and 2 or 1
        assert(rolls == strikes and 400 - attacker.hitpoints == strike * strikes * multiplier,
            "Killing Frenzy's 50% retaliation chance did not add Crownbreaker's 35%")
    end
    clear()
end

-- Shock and critical hits are the strike-dependent exceptions. The forecast
-- shows the first strike, and each special says so.
local function check_conditional_specials()
    local shield = spawn("Shieldbearer", 1, at())
    buy(shield, "shock", 2)
    local d = spawn("Vanguard", 2, at("s"))
    local shock
    for special in wml.child_range(wml.get_child(wml.get_child(shield.__cfg, "attack"), "specials"), "damage") do
        if special.id == "cp_shock" then shock = special end
    end
    assert(shock and shock.name == "Shock" and tostring(shock.description):find("next strike only"),
        "Shock does not explain its forecast")
    force(shield, true)
    force(d, false)
    toughen(d)
    local expected = {}
    for chain = 0, shield.attacks[1].number - 1 do
        shield.variables.cp_shock_chain = chain > 0 and chain or nil
        expected[chain + 1] = forecast(shield, d).a_dmg
    end
    shield.variables.cp_shock_chain = nil
    local shield_print = fingerprint(shield)
    local result = attack(shield, d)
    assert(#result.attacker == #expected and expected[#expected] > expected[1], "Shock fixture has too few strikes")
    for index, value in ipairs(result.attacker) do
        assert(value == expected[index], string.format("Shock strike %d dealt %d, expected %d", index, value, expected[index]))
    end
    assert(fingerprint(shield) == shield_print and forecast(shield, d).a_dmg == expected[1], "Shock streak remained after combat")
    clear()

    local duelist = spawn("Duelist", 1, at())
    buy(duelist, "critical_strike", 4)
    local critical = wml.get_child(wml.get_child(wml.get_child(duelist.__cfg, "attack"), "specials"), "cp_critical_strike")
    assert(critical and critical.name == "Critical Strike" and tostring(critical.description):find("40%%")
        and tostring(critical.description):find("forecast does not include"), "Critical Strike does not explain its roll")
    force(duelist, true)
    toughen(duelist)
    -- A normal hit leaves 1 HP. The kill is either a critical hit (event kill)
    -- or the next native strike. Both must pay the normal 8 XP once.
    local seen = {}
    for trial = 1, 40 do
        local victim = spawn("Vanguard", 2, at("s"), nil, "neutral")
        force(victim, false)
        local damage = forecast(duelist, victim).a_dmg
        victim.hitpoints = damage + 1
        duelist.experience = 0
        local result = attack(duelist, victim)
        assert(not victim.valid, "Critical kill fixture victim survived")
        local path = #result.attacker == 1 and "critical" or "native"
        assert(duelist.experience == progression.kill_xp(1) and progression.kill_xp(1) == 8,
            string.format("A level-1 %s kill paid %d XP, expected 8 (trial %d)", path, duelist.experience, trial))
        expect_clean(duelist, "Duelist after a kill")
        seen[path] = true
        if seen.critical and seen.native then break end
    end
    assert(seen.critical and seen.native, "Critical kill XP test did not cover both kill paths")
    clear()
end

-- Secondary damage uses the victim's live defenses: Formation, Guard and
-- Steadfast count. Frost Ward and Sanctuary only change the combatants' strikes.
local function check_secondary_damage()
    local source = spawn("Vanguard", 1, at())
    buy(source, "sweeping_spear", 4)
    local primary = spawn("Vanguard", 2, at("n"))
    local victim = spawn("Vanguard", 2, at("ne"))
    toughen(victim)
    local function splash_damage(amount)
        local hp = victim.hitpoints
        wml.variables.damage_inflicted = amount
        wesnoth.game_events.fire("attacker hits", source.x, source.y, primary.x, primary.y)
        wml.variables.damage_inflicted = nil
        return hp - victim.hitpoints
    end
    local weapon = source.attacks[1].type
    local function expected(amount)
        local raw = amount * 100 / (100 - primary:resistance_against(weapon, false))
        return math.floor(raw * (100 - victim:resistance_against("pierce", false)) / 100 + 0.5)
    end
    local clean_res = victim:resistance_against("pierce", false)
    local plain = splash_damage(20)
    assert(plain == expected(20), "Unexpected plain splash damage")
    spawn("Shieldbearer", 2, at("ne", "ne"), { guard_aura = 4 })
    assert(victim:resistance_against("pierce", false) == clean_res + 20, "Guard did not raise the splash victim's resistance")
    local guarded = splash_damage(20)
    assert(guarded == expected(20) and guarded < plain, "Guard did not reduce secondary damage")
    spawn("Frostcaller", 2, at("ne", "se"), { sanctuary = 4 })
    assert(splash_damage(20) == guarded, "Frost Ward changed secondary damage")
    clear()
end

local function check_martial_splash_labels()
    for _, setup in ipairs { { "Vanguard", "sweeping_spear" }, { "Javelineer", "javelin_fan" } } do
        local source = spawn(setup[1], 1, at(), nil, "legacy")
        local primary = spawn("Archer", 2, at("n"), nil, "legacy")
        local guard = spawn("Shieldbearer", 2, at("nw"), { guard_aura = 4 }, "legacy")
        local victim = spawn("Vanguard", 2, at("sw"), nil, "legacy")
        buy(source, setup[2], 4)
        force(source, true)
        object(source, "cp_test_one_splash", { tag.effect { apply_to = "attack", set_attacks = 1 } })
        toughen(victim)
        guard.hitpoints = 1
        local guard_id, victim_id = guard.id, victim.id
        local before = victim:resistance_against("pierce", false)
        local labels = { [guard_id] = {}, [victim_id] = {} }
        local old_animator = units.create_animator
        local old_viewer = wesnoth.interface.get_viewing_side
        wesnoth.interface.get_viewing_side = function() return 0, true end
        units.create_animator = function()
            local animator = old_animator()
            return {
                add = function(_, unit, flag, hit, opts)
                    local log = labels[unit.id]
                    if log and opts.text then
                        log[#log + 1] = tostring(opts.text)
                        assert(table.concat(opts.color, ",") == "255,104,79", "Splash damage is not red")
                    end
                    animator:add(unit, flag, hit, opts)
                end,
                run = function() animator:run() end,
            }
        end
        local ok, result = pcall(attack, source, primary, nil, -1)
        units.create_animator, wesnoth.interface.get_viewing_side = old_animator, old_viewer
        assert(ok, result)
        assert(not guard.valid and victim:resistance_against("pierce", false) < before,
            "Killing the first splash target did not remove the survivor's resistance bonus")
        assert(table.concat(labels[guard_id], ",") == "-1", "Splash kill label exceeded remaining HP")
        local lost = 400 - victim.hitpoints
        assert(lost > 0 and table.concat(labels[victim_id], ",") == "-" .. lost,
            "Splash did not show one actual number after a resistance change")
        clear()
    end
end

local function check_revised_woodcraft()
    for _, setup in ipairs { { "Vanguard", true }, { "Pyromancer", true }, { "Pyromancer", false } } do
        local name, initiating = table.unpack(setup)
        local other = spawn(name, 1, at(), nil, "rework")
        local archer = spawn("Archer", 2, at("s"), nil, "rework")
        local light = spawn("Lightkeeper", 2, at("ne"), nil, "rework")
        local tile, map = { archer.x, archer.y }, wesnoth.current.map
        local original = map[tile]
        map[tile] = "Gg^Fds"
        local function chance()
            local a, d = other, archer
            if not initiating then a, d = d, a end
            local _, _, aw, dw = wesnoth.simulate_combat(a, 1, d, 1)
            return initiating and aw.chance_to_hit or dw.chance_to_hit
        end
        local base, vision = chance(), archer.vision
        for rank = 1, 4 do
            buy(archer, "woodcraft", 1)
            assert(chance() == base - 5 * math.min(3, rank), name .. ": incorrect forest Woodcraft penalty")
            assert(archer.vision == vision + math.min(3, rank), "Incorrect forest vision on purchase")
            assert(archer:matches { ability_id_active = "cp_ambush" } == (rank == 4), "Incorrect forest Ambush rank")
        end
        light.variables.cp_upgrade_blinding_light = 5
        assert(chance() == math.max(20, base - 45), name .. ": Woodcraft bypassed the Daybreak floor")
        light.variables.cp_upgrade_blinding_light = nil
        map[tile] = "Gg"
        wesnoth.game_events.fire("enter hex", archer.x, archer.y)
        assert(archer.vision == vision and not archer:matches { ability_id_active = "cp_ambush" },
            "Woodcraft vision or Ambush persisted outside forest")
        map[tile] = "Gg^Fds"
        wesnoth.game_events.fire("enter hex", archer.x, archer.y)
        assert(archer.vision == vision + 3, "Woodcraft did not restore forest vision on entry")
        map[tile] = "Gg"
        local flat = chance()
        archer.variables.cp_upgrade_woodcraft = nil
        assert(chance() == flat, name .. ": Woodcraft applied outside forest")
        map[tile] = original
        clear()
    end
end

local function check_weapon_upgrade_steps()
    for _, setup in ipairs { { "Duelist", "flurry", "blade" }, { "Javelineer", "javelin_quiver", "pierce" } } do
        local name, branch, damage_type = table.unpack(setup)
        for rank = 0, 4 do
            for _, initiates in ipairs { true, false } do
                local a = spawn(name, 1, at(), nil, "rework")
                local d = spawn(name, 2, at("s"), nil, "rework")
                local hero, other = a, d
                if not initiates then hero, other = d, a end
                local baseline = hero.attacks[1]
                local damage, blows = baseline.damage + (rank + 1) // 2, baseline.number + rank // 2
                buy(hero, branch, rank)
                object(other, "cp_test_weapon_steps_resistance", {
                    tag.effect { apply_to = "resistance", replace = true, tag.resistance { [damage_type] = 100 } },
                })
                force(hero, true)
                force(other, false)
                toughen(other)
                local label = string.format("%s rank %d (%s)", branch, rank, initiates and "offense" or "retaliation")
                local live = forecast(a, d)
                assert((initiates and live.a_dmg or live.d_dmg) == damage
                    and (initiates and live.a_blows or live.d_blows) == blows, label .. " forecast mismatch")
                local result = attack(a, d)
                expect_strikes(initiates and result.attacker or result.defender, damage, blows, label)
                clear()
            end
        end
    end
end

local function check_quiet_draw()
    local foe = spawn("Pyromancer", 1, at(), nil, "rework")
    local archer = spawn("Archer", 2, at("s"), nil, "rework")
    local map, tile = wesnoth.current.map, { archer.x, archer.y }
    local original = map[tile]
    local baseline = {}
    for rank = 0, 4 do
        if rank > 0 then buy(archer, "quiet_draw", 1) end
        for _, terrain in ipairs { "Gg", "Gg^Fds", "Gg^Vh" } do
            map[tile] = terrain
            local defense, offense = forecast(foe, archer).d_dmg, forecast(archer, foe).a_dmg
            if rank == 0 then baseline[terrain] = { defense, offense } end
            assert(defense == baseline[terrain][1] + (terrain == "Gg" and 0 or rank), "Incorrect Quiet Draw retaliation damage")
            assert(offense == baseline[terrain][2], "Quiet Draw boosted an initiating attack")
        end
    end
    map[tile] = "Gg^Fds"
    force(archer, true)
    force(foe, false)
    toughen(foe)
    local expected = forecast(foe, archer)
    expect_strikes(attack(foe, archer).defender, expected.d_dmg, expected.d_blows, "Quiet Draw retaliation")
    map[tile] = original
    clear()
end

local function check_revised_streaks()
    for _, setup in ipairs { { "Archer", "steady_aim", 8 }, { "Shieldbearer", "shock", nil } } do
        local name, branch, base = table.unpack(setup)
        for rank = 1, 4 do
            for _, initiating in ipairs { true, false } do
                local a = spawn(name, 1, at(), nil, "rework")
                local d = spawn(name, 2, at("s"), nil, "rework")
                local hero, other = a, d
                if not initiating then hero, other = d, a end
                buy(hero, branch, rank)
                for _, unit in ipairs { hero, other } do
                    object(unit, "cp_test_streak_sequence", { tag.effect { apply_to = "attack", set_attacks = 7 } })
                    force(unit, unit == hero)
                    toughen(unit)
                end
                local prediction = forecast(a, d)
                local initial = initiating and prediction.a_dmg or prediction.d_dmg
                if base then assert(hero.attacks[1].damage == base) end
                for _ = 1, 2 do
                    local result = attack(a, d)
                    local hits = initiating and result.attacker or result.defender
                    assert(#hits == 7, "Streak fixture did not run all seven strikes")
                    for i, damage in ipairs(hits) do
                        local bonus = branch == "steady_aim" and math.min(rank + 1, i - 1) or (i == 1 and 0 or rank + 1)
                        -- Derive the Wesnoth rounding for this target from its resistance.
                        local res = other:resistance_against(hero.attacks[1].type, not initiating)
                        local expected = math.floor((hero.attacks[1].damage + bonus) * (100 - res) / 100 + 0.499)
                        assert(damage == expected and (i ~= 1 or damage == initial),
                            string.format("%s rank %d strike %d did %d, expected %d", branch, rank, i, damage, expected))
                    end
                    toughen(other)
                end
                hero:remove_modifications { id = "cp_test_force" }
                local streak = branch == "steady_aim" and "cp_steady_hits" or "cp_shock_chain"
                specials(hero, "cp_test_alternate_streak", { tag.chance_to_hit {
                    id = "cp_test_alternate_streak", value = "(if(wml_vars." .. streak .. ", 0, 100))",
                } })
                toughen(hero)
                local result = attack(a, d)
                expect_strikes(initiating and result.attacker or result.defender, initial, 4, "Streak resets on miss")
                clear()
            end
        end
    end
end

local function check_chain_arrow()
    local archer = spawn("Archer", 1, at(), nil, "rework")
    local primary = spawn("Pyromancer", 2, at("s"), nil, "rework")
    local adjacent = spawn("Pyromancer", 2, at("s", "s"), nil, "rework")
    buy(archer, "chain_arrow", 1)
    buy(archer, "steady_aim", 1)
    force(archer, true)
    force(primary, false)
    toughen(primary)
    toughen(adjacent)
    local losses = { 4, 9, 14 }
    local result = attack(archer, primary, function(role, strike)
        if role == "attacker" then
            assert(adjacent.hitpoints == 400 - losses[strike], "Chain Arrow did not use the launch strike's Steady Aim bonus")
        end
    end)
    assert(table.concat(result.attacker, ",") == "8,9,10", "Chain Arrow bounces changed the Steady Aim streak")

    object(archer, "cp_test_one_chain_launch", { tag.effect { apply_to = "attack", set_attacks = 1 } })
    for rank = 2, 4 do
        buy(archer, "chain_arrow", 1)
        toughen(primary)
        toughen(adjacent)
        expect_strikes(attack(archer, primary).attacker, 8, 1, "Chain Arrow launch")
        assert(primary.hitpoints == 400 - 8 - (rank // 2) * 4
            and adjacent.hitpoints == 400 - ((rank + 1) // 2) * 4, "Chain Arrow did not stop at its rank limit")
    end
    clear()
end

local function check_ember_brand()
    local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
    local pyromancer = spawn("Pyromancer", 1, at(), nil, "rework")
    local target = spawn("Pyromancer", 2, at("s"), nil, "rework")
    target.halo = "misc/blank-hex.png"
    local halo = target.halo
    force(target, false)
    force(pyromancer, true)
    for rank = 0, 4 do
        if rank > 0 then buy(pyromancer, "ember_brand", 1) end
        local duration = rank == 1 and 1 or 2
        local damage = math.max(3, rank + 1)
        toughen(target)
        if rank == 1 then
            pyromancer:remove_modifications { id = "cp_test_force" }
            force(pyromancer, false)
            assert(#attack(pyromancer, target).attacker == 0 and not target.variables.cp_burn_turns,
                "A missed attack applied Ember Brand")
            pyromancer:remove_modifications { id = "cp_test_force" }
            force(pyromancer, true)
        end
        local strikes = attack(pyromancer, target, function(role, strike)
            if role == "attacker" and strike == 1 and rank > 0 then
                assert(target.variables.cp_burn_turns == duration and target.variables.cp_burn_damage == damage
                    and target.variables.cp_burn_source == pyromancer.id, "First hit did not apply Ember Brand")
            end
        end)
        assert(#strikes.attacker > 1, "Ember Brand fixture needs multiple hits")
        local hp = target.hitpoints
        combat.burn_turn(1)
        assert(target.hitpoints == hp, "Ember Brand ticked on the caster's side")
        if rank > 0 then
            assert(target.variables.cp_burn_turns == duration and target.variables.cp_burn_damage == damage,
                "Additional hits changed Ember Brand")
            if rank == 4 then
                combat.burn_turn(2)
                assert(target.hitpoints == hp - damage and target.variables.cp_burn_turns == 1)
                attack(pyromancer, target)
                assert(target.variables.cp_burn_turns == duration, "New combat did not refresh Ember Brand")
                hp = target.hitpoints
            end
            for tick = 1, duration do
                combat.burn_turn(2)
                assert(target.hitpoints == hp - tick * damage, "Incorrect Ember Brand tick damage")
            end
            hp = hp - duration * damage
        end
        combat.burn_turn(2)
        assert(target.hitpoints == hp and not target.variables.cp_burn_turns and not target.variables.cp_burn_damage
            and not target.variables.cp_burn_source and target.halo == halo, "Ember Brand lingered or stacked")
    end
    local frost = spawn("Frostcaller", 2, at("se"), { frost_mend = 4 }, "rework")
    toughen(target)
    attack(pyromancer, target)
    local hp = target.hitpoints
    combat.burn_turn(2)
    assert(target.hitpoints == hp and not target.variables.cp_burn_turns and target.halo == halo,
        "Frost Mend did not clear Ember Brand before its tick")
    frost:erase()

    for _, fog in ipairs { false, true } do
        toughen(target)
        attack(pyromancer, target)
        target.hitpoints = fog and 10 or 3
        local get_viewer, animator = wesnoth.interface.get_viewing_side, wesnoth.units.create_animator
        if fog then
            for _, side in ipairs(wesnoth.sides.find {}) do
                if not wesnoth.sides.is_enemy(1, side.side) then side:place_fog({}, true) end
            end
            assert(wesnoth.sides[1]:is_fogged(target.loc)
                and not target:matches { tag.filter_vision { side = 1, visible = true } }, "Brand fog fixture was visible")
        end
        local label
        wesnoth.interface.get_viewing_side = function() return 1, not fog end
        wesnoth.units.create_animator = function()
            return { add = function(_, _, flag, _, options)
                if flag == "cp_burn_pulse" then
                    label = options.text
                    assert(options.color[1] == 255 and options.color[2] == 104 and options.color[3] == 79)
                end
            end, run = function() end }
        end
        combat.burn_turn(2)
        wesnoth.interface.get_viewing_side, wesnoth.units.create_animator = get_viewer, animator
        if fog then
            assert(not label and target.hitpoints == 5, "Fog leaked the brand tick or changed its damage")
        else
            assert(label == "-3" and not target.valid, "Lethal Brand did not show actual HP loss")
            target = spawn("Pyromancer", 2, at("s"), nil, "rework")
            force(target, false)
        end
    end
    toughen(target)
    attack(pyromancer, target)
    local before_tick = target.hitpoints
    target.variables.cp_took_damage = nil
    pyromancer:erase()
    combat.burn_turn(2)
    assert(target.hitpoints == before_tick - 5 and target.variables.cp_took_damage,
        "A surviving Ember Brand must interrupt recovery after its caster leaves the map")
    clear()
end

local function check_backdraft()
    local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
    for rank = 0, 4 do
        local attacker = spawn("Pyromancer", 1, at(), nil, "rework")
        local defender = spawn("Pyromancer", 2, at("s"), nil, "rework")
        local bystander = spawn("CP_NE_Creep_0", 8, at("n"), nil, "creep")
        buy(defender, "ember_brand", 1)
        buy(defender, "fireburst", 1)
        buy(defender, "backdraft", rank)
        force(attacker, true)
        specials(defender, "cp_test_delayed_backdraft", { tag.chance_to_hit {
            id = "cp_test_delayed_backdraft", value = "(if(wml_vars.cp_test_backdraft_ready, 100, 0))",
        } })
        toughen(attacker)
        toughen(defender)
        local bystander_hp = bystander.hitpoints
        local expected = ({ 0, 2, 3, 5, 6 })[rank + 1] -- The attacker resists 25% of fire damage.
        local damage = forecast(attacker, defender).d_dmg
        for _ = 1, 2 do
            local hp = attacker.hitpoints
            local result = attack(attacker, defender, function(role, strike)
                if role == "attacker" and strike == 2 then
                    assert(attacker.hitpoints == hp and not attacker.variables.cp_burn_turns,
                        "A missed retaliation triggered Backdraft or Ember Brand")
                    defender.variables.cp_test_backdraft_ready = true
                elseif role == "defender" then
                    assert(attacker.hitpoints == hp - strike * damage - expected,
                        "Backdraft did not resolve exactly once on the first ranged retaliation hit")
                    assert(attacker.variables.cp_burn_turns == 1 and attacker.variables.cp_burn_damage == 3
                        and attacker.variables.cp_burn_source == defender.id, "Retaliation did not apply Ember Brand")
                end
            end)
            defender.variables.cp_test_backdraft_ready = nil
            expect_strikes(result.defender, damage, 2, "Backdraft retaliation after a miss")
            assert(attacker.hitpoints == hp - 2 * damage - expected
                and bystander.hitpoints == bystander_hp and not bystander.variables.cp_burn_turns,
                "Retaliation triggered Fireburst or applied Burn to a bystander")
            combat.burn_turn(attacker.side)
            assert(attacker.hitpoints == hp - 2 * damage - expected - 3 and not attacker.variables.cp_burn_turns,
                "Retaliation Burn did not tick once on the target's next turn")
        end
        clear()
    end

    local attacker = spawn("Vanguard", 1, at(), nil, "rework")
    local defender = spawn("Pyromancer", 2, at("s"), nil, "rework")
    buy(defender, "backdraft", 4)
    object(defender, "cp_test_melee_backdraft", { tag.effect { apply_to = "attack", set_range = "melee" } })
    force(attacker, false)
    force(defender, true)
    toughen(attacker)
    local damage = forecast(attacker, defender)
    local result = attack(attacker, defender)
    expect_strikes(result.defender, damage.d_dmg, damage.d_blows, "Melee retaliation")
    assert(#result.defender > 0 and attacker.hitpoints == 400 - #result.defender * damage.d_dmg,
        "Backdraft triggered on a melee retaliation")
    clear()

    attacker = spawn("Pyromancer", 1, at(), nil, "neutral")
    defender = spawn("Pyromancer", 2, at("s"), nil, "rework")
    buy(defender, "backdraft", 4)
    force(attacker, false)
    force(defender, true)
    attacker.hitpoints = forecast(attacker, defender).d_dmg + 1
    local xp = progression.kill_xp(progression.xp_level(attacker))
    local animator = wesnoth.units.create_animator
    local label
    wesnoth.units.create_animator = function()
        return { add = function(_, _, flag, _, options)
            if flag == "cp_backdraft_hit" then label = options.text end
        end, run = function() end }
    end
    attack(attacker, defender)
    wesnoth.units.create_animator = animator
    assert(label == "-1", "Lethal Backdraft did not show actual HP loss")
    assert(not attacker.valid and defender.experience == xp, "Lethal Backdraft did not award kill XP once")
    clear()
end

local function check_revised_fireburst()
    local pyromancer = spawn("Pyromancer", 1, at(), nil, "rework")
    local target = spawn("Pyromancer", 2, at("s"), nil, "rework")
    local far = spawn("CP_NE_Creep_0", 8, at("s", "s"), nil, "creep")
    local flank = spawn("Pyromancer", 2, at("se"), nil, "rework")
    local caster_only = spawn("CP_NE_Creep_0", 8, at("n"), nil, "creep")
    local second_ring = spawn("CP_NE_Creep_0", 8, at("s", "s", "s"), nil, "creep")
    local tower = spawn("CP_Outer_Tower", 8, at("sw"), nil, "neutral")
    buy(pyromancer, "ember_brand", 2)
    for _ = 1, 2 do
        buy(pyromancer, "spellshield", 1)
        buy(pyromancer, "ember_brand", 1)
    end
    object(pyromancer, "cp_test_fireburst_strike", { tag.effect { apply_to = "attack", set_damage = 20, set_attacks = 1 } })
    force(pyromancer, true)
    force(target, false)
    for rank = 0, 5 do
        if rank > 0 then buy(pyromancer, "fireburst", 1) end
        for _, unit in ipairs { target, far, flank, caster_only, second_ring, tower } do toughen(unit) end
        expect_strikes(attack(pyromancer, target).attacker, 15, 1, "Fireburst primary strike")
        assert(target.hitpoints == 385 and target.variables.cp_burn_turns == 2, "Incorrect direct fire hit")
        assert(far.hitpoints == 400 - ({ 0, 4, 6, 8, 10, 13 })[rank + 1]
            and flank.hitpoints == 400 - ({ 0, 3, 5, 6, 8, 10 })[rank + 1],
            "Fireburst did not use the target's ring, rank scale, or secondary fire resistance")
        for _, unit in ipairs { far, flank } do
            if rank > 0 then
                assert(unit.variables.cp_burn_turns == 2 and unit.variables.cp_burn_damage == 5
                    and unit.variables.cp_burn_source == pyromancer.id, "Fireburst target did not inherit Ember Brand 4")
            else
                assert(not unit.variables.cp_burn_turns, "Rank-0 Fireburst applied splash burn")
            end
        end
        assert(not caster_only.variables.cp_burn_turns and not second_ring.variables.cp_burn_turns
            and not tower.variables.cp_burn_turns, "Fireburst applied Ember Brand outside its eligible targets")
        assert(caster_only.hitpoints == 400 and second_ring.hitpoints == 400 and tower.hitpoints == 400,
            "Fireburst splashed beyond its target ring, recursed, or hit a structure")
    end
    object(pyromancer, "cp_test_nonfire_strike", { tag.effect { apply_to = "attack", set_type = "cold" } })
    local hp = far.hitpoints
    local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
    combat.clear_burn(target)
    assert(pyromancer.attacks[1].type == "cold" and #attack(pyromancer, target).attacker == 1)
    assert(far.hitpoints == hp, "A non-fire hit triggered Fireburst")
    assert(target.variables.cp_burn_turns == 2, "A direct non-fire hit did not apply Ember Brand")
    pyromancer:remove_modifications { id = "cp_test_nonfire_strike" }
    local structure_hit = attack(pyromancer, tower, nil, -1)
    assert(#structure_hit.attacker == 1, "Ember Brand structure fixture did not land a hit")
    assert(not tower.variables.cp_burn_turns, "Ember Brand applied to a structure")
    clear()
end

local function check_fireburst_brand_limit()
    local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
    local pyro = spawn("Pyromancer", 1, at(), nil, "rework")
    local primary = spawn("Archer", 2, at("s"), nil, "rework")
    local secondary = spawn("CP_NE_Creep_0", 8, at("s", "s"), nil, "creep")
    buy(pyro, "fireburst", 1)
    object(pyro, "cp_test_burst_two_hits", { tag.effect { apply_to = "attack", set_damage = 20, set_attacks = 2 } })
    force(pyro, true)
    force(primary, false)
    toughen(primary)
    toughen(secondary)
    attack(pyro, primary)
    assert(secondary.hitpoints < 400 and not secondary.variables.cp_burn_turns,
        "Fireburst applied burn without learning Ember Brand")
    buy(pyro, "ember_brand", 1)
    local after_first
    local strikes = attack(pyro, primary, function(role, strike)
        if role == "attacker" and strike == 1 then
            assert(secondary.variables.cp_burn_turns == 1 and secondary.variables.cp_burn_damage == 3,
                "First splash did not apply Ember Brand 1")
            after_first = secondary.hitpoints
            combat.clear_burn(secondary)
        end
    end)
    assert(#strikes.attacker == 2 and secondary.hitpoints < after_first and not secondary.variables.cp_burn_turns,
        "Second splash did not deal damage or incorrectly reapplied Ember Brand")
    assert(primary.variables.cp_burn_source == pyro.id, "Fireburst changed the direct Ember Brand trigger")
    attack(pyro, primary)
    assert(secondary.variables.cp_burn_source == pyro.id, "A new combat did not rearm Fireburst burn")
    local xp, gold = pyro.experience, wesnoth.sides[1].gold
    secondary.hitpoints = 1
    combat.burn_turn(8)
    assert(not secondary.valid and pyro.experience == xp + 4 and wesnoth.sides[1].gold == gold + 5,
        "A lethal splash burn did not credit the Pyromancer as the original source")
    clear()
end

local function check_revised_cinderfield()
    local field_key = "cp_cinderfields"
    local function expect_marker(x, y, expected)
        local count = 0
        for _, item in ipairs(wesnoth.interface.get_items(x, y)) do
            if item.name == "cp_cinderfield_marker" then
                assert(item.visible_in_fog == false and not item.halo, "Cinderfield marker can leak through fog")
                count = count + 1
            end
        end
        assert(count == expected, "Cinderfield marker count did not match the armed hex")
    end
    local pyromancer = spawn("Pyromancer", 1, at(), nil, "rework")
    local target = spawn("Frostcaller", 2, at("s"), nil, "neutral")
    buy(pyromancer, "cinderfield", 4)
    force(pyromancer, true)
    force(target, true)
    local x, y = target.x, target.y
    toughen(target)
    pyromancer.hitpoints = 1
    local result = attack(pyromancer, target)
    assert(#result.attacker == 1 and not pyromancer.valid, "Cinderfield fixture did not land a hit and die")
    local fields = wml.array_access.get(field_key)
    local field = fields[1]
    assert(#fields == 1 and field.x == x and field.y == y and field.damage == 8 and field.side == 1,
        "Cinderfield did not arm after the caster died")
    local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
    combat.refresh_rework_control(2)
    assert(#wml.array_access.get(field_key) == 1, "Cinderfield expired on the wrong side")
    expect_marker(x, y, 1)
    combat.refresh_rework_control(1)
    assert(#wml.array_access.get(field_key) == 0, "Cinderfield did not expire on the caster's side")
    expect_marker(x, y, 0)
    clear()

    pyromancer = spawn("Pyromancer", 1, at(), nil, "rework")
    target = spawn("CP_NE_Creep_0", 8, at("s"), nil, "creep")
    buy(pyromancer, "cinderfield", 4)
    force(pyromancer, false)
    toughen(target)
    attack(pyromancer, target)
    assert(#wml.array_access.get(field_key) == 0, "An all-miss attack armed Cinderfield")
    expect_marker(x, y, 0)
    pyromancer:remove_modifications { id = "cp_test_force" }
    force(pyromancer, true)
    attack(pyromancer, target)
    local other = spawn("CP_NE_Creep_0", 8, at("se"), nil, "creep")
    toughen(other)
    attack(pyromancer, other)
    fields = wml.array_access.get(field_key)
    assert(#fields == 1 and fields[1].x == x and fields[1].y == y, "Cinderfield armed twice in one turn")
    expect_marker(x, y, 1)
    target:erase()
    local ally = spawn("CP_SW_Creep_0", 7, at("s"), nil, "creep")
    local hp = ally.hitpoints
    wesnoth.game_events.fire("enter hex", x, y)
    assert(ally.hitpoints == hp and #wml.array_access.get(field_key) == 1, "Ally triggered Cinderfield")
    ally:erase()
    local enemy = spawn("Vanguard", 2, at("s"), nil, "rework")
    hp = enemy.hitpoints
    local expected = math.floor(8 * (100 - enemy:resistance_against("fire", false)) / 100 + 0.5)
    fields[2] = { side = 7, x = x, y = y, damage = 3 }
    wml.array_access.set(field_key, fields)
    combat.refresh_rework_control(2)
    expect_marker(x, y, 1)
    wesnoth.game_events.fire("enter hex", x, y)
    local remaining = wml.array_access.get(field_key)
    assert(enemy.hitpoints == hp - expected and #remaining == 1 and remaining[1].side == 7,
        "First enemy entry did not consume the strongest Cinderfield for the expected damage")
    assert(enemy.variables.cp_took_damage, "Cinderfield did not interrupt hero recovery")
    expect_marker(x, y, 1)
    combat.refresh_rework_control(7)
    expect_marker(x, y, 0)
    wesnoth.game_events.fire("enter hex", x, y)
    assert(enemy.hitpoints == hp - expected, "Consumed Cinderfield damaged the enemy twice")
    clear()
end

local function check_revised_set_javelin()
    for _, case in ipairs { { "pierce", "melee", false }, { "blade", "ranged", true },
        { "pierce", "ranged", true }, { "impact", "ranged", true },
        { "fire", "ranged", false }, { "cold", "ranged", false }, { "arcane", "ranged", false } } do
        local attacker = spawn("Archer", 1, at(), nil, "rework")
        local jav = spawn("Javelineer", 2, at("s"), nil, "rework")
        object(attacker, "cp_test_set_javelin", { tag.effect {
            apply_to = "attack", set_type = case[1], set_range = case[2], set_damage = 40, set_attacks = 1,
        } })
        force(attacker, true)
        force(jav, false)
        toughen(attacker)
        local damage = forecast(attacker, jav).a_dmg
        for rank = 1, 4 do
            buy(jav, "set_javelin", 1)
            toughen(jav)
            local expected = damage - (case[3] and 2 * (rank - 1) or 0)
            local predicted = forecast(attacker, jav).a_dmg
            assert(predicted == expected, string.format("Set Javelin rank %d against %s: %d != %d",
                rank, case[1], predicted, expected))
            expect_strikes(attack(attacker, jav).attacker, expected, 1, "Set Javelin")
        end
        clear()
    end
end

local function check_frozen_crossing_refunds()
    local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
    local gold = wesnoth.sides[1].gold
    for _, name in ipairs { "Javelineer", "Rider" } do
        local hero = spawn(name, 1, at(), nil, "rework")
        local enemy = spawn("CP_NE_Creep_0", 8, at("s"), nil, "creep")
        if name == "Javelineer" then
            buy(hero, "kite", 4)
            toughen(enemy)
        else
            buy(hero, "momentum", 4)
            buy(hero, "trailblazer", 4)
            buy(hero, "recon", 2)
            buy(hero, "momentum", 1)
            enemy.hitpoints = 1
        end
        force(hero, true)
        force(enemy, false)
        local full = hero.max_moves
        hero.moves = full
        hero.variables.cp_frozen_crossing = 3
        combat.apply_frozen_moves(1)
        combat.apply_frozen_moves(1)
        assert(hero.moves == full - 3 and hero.variables.cp_frozen_moves_lost == 3,
            "Frozen Crossing was not applied exactly once")
        local result = attack(hero, enemy)
        assert(#result.attacker > 0 and hero.moves == full - 3,
            "Frozen Crossing movement cap did not survive the " .. name .. " refund")
        if name == "Rider" then
            assert(not enemy.valid and hero.attacks_left == 1, "Frozen Crossing interfered with the attack refund")
        end
        combat.end_rework_control(1)
        hero.moves = full
        combat.cap_frozen_moves(hero)
        assert(hero.moves == full and not hero.variables.cp_frozen_moves_lost,
            "Frozen Crossing limited movement or kept its status after expiry")
        clear()
    end
    wesnoth.sides[1].gold = gold
end

local function check_cold_snap_fan_order()
    local jav = spawn("Javelineer", 1, at(), nil, "rework")
    local frost = spawn("Frostcaller", 1, at("nw"), nil, "rework")
    local target = spawn("CP_NE_Creep_0", 8, at("n"), nil, "creep")
    local flank = spawn("CP_NE_Creep_0", 8, at("ne"), nil, "creep")
    buy(jav, "javelin_fan", 4)
    buy(frost, "cold_snap", 4)
    buy(frost, "frozen_crossing", 4)
    object(jav, "cp_test_cold_snap_fan", { tag.effect { apply_to = "attack", set_attacks = 1 } })
    force(jav, true)
    force(target, false)
    toughen(flank)
    toughen(target)
    force(frost, true)
    local result = attack(frost, target)
    assert(#result.attacker > 0 and target.variables.cp_cold_snap and target.variables.cp_frozen_crossing == 4,
        "Native cold attack failed to mark and slow the target")
    local damage = forecast(jav, target).a_dmg
    target.hitpoints = damage + 1
    local gold = wesnoth.sides[1].gold
    jav.experience, frost.experience = 0, 0
    expect_strikes(attack(jav, target).attacker, damage, 1, "Cold Snap and Javelin Fan")
    assert(not target.valid and flank.hitpoints == 400 - damage, "Lethal Cold Snap suppressed Javelin Fan")
    assert(jav.experience == progression.kill_xp(0) and frost.experience == 0,
        "Lethal Cold Snap did not give kill XP to the ally who landed the hit")
    wesnoth.sides[1].gold = gold
    clear()
end

local function check_quiver_item_fan()
    local jav = spawn("Javelineer", 1, at(), nil, "rework")
    local primary = spawn("Javelineer", 2, at("s"), nil, "rework")
    local flank = spawn("CP_NE_Creep_0", 8, at("se"), nil, "creep")
    local behind_flank = spawn("CP_NE_Creep_0", 8, at("se", "se"), nil, "creep")
    local base_blows = jav.attacks[1].number
    buy(jav, "javelin_fan", 4)
    buy(jav, "javelin_quiver", 4)
    equip(jav, "twinfang-blade")
    for _, target in ipairs { primary, flank } do
        object(target, "cp_test_fan_pierce", {
            tag.effect { apply_to = "resistance", replace = true, tag.resistance { pierce = 100 } },
        })
    end
    force(jav, true)
    force(primary, false)
    toughen(jav)
    toughen(primary)
    toughen(flank)
    toughen(behind_flank)
    local live = forecast(jav, primary)
    assert(live.a_blows == base_blows + 3, "Twinfang did not stack with Javelin Quiver")
    local hits = attack(jav, primary).attacker
    expect_strikes(hits, live.a_dmg, live.a_blows, "Quiver and Twinfang attack")
    assert(flank.hitpoints == 400 - live.a_dmg * live.a_blows, "Expected one full-damage fan per landed throw")
    assert(behind_flank.hitpoints == 400, "Javelin Fan recursed to a second ring at rank 4")
    local hp = flank.hitpoints
    live = forecast(primary, jav)
    assert(live.d_blows == base_blows + 3, "Twinfang and Quiver did not stack on retaliation")
    expect_strikes(attack(primary, jav).defender, live.d_dmg, live.d_blows, "Quiver and Twinfang retaliation")
    assert(flank.hitpoints == hp and behind_flank.hitpoints == 400, "Retaliation triggered Javelin Fan")
    clear()
end

local function check_revised_javelin_fan()
    local directions = { "n", "ne", "se", "s", "sw", "nw" }
    local function key(hex) return hex.x .. ":" .. hex.y end
    for facing, front in ipairs(directions) do
        local left, right = directions[(facing - 2) % 6 + 1], directions[facing % 6 + 1]
        for rank = 1, 5 do
            local jav = spawn("Javelineer", 1, at())
            progression.initialize(jav, true)
            jav.variables.cp_upgrade_javelin_fan = rank
            object(jav, "cp_test_one_javelin", { tag.effect { apply_to = "attack", set_attacks = 1, set_damage = 16 } })
            force(jav, true)
            local flank_scale = math.min(rank, 4) / 4
            local expected = { [key(at(left))] = flank_scale, [key(at(right))] = flank_scale }
            if rank == 5 then
                for _, path in ipairs { { left, left }, { left, front }, { front, front }, { right, front }, { right, right } } do
                    expected[key(at(table.unpack(path)))] = 0.5
                end
            end
            local primary, targets = nil, {}
            for _, hex in ipairs(wesnoth.map.find { x = center.x, y = center.y, radius = 2 }) do
                if key(hex) ~= key(center) then
                    local target = spawn("CP_NE_Creep_0", 8, hex, nil, "creep")
                    toughen(target)
                    targets[#targets + 1] = target
                    if key(hex) == key(at(front)) then primary = target end
                end
            end
            assert(primary)
            local hits = attack(jav, primary).attacker
            assert(#hits == 1 and hits[1] > 0)
            for _, target in ipairs(targets) do
                local scale = target == primary and 1 or expected[key(target)] or 0
                local damage = math.floor(hits[1] * scale + 0.5)
                assert(400 - target.hitpoints == damage,
                    string.format("Javelin Fan rank %d facing %s hit %s for %d; expected %d", rank, front,
                        key(target), 400 - target.hitpoints, damage))
            end
            clear()
        end
    end
end

local function check_javelin_fan_skips_misses()
    local jav = spawn("Javelineer", 1, at(), nil, "rework")
    local primary = spawn("CP_NE_Creep_0", 8, at("n"), nil, "creep")
    local flank = spawn("CP_NE_Creep_0", 8, at("ne"), nil, "creep")
    local rear = spawn("CP_NE_Creep_0", 8, at("s"), nil, "creep")
    buy(jav, "javelin_fan", 2)
    buy(jav, "javelin_quiver", 4)
    equip(jav, "twinfang-blade")
    force(jav, false)
    toughen(primary)
    toughen(flank)
    toughen(rear)
    local live = forecast(jav, primary)
    assert(live.a_cth == 0 and live.a_blows == 5, "Javelin Fan miss fixture")
    assert(#attack(jav, primary).attacker == 0 and primary.hitpoints == 400, "A missed throw hit the primary target")
    assert(flank.hitpoints == 400, "A missed throw triggered Javelin Fan")
    assert(rear.hitpoints == 400, "Javelin Fan hit the rear on a miss")
    clear()
end

local function check_revised_damage_reduction()
    local a = spawn("Duelist", 1, at())
    local d = spawn("Shieldbearer", 2, at("s"))
    local ally = spawn("Vanguard", 2, at("s", "s"), { intercept = 4 })
    progression.initialize(d, true)
    object(a, "cp_test_strong_physical_hit", { tag.effect { apply_to = "attack", set_damage = 20 } })
    force(a, true)
    force(d, false)
    toughen(d)
    local raw = forecast(a, d).a_dmg
    ally.variables.cp_hero_rework = true
    local protected = forecast(a, d).a_dmg
    assert(protected < raw, "Intercept did not reduce the attack forecast")
    d.variables.cp_upgrade_heavy_footing = 4
    local first = forecast(a, d).a_dmg
    assert(first < protected, string.format("Heavy Footing forecast: raw %d, Intercept %d, both %d", raw, protected, first))
    local result = attack(a, d)
    assert(#result.attacker >= 2)
    assert(result.attacker[1] == first, "Heavy Footing forecast disagreed with the first strike")
    for i = 2, #result.attacker do
        assert(result.attacker[i] == protected, "Heavy Footing reduced more than one weapon hit")
    end
    assert(not d.variables.cp_heavy_footing_used)
    clear()
end

local function check_heavy_footing()
    local attackers = { "Duelist", "Vanguard", "Shieldbearer", "Pyromancer", "Frostcaller", "Lightkeeper" }
    for i, name in ipairs(attackers) do
        local physical = i <= 3
        local a = spawn(name, 1, at(), nil, "rework")
        local d = spawn("Shieldbearer", 2, at("s"), nil, "rework")
        object(a, "cp_test_footing_weapon", {
            tag.effect { apply_to = "attack", set_damage = 40, set_attacks = 3 },
        })
        object(d, "cp_test_footing_resistance", {
            tag.effect { apply_to = "resistance", replace = true,
                tag.resistance { blade = 100, pierce = 100, impact = 100, cold = 100, fire = 100, arcane = 100 } },
        })
        force(d, true)
        if physical then
            specials(a, "cp_test_footing_hit", { tag.chance_to_hit {
                id = "cp_test_footing_hit", value = "(if(wml_vars.cp_test_first_reply, 100, 0))",
            } })
        else
            force(a, true)
        end
        for rank = 0, 4 do
            if rank > 0 then buy(d, "heavy_footing", 1) end
            local first = physical and 40 - 2 * rank or 40
            for _ = 1, 2 do
                toughen(a)
                toughen(d)
                a.experience, d.experience = 0, 0
                a.variables.cp_test_first_reply = nil
                assert(forecast(a, d).a_dmg == first, "Heavy Footing forecast at wrong rank or weapon type")
                local result = attack(a, d, function(role, strike)
                    if role == "defender" and strike == 1 and physical then
                        assert(not d.variables.cp_heavy_footing_used, "A miss spent Heavy Footing")
                        a.variables.cp_test_first_reply = true
                    elseif role == "attacker" then
                        assert((not not d.variables.cp_heavy_footing_used) == (physical and rank > 0),
                            "Heavy Footing did not distinguish physical hits from magic")
                    end
                end, physical and 0 or -1)
                if physical then
                    assert(#result.attacker == 2 and result.attacker[1] == first and result.attacker[2] == 40,
                        "Heavy Footing must reduce only the first landed physical hit, even after a miss")
                else
                    expect_strikes(result.attacker, 40, 3, "Heavy Footing magic bypass")
                end
                assert(not d.variables.cp_heavy_footing_used, "Heavy Footing did not reset after combat")
            end
        end
        if physical then
            toughen(a)
            toughen(d)
            local retaliation = forecast(d, a).d_dmg
            assert(retaliation == 40, "Heavy Footing reduced retaliation damage in the forecast")
            expect_strikes(attack(d, a).defender, 40, 3, "Heavy Footing must not reduce retaliation")
        end
        clear()
    end
end

local function check_anchor_guard()
    local attackers = { "Duelist", "Vanguard", "Shieldbearer", "Pyromancer", "Frostcaller", "Lightkeeper" }
    for i, name in ipairs(attackers) do
        local physical = i <= 3
        local a = spawn(name, 1, at(), nil, "rework")
        local d = spawn("Vanguard", 2, at("s"), nil, "rework")
        local guard = spawn("Shieldbearer", 2, at("s", "s"), nil, "rework")
        local weaker = spawn("Shieldbearer", 2, at("s", "se"), { guard_aura = 1 }, "rework")
        object(a, "cp_test_anchor_guard_weapon", {
            tag.effect { apply_to = "attack", set_damage = 40, set_attacks = 1 },
        })
        object(d, "cp_test_anchor_guard_resistance", {
            tag.effect { apply_to = "resistance", replace = true,
                tag.resistance { blade = 100, pierce = 100, impact = 100, cold = 100, fire = 100, arcane = 100 } },
        })
        force(a, true)
        force(d, false)
        local function strike(expected, defending, label)
            toughen(a)
            toughen(d)
            if defending then
                assert(forecast(a, d).a_dmg == expected, label .. " forecast")
                expect_strikes(attack(a, d, nil, -1).attacker, expected, 1, label)
            else
                assert(forecast(d, a).d_dmg == expected, label .. " forecast")
                expect_strikes(attack(d, a).defender, expected, 1, label)
            end
        end
        -- Keep the weaker duplicate out of the Anchor-only probe.
        local adjacent, distant = at("s", "se"), at("s", "s", "se")
        units.to_map(weaker, distant.x, distant.y)
        for rank = 1, 4 do
            buy(d, "anchor_stance", 1)
            strike(physical and 40 - 2 * rank or 40, true, "Anchor Stance alone")
        end
        buy(guard, "guard_aura", 3)
        units.to_map(weaker, adjacent.x, adjacent.y)
        strike(physical and 26 or 40, true, "Anchor Stance plus strongest Guard Aura")
        if physical then strike(34, false, "Guard Aura without offensive Anchor Stance") end
        clear()
    end
end

local function check_ghost_step_movement()
    local map = wesnoth.current.map
    local old_terrain = {}
    for _, hex in ipairs(wesnoth.map.find { x = center.x, y = center.y, radius = 4 }) do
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
    local function visible_to_enemy(unit)
        wesnoth.sides.remove_fog(2, { start }, true)
        return unit:matches { tag.filter_vision { side = 2, visible = true } }
    end
    for rank = 0, 4 do
        local unit = spawn("Duelist", 1, start, nil, "rework")
        traits.update_night_vision(unit)
        if rank > 0 then buy(unit, "ghost_step", rank) end
        local max = 6 + math.min(rank, 2)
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
        local enemy = spawn("Vanguard", 2, flank, nil, "rework")
        wesnoth.sides.remove_fog(1, { flank }, true)
        local controlled = rank < 3 and gate or goal
        local expected = rank < 3 and 0 or max - 3
        assert(reach(unit, controlled) == expected, "Visible enemy ZoC was wrong in the native preview")
        if rank < 3 then assert(not reach(unit, goal), "Native preview allowed move past enemy ZoC") end
        move(unit, controlled)
        expect(unit, controlled, expected)
        units.to_map(unit, start.x, start.y)
        unit.moves = unit.max_moves
        for _, side in ipairs(wesnoth.sides.find {}) do
            if not wesnoth.sides.is_enemy(1, side.side) then side:place_fog({}, true) end
        end
        assert(not enemy:matches { tag.filter_vision { side = 1, visible = true } }, "Ghost Step fog fixture was visible")
        assert(reach(unit, goal) == max - 3, "Native Ghost Step preview leaked a fogged enemy's ZoC")
        if rank < 3 then assert(not reach(unit, goal, true), "Fog fixture enemy did not exert ZoC") end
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
        for _, terrain in ipairs { "Gg^Fds", "Gg^Vh" } do
            map[start] = terrain
            assert(visible_to_enemy(unit) == (rank < 4), "Ghost Step concealment at the wrong rank or terrain")
        end
        if rank == 4 then
            units.to_map(enemy, gate.x, gate.y)
            assert(visible_to_enemy(unit), "Adjacent enemy did not reveal the Duelist")
            toughen(unit)
            toughen(enemy)
            attack(unit, enemy, nil, -1)
            units.to_map(enemy, flank.x, flank.y)
            assert(unit.variables.cp_ghost_revealed and visible_to_enemy(unit), "An attack did not break concealment")
        end
        map[start] = "Gg"
        clear()
    end
    wml.variables.cp_night = night
    for _, cell in ipairs(old_terrain) do map[cell[1]] = cell[2] end
    wesnoth.wml_actions.redraw { clear_shroud = true }
end

local function check_rider_kill_chain()
    local gold = wesnoth.sides[1].gold
    for _, rank in ipairs { 4, 5 } do
        local rider = spawn("Rider", 1, at(), nil, "rework")
        rider.variables.cp_upgrade_momentum = rank
        rider.variables.cp_upgrade_second_wind = 4
        force(rider, true)
        local full = rider.max_moves
        local function kill_creep()
            local target = spawn("CP_NE_Creep_0", 8, at("s"), nil, "creep")
            target.hitpoints = 1
            rider.experience, rider.moves = 0, 0
            local create_animator, get_viewing_side = units.create_animator, wesnoth.interface.get_viewing_side
            wesnoth.interface.get_viewing_side = function() return 0, true end
            local ticks = {}
            units.create_animator = function()
                local animator = create_animator()
                return {
                    add = function(_, unit, flag, hit, opts)
                        if unit.id == rider.id and flag == "healed" then
                            ticks[#ticks + 1] = { text = opts.text, value = opts.value }
                        end
                        animator:add(unit, flag, hit, opts)
                    end,
                    run = function() animator:run() end,
                }
            end
            local ok, err = pcall(attack, rider, target)
            units.create_animator, wesnoth.interface.get_viewing_side = create_animator, get_viewing_side
            assert(ok, err)
            assert(not target.valid, "Rider did not last-hit the creep")
            return ticks
        end
        rider.hitpoints = rider.max_hitpoints - 3
        local ticks = kill_creep()
        assert(#ticks == 1 and ticks[1].text == "+3" and ticks[1].value == 3, "Wrong capped Second Wind tick")
        assert(rider.hitpoints == rider.max_hitpoints, "Second Wind did not heal up to max HP")
        assert(rider.attacks_left == 1 and rider.moves == (rank == 5 and full or full // 2))
        local wounded = rider.max_hitpoints - 10
        for index = 2, rank + 1 do
            rider.hitpoints = wounded
            assert(#kill_creep() == 0, "Second Wind showed a second tick in the same turn")
            local expected = index > rank and 0 or (rank == 5 and full or math.max(1, full // 2 ^ index))
            assert(rider.moves == expected and rider.attacks_left == (index > rank and 0 or 1),
                string.format("Momentum rank %d refund mismatch on kill %d", rank, index))
            assert(rider.hitpoints == wounded, "Second Wind healed more than once in a turn")
        end
        rider.variables.cp_momentum_turn = wesnoth.current.turn - 1
        rider.variables.cp_second_wind_turn = wesnoth.current.turn - 1
        ticks = kill_creep()
        assert(#ticks == 1 and ticks[1].text == "+8" and ticks[1].value == 8, "Missing Second Wind tick")
        assert(rider.hitpoints == wounded + 8 and rider.attacks_left == 1
            and rider.moves == (rank == 5 and full or full // 2), "Rider kill effects did not reset for the next turn")
        rider.hitpoints = rider.max_hitpoints
        rider.variables.cp_second_wind_turn = wesnoth.current.turn - 1
        assert(#kill_creep() == 0 and rider.hitpoints == rider.max_hitpoints
            and rider.variables.cp_second_wind_turn == wesnoth.current.turn, "Second Wind changed the full-HP result")
        clear()
    end
    wesnoth.sides[1].gold = gold
end

local function check_lance_charge()
    for rank = 0, 4 do
        for _, rider_attacks in ipairs { true, false } do
            local attacker = spawn("Rider", 1, at(), nil, "rework")
            local defender = spawn("Rider", 2, at("s"), nil, "rework")
            local rider = rider_attacks and attacker or defender
            buy(rider, "lance_charge", rank)
            for _, unit in ipairs { attacker, defender } do
                object(unit, "cp_test_charge_weapon", {
                    tag.effect { apply_to = "attack", set_damage = 20 },
                    tag.effect { apply_to = "resistance", replace = true, tag.resistance { pierce = 100 } },
                })
                force(unit, true)
                toughen(unit)
            end
            local expected = rider_attacks and 20 + 5 * rank or 20
            local label = string.format("Lance Charge rank %d (%s)", rank, rider_attacks and "offense" or "defense")
            local live = forecast(attacker, defender)
            assert(live.a_dmg == expected and live.d_dmg == expected, label .. " forecast mismatch")
            local result = attack(attacker, defender)
            expect_strikes(result.attacker, expected, live.a_blows, label .. " initiating strikes")
            expect_strikes(result.defender, expected, live.d_blows, label .. " retaliation strikes")
            if rider_attacks then
                object(defender, "cp_test_no_charge_reply", { tag.effect { apply_to = "attack", set_range = "ranged" } })
                local unanswered = attack(attacker, defender, nil, -1)
                expect_strikes(unanswered.attacker, expected, live.a_blows, label .. " without retaliation")
                assert(#unanswered.defender == 0)
            end
            clear()
        end
    end
end

local function check_combat_buffers()
    local support = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_rework_support.lua")
    local jav = spawn("Javelineer", 1, at(), nil, "rework")
    local shield = spawn("Shieldbearer", 2, at("s"), nil, "rework")
    buy(shield, "shield_lock", 4)
    force(jav, false)
    local hp = shield.hitpoints
    local result = attack(jav, shield, nil, -1)
    assert(#result.attacker == 0 and #result.defender == 0,
        string.format("Shield Lock fixture had a landed strike (%d/%d)", #result.attacker, #result.defender))
    assert(shield.variables.cp_temporary_hp == 8 and shield.hitpoints == hp + 8,
        "Shield Lock must trigger after surviving without a reply")
    support.expire(1)
    assert(shield.variables.cp_temporary_hp == 8, "Shield Lock expired on the wrong side")
    jav:remove_modifications { id = "cp_test_force" }
    object(jav, "cp_test_buffer_hit", { tag.effect { apply_to = "attack", set_damage = 2, set_attacks = 1 } })
    force(jav, true)
    local hit = forecast(jav, shield).a_dmg
    assert(hit > 0 and hit < 8, "Expected the test strike to spend some, but not all, of the buffer")
    expect_strikes(attack(jav, shield, nil, -1).attacker, hit, 1, "Shield Lock buffer spend")
    assert(shield.variables.cp_temporary_hp == 8 - hit and shield.hitpoints == hp + 8 - hit)
    support.expire(2)
    assert(not shield.variables.cp_temporary_hp and shield.hitpoints == hp, "Shield Lock expiration changed base HP")
    attack(jav, shield, nil, -1)
    assert(not shield.variables.cp_temporary_hp, "Shield Lock triggered twice in one round")
    clear()

    jav = spawn("Javelineer", 1, at(), nil, "rework")
    shield = spawn("Shieldbearer", 2, at("s"), nil, "rework")
    buy(shield, "shield_lock", 4)
    -- Keep the Shield Lock mechanic but skip match-level hero respawn in this fixture.
    shield.variables.cp_hero = nil
    force(jav, true)
    shield.hitpoints = 1
    result = attack(jav, shield, nil, -1)
    assert(#result.attacker == 1 and not shield.valid, "Shield Lock rescued a defender that did not survive")
    clear()

    local foe = spawn("Vanguard", 1, at(), nil, "neutral")
    shield = spawn("Shieldbearer", 2, at("s"), nil, "rework")
    buy(shield, "shield_lock", 4)
    force(foe, false)
    force(shield, true)
    foe.hitpoints = 1
    hp = shield.hitpoints
    result = attack(foe, shield)
    assert(#result.defender == 1 and not foe.valid, "Shield Lock fixture did not kill the attacker on retaliation")
    assert(shield.variables.cp_temporary_hp == 8 and shield.hitpoints == hp + 8,
        "Shield Lock did not trigger after lethal retaliation")
    clear()

    local vanguard = spawn("Vanguard", 1, at(), nil, "rework")
    local enemy = spawn("Duelist", 2, at("s"), nil, "rework")
    buy(vanguard, "hold_ground", 4)
    force(vanguard, false)
    force(enemy, false)
    toughen(enemy)
    attack(vanguard, enemy)
    assert(not vanguard.variables.cp_temporary_hp, "Hold Ground triggered on a miss")
    vanguard:remove_modifications { id = "cp_test_force" }
    force(vanguard, true)
    local base = vanguard.hitpoints
    result = attack(vanguard, enemy)
    assert(#result.attacker > 1 and vanguard.variables.cp_temporary_hp == 8 and vanguard.hitpoints == base + 8)
    support.expire(1)
    assert(vanguard.hitpoints == base and not vanguard.variables.cp_temporary_hp)
    attack(vanguard, enemy)
    assert(not vanguard.variables.cp_temporary_hp, "Hold Ground triggered twice in one turn")
    clear()
end

local function check_winter_dread_radius()
    for rank = 1, 5 do
        for distance = 1, 4 do
            local attacker = spawn("Pyromancer", 1, at(), nil, "rework")
            local defender = spawn("Pyromancer", 2, at("s"), nil, "rework")
            for _, unit in ipairs { attacker, defender } do
                object(unit, "cp_test_dread_weapon", {
                    tag.effect { apply_to = "attack", set_damage = 20 },
                    tag.effect { apply_to = "resistance", replace = true, tag.resistance { fire = 100 } },
                })
                force(unit, true)
                toughen(unit)
            end
            local base = forecast(attacker, defender)
            assert(base.a_dmg == 20 and base.d_dmg == 20, "Expected neutral fire damage in Winter Dread fixture")
            local frost_a = at(table.unpack({ "n", "n", "n", "n" }, 1, distance))
            local frost_d = at(table.unpack({ "s", "s", "s", "s", "s" }, 1, distance + 1))
            spawn("Frostcaller", 2, frost_a, { winter_dread = rank }, "rework")
            spawn("Frostcaller", 1, frost_d, { winter_dread = rank }, "rework")
            local expected = 20
            if distance <= (rank == 5 and 3 or 1) then expected = 20 - (rank == 5 and 6 or rank) end
            local live = forecast(attacker, defender)
            local label = string.format("Winter Dread rank %d at distance %d", rank, distance)
            assert(live.a_dmg == expected and live.d_dmg == expected, label .. " forecast mismatch")
            local result = attack(attacker, defender)
            expect_strikes(result.attacker, expected, base.a_blows, label .. " on offense")
            expect_strikes(result.defender, expected, base.d_blows, label .. " on retaliation")
            clear()
        end
    end
end

local function check_harrier_move_budget()
    for _, remaining in ipairs { 0, 5 } do
        local archer = spawn("Archer", 1, at(), nil, "rework")
        local enemy = spawn("Archer", 2, at("s"), nil, "rework")
        equip(archer, "harrier-bow")
        force(archer, true)
        force(enemy, false)
        toughen(enemy)
        archer.moves = remaining
        attack(archer, enemy)
        assert(enemy.valid and archer.moves == 0, "Harrier Bow restored movement without a kill")
        enemy.hitpoints = 1
        archer.moves = remaining
        attack(archer, enemy)
        assert(not enemy.valid and archer.moves == 4 and archer.attacks_left == 0,
            "Harrier Bow did not set its exact four-move budget after a kill")
        clear()
    end
    local rider = spawn("Rider", 1, at(), nil, "rework")
    local enemy = spawn("CP_NE_Creep_0", 8, at("s"), nil, "creep")
    buy(rider, "momentum", 5)
    equip(rider, "harrier-bow")
    force(rider, true)
    enemy.hitpoints = 1
    attack(rider, enemy)
    assert(not enemy.valid and rider.moves == rider.max_moves and rider.attacks_left == 1,
        "Harrier Bow overrode Unbroken Charge")
    clear()
end

local function check_kite_move_budget()
    for rank = 1, 4 do
        local jav = spawn("Javelineer", 1, at(), nil, "rework")
        local enemy = spawn("Archer", 2, at("s"), nil, "rework")
        buy(jav, "kite", rank)
        equip(jav, "harrier-bow")
        force(jav, true)
        force(enemy, false)
        toughen(enemy)
        for _, remaining in ipairs { 0, jav.max_moves } do
            jav.moves = remaining
            attack(jav, enemy)
            assert(enemy.valid and jav.moves == rank and jav.attacks_left == 0,
                "Kite did not set its exact move budget after a nonlethal attack")
        end
        enemy.hitpoints = 1
        jav.moves = jav.max_moves
        attack(jav, enemy)
        assert(not enemy.valid and jav.moves == rank and jav.attacks_left == 0,
            "Harrier Bow replaced Kite's ranked budget on a kill")
        clear()
    end
end

local function check_pinpoint_throw()
    local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
    for rank = 1, 4 do
        local jav = spawn("Javelineer", 1, at(), nil, "rework")
        buy(jav, "pinpoint_throw", rank)
        local enemy = spawn("Pyromancer", 8, at("s"), nil, "rework")
        combat.refresh_rework_control(1)
        assert(not jav.variables.cp_pinpoint_ready, "Adjacent enemy did not prevent Pinpoint Throw")
        local base = forecast(jav, enemy).a_cth
        local far = at("s", "s")
        units.to_map(enemy, far.x, far.y)
        combat.refresh_rework_control(1)
        assert(jav.variables.cp_pinpoint_ready, "Pinpoint Throw did not arm without adjacent enemies")
        local near = at("s")
        units.to_map(enemy, near.x, near.y)
        assert(forecast(jav, enemy).a_cth == base + 5 * rank, "Pinpoint Throw forecast bonus mismatch")
        local defense = forecast(enemy, jav).d_cth
        combat.end_rework_control(1)
        assert(not jav.variables.cp_pinpoint_ready and forecast(jav, enemy).a_cth == base)
        assert(forecast(enemy, jav).d_cth == defense, "Pinpoint Throw also affected retaliation")
        jav.variables.cp_pinpoint_ready = true
        force(jav, rank % 2 == 0)
        force(enemy, false)
        toughen(enemy)
        local result = attack(jav, enemy, function(role)
            if role == "attacker" then
                assert(not jav.variables.cp_pinpoint_ready, "Pinpoint Throw persisted after landing a strike")
            end
        end)
        assert((#result.attacker > 0) == (rank % 2 == 0), "Pinpoint Throw fixture did not force the expected result")
        assert(not jav.variables.cp_pinpoint_ready, "Pinpoint Throw persisted after combat")
        jav.variables.cp_pinpoint_ready = true
        attack(enemy, jav)
        assert(not jav.variables.cp_pinpoint_ready, "Defensive combat did not consume Pinpoint Throw")
        clear()
    end
end

local function check_sweeping_spear()
    local directions = { "n", "ne", "se", "s", "sw", "nw" }
    for i, forward in ipairs(directions) do
        local source = spawn("Vanguard", 1, at(), nil, "rework")
        local primary = spawn("Vanguard", 2, at(forward), nil, "rework")
        local flank = spawn("Pyromancer", 2, at(directions[i % 6 + 1]), nil, "rework")
        local tower = spawn("CP_Outer_Tower", 8, at(directions[(i - 2) % 6 + 1]), nil, "neutral")
        local rear = spawn("Pyromancer", 2, at(directions[(i + 2) % 6 + 1]), nil, "rework")
        buy(source, "sweeping_spear", 4)
        force(source, true)
        force(primary, true)
        for _, unit in ipairs(placed) do toughen(unit) end
        assert(#attack(source, primary, nil, -1).attacker > 0)
        assert(flank.hitpoints < 400 and tower.hitpoints == 400 and rear.hitpoints == 400,
            "Sweeping Spear hit outside its flanks or damaged a structure when facing " .. forward)
        local hp = flank.hitpoints
        assert(#attack(primary, source).defender > 0 and flank.hitpoints == hp and tower.hitpoints == 400,
            "Sweeping Spear triggered on retaliation")
        clear()
    end
end

local function check_aftershock()
    local shield = spawn("Shieldbearer", 1, at(), nil, "rework")
    local target = spawn("Pyromancer", 2, at("s"), nil, "rework")
    local overlap = spawn("Pyromancer", 2, at("se"), nil, "rework")
    local near_source = spawn("Pyromancer", 2, at("n"), nil, "rework")
    local near_target = spawn("Pyromancer", 2, at("s", "s"), nil, "rework")
    local ring_two = spawn("Pyromancer", 2, at("s", "s", "s"), nil, "rework")
    local ring_three = spawn("Pyromancer", 2, at("s", "s", "s", "s"), nil, "rework")
    local outside = spawn("Pyromancer", 2, at("s", "s", "s", "s", "s"), nil, "rework")
    local tower = spawn("CP_Outer_Tower", 8, at("sw"), nil, "neutral")
    buy(shield, "guard_aura", 2)
    for _ = 1, 2 do
        buy(shield, "heavy_footing", 1)
        buy(shield, "guard_aura", 1)
    end
    object(shield, "cp_test_wave_damage", { tag.effect { apply_to = "attack", set_damage = 24, set_attacks = 1 } })
    force(shield, true)
    local ranks = { { 0, 0, 0 }, { 6, 0, 0 }, { 12, 0, 0 }, { 12, 6, 0 }, { 12, 6, 3 }, { 24, 12, 6 } }
    for i, losses in ipairs(ranks) do
        if i > 1 then buy(shield, "aftershock", 1) end
        for _, unit in ipairs(placed) do toughen(unit) end
        expect_strikes(attack(shield, target, nil, -1).attacker, 24, 1, "Aftershock launch")
        assert(target.hitpoints == 376 and overlap.hitpoints == 400 - losses[1],
            "Aftershock hit the primary twice or stacked the two waves")
        assert(near_source.hitpoints == 400 - losses[1] and near_target.hitpoints == 400 - losses[1],
            "Aftershock did not launch from both hexes")
        assert(ring_two.hitpoints == 400 - losses[2] and ring_three.hitpoints == 400 - losses[3]
            and outside.hitpoints == 400, "Aftershock used the wrong radius or falloff")
        assert(tower.hitpoints == 400, "Aftershock damaged a structure")
    end
    clear()
end

local function check_aftershock_shock()
    local source = spawn("Shieldbearer", 1, at(), nil, "rework")
    local primary = spawn("Pyromancer", 2, at("s"), nil, "neutral")
    local inner = spawn("Pyromancer", 2, at("n"), nil, "rework")
    local outer = spawn("Pyromancer", 2, at("s", "s", "s"), nil, "rework")
    buy(source, "guard_aura", 2)
    for _ = 1, 2 do
        buy(source, "heavy_footing", 1)
        buy(source, "guard_aura", 1)
    end
    buy(source, "aftershock", 5)
    object(source, "cp_test_shock_wave_strikes", { tag.effect { apply_to = "attack", set_damage = 24, set_attacks = 2 } })
    object(primary, "cp_test_shock_wave_resistance", {
        tag.effect { apply_to = "resistance", replace = true, tag.resistance { impact = 50 } },
    })
    force(source, true)
    for rider = 1, 2 do
        buy(source, "shock", rider)
        for _, unit in ipairs(placed) do toughen(unit) end
        -- The rank-3 boosted hit kills the primary. Its wave still uses the unboosted hit.
        if rider == 2 then primary.hitpoints = 26 end
        local result = attack(source, primary, function(role, strike)
            if role ~= "attacker" then return end
            local bonus = strike == 2 and rider or 0
            assert(inner.hitpoints == 400 - 24 * strike - bonus and outer.hitpoints == 400 - 12 * strike - bonus,
                "Aftershock must scale the unboosted hit, then add only the flat Shock bonus")
        end, -1)
        assert(#result.attacker == 2 and result.attacker[1] == 12 and result.attacker[2] == 12 + rider,
            "Shock must still boost the second direct strike against the resistant primary")
        assert((not not primary.valid) == (rider == 1), "Expected a native kill in the rank-3 Shock fixture only")
    end
    clear()
end

local function check_revised_critical_strike()
    for _, initiating in ipairs { true, false } do
        local duelist = spawn("Duelist", initiating and 1 or 2, at(), nil, "rework")
        local target = spawn("CP_NE_Creep_2", initiating and 2 or 1, at("s"), nil, "creep")
        local a, d = duelist, target
        if not initiating then a, d = d, a end
        object(duelist, "cp_test_one_critical_strike", { tag.effect { apply_to = "attack", set_attacks = 1 } })
        force(duelist, true)
        force(target, false)
        local damage = forecast(a, d)[initiating and "a_dmg" or "d_dmg"]
        local function strike(roll)
            local random, rolls = mathx.random, 0
            mathx.random = function(limit)
                assert(limit == 100, "Unexpected random call in Critical Strike fixture")
                rolls = rolls + 1
                return roll
            end
            local create_animator, floating_text = units.create_animator, wesnoth.wml_actions.floating_text
            local get_viewing_side = wesnoth.interface.get_viewing_side
            wesnoth.interface.get_viewing_side = function() return 0, true end
            local pulse, extra, lethal
            units.create_animator = function()
                local animator = create_animator()
                return {
                    add = function(_, unit, flag, hit, opts)
                        if flag == "cp_critical_pulse" then pulse = tostring(opts.text) end
                        if flag == "cp_critical_extra" then
                            assert(table.concat(opts.color, ",") == "255,104,79", "Critical damage is not red")
                            extra = tostring(opts.text)
                        end
                        animator:add(unit, flag, hit, opts)
                    end,
                    run = function() animator:run() end,
                }
            end
            wesnoth.wml_actions.floating_text = function(cfg)
                local text = tostring(cfg.text)
                if text:find("Critical", 1, true) then lethal = text end
                floating_text(cfg)
            end
            local ok, result = pcall(attack, a, d)
            mathx.random = random
            units.create_animator, wesnoth.wml_actions.floating_text = create_animator, floating_text
            wesnoth.interface.get_viewing_side = get_viewing_side
            assert(ok, result)
            assert(rolls == 1, "A successful saber strike did not roll exactly once")
            assert(#(initiating and result.attacker or result.defender) == 1, "Critical Strike fixture did not land one hit")
            return pulse, extra, lethal
        end
        for rank = 1, 4 do
            buy(duelist, "critical_strike", 1)
            toughen(target)
            assert(not strike(10 * rank + 1), "Critical Strike showed a pulse above its rank chance")
            assert(target.hitpoints == 400 - damage, "Critical Strike triggered above its rank chance")
            toughen(target)
            local pulse, extra = strike(10 * rank)
            assert(pulse == "Critical x2!" and extra == string.format("-%d extra", damage),
                string.format("Wrong critical extra for %s damage: %s / %s", damage, tostring(pulse), tostring(extra)))
            assert(target.hitpoints == 400 - 2 * damage, "Critical Strike did not double damage at its rank chance")
        end
        duelist.experience = 0
        local side = wesnoth.sides[duelist.side]
        local gold = side.gold
        target.hitpoints = damage + 1
        local pulse, extra = strike(1)
        side.gold = gold
        assert(pulse == "Critical x2!" and extra == "-1 extra", "Bonus-lethal critical damage was not capped by remaining HP")
        assert(not target.valid and duelist.experience == 4, "Bonus-lethal Critical Strike did not award creep kill XP once")

        target = spawn("Vanguard", initiating and 2 or 1, at("s"), nil, "neutral")
        force(target, false)
        if initiating then d = target else a = target end
        duelist.experience = 0
        target.hitpoints = damage - 1
        local _, extra_on_kill, lethal = strike(1)
        assert(lethal == "Critical!" and not extra_on_kill, "Native lethal strike showed extra critical damage")
        assert(not target.valid and duelist.experience == progression.kill_xp(1),
            "Native lethal Critical Strike did not award normal kill XP once")
        clear()
    end
end

local function check_guiding_light()
    local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
    for _, hits in ipairs { true, false } do
        local light = spawn("Lightkeeper", 1, at("n"), nil, "rework")
        local ally = spawn("Archer", 1, at("s"), nil, "rework")
        local target = hits and spawn("Pyromancer", 2, at(), nil, "rework")
            or spawn("CP_NE_Creep_0", 8, at(), nil, "creep")
        buy(light, "guiding_light", 4)
        force(target, false)
        force(light, false)
        toughen(target)
        assert(#attack(light, target).attacker == 0 and not target.variables.cp_guiding_side,
            "Lightkeeper marked the target without a hit")
        light:remove_modifications { id = "cp_test_force" }
        force(light, true)
        local base = forecast(ally, target).a_cth
        local function mark()
            local result = attack(light, target, function(role, strike)
                if role == "attacker" and strike == 1 then
                    assert(target.variables.cp_guiding_source == light.id and target.variables.cp_guiding_bonus == 20,
                        "First native Lightkeeper hit did not apply Guiding Light")
                end
            end)
            assert(#result.attacker > 0 and target.variables.cp_guiding_side == 1)
        end
        mark()
        assert(forecast(ally, target).a_cth == math.max(base, math.min(90, base + 20)),
            "Guiding Light gave the wrong accuracy bonus")
        if hits then
            -- Only the first strike should hit: consuming the mark removes this test bonus.
            specials(ally, "cp_test_guiding_hit", { tag.chance_to_hit {
                id = "cp_test_guiding_hit", value = "(if(defender.wml_vars.cp_guiding_side, 100, 0))",
            } })
        else
            force(ally, false)
        end
        local result = attack(ally, target, function(role)
            if role == "attacker" then
                assert(not target.variables.cp_guiding_side, "A hit did not consume Guiding Light before the next strike")
            end
        end)
        assert(#result.attacker == (hits and 1 or 0) and not target.variables.cp_guiding_side,
            "Guiding Light did not expire after the first allied strike")

        mark()
        combat.refresh_rework_control(target.side)
        assert(target.variables.cp_guiding_side == 1, "Guiding Light expired on the recipient's side")
        combat.refresh_rework_control(light.side)
        assert(not target.variables.cp_guiding_source and not target.variables.cp_guiding_side
            and not target.variables.cp_guiding_bonus, "Guiding Light did not expire on the caster's side")
        clear()
    end
end

local function check_riposte()
    local a = spawn("Duelist", 1, at())
    local d = spawn("Vanguard", 2, at("s"))
    progression.initialize(a, true)
    a.experience = 10
    assert(progression.purchase(a, "riposte"))
    force(a, true)
    force(d, false)
    toughen(a)
    toughen(d)
    local initial = forecast(a, d).a_dmg
    local result = attack(a, d, function(side, i)
        if side == "attacker" and i == 1 then assert(a.variables.cp_riposte_pending, "Riposte did not register a pending reply") end
        if side == "attacker" and i == 2 then assert(a.variables.cp_riposte_damage, "Riposte did not record the missed reply") end
    end)
    assert(#result.attacker >= 3, "Riposte fixture needs at least three strikes")
    for i, dealt in ipairs(result.attacker) do
        assert(dealt == initial + i - 1, string.format("Riposte strike %d: base %d, strikes %s", i, initial,
            table.concat(result.attacker, ",")))
    end
    assert(not a.variables.cp_riposte_damage)
    clear()
end

local function check_coverage_radii()
    local overlay = wesnoth.require("~add-ons/wesnoth-crownstone/lua/aura_overlay.lua")
    local cases = {
        { "General", "rework", { grand_rally = 5 }, 0, 0 },
        { "General", "rework", { leadership = 1 }, 1, 0 },
        { "General", "rework", { grand_rally = 2, formation = 1 }, 2, 0 },
        { "General", "rework", { grand_rally = 5, good_fortune = 1 }, 5, 0 },
        { "General", "legacy", {}, 1, 0 },
        { "General", "legacy", { grand_rally = 1 }, 3, 0 },
        { "Shieldbearer", "rework", { guard_aura = 2 }, 1, 0 },
        { "Shieldbearer", "legacy", { guard_aura = 2 }, 1, 0 },
        { "Vanguard", "rework", { intercept = 2 }, 1, 0 },
        { "Vanguard", "legacy", {}, 0, 0 },
        { "Frostcaller", "rework", { rime_armor = 1, winter_dread = 4 }, 1, 1 },
        { "Frostcaller", "rework", { winter_dread = 5 }, 0, 3 },
        { "Frostcaller", "legacy", { sanctuary = 1, winter_dread = 3 }, 1, 2 },
        { "Lightkeeper", "rework", { beacon = 1, blinding_light = 5 }, 1, 3 },
        { "Lightkeeper", "legacy", { sanctuary = 1, blinding_light = 2 }, 1, 1 },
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
        local name, mode, ranks, ally_radius, enemy_radius = table.unpack(case)
        local source = spawn(name, 1, at(), ranks, mode)
        local ally, enemy = overlay.radii(source)
        assert(ally == ally_radius and enemy == enemy_radius, "Coverage radius differs for " .. name .. " " .. mode)
        assert(not applied(source), "An aura covers its source")
        for distance = 1, 5 do
            local path = {}
            for i = 1, distance do path[i] = "n" end
            local hex = at(table.unpack(path))
            for side = 1, 2 do
                local recipient = spawn("Duelist", side, hex, nil, "rework")
                assert(applied(recipient) == (distance <= (side == 1 and ally or enemy)),
                    "Coverage and combat differ for " .. name .. " " .. mode .. " at distance " .. distance)
                recipient:erase()
            end
        end
        clear()
    end
end

local function check_inspect_aura_visibility()
    local a = spawn("Vanguard", 1, at(), nil, "rework")
    local d = spawn("Vanguard", 2, at("s"), nil, "rework")
    local guard = spawn("Shieldbearer", 2, at("s", "s"), { guard_aura = 4 }, "rework")
    local strong = spawn("Frostcaller", 2, at("n", "n", "n"), { winter_dread = 5 }, "rework")
    local weak = spawn("Frostcaller", 2, at("ne"), { winter_dread = 2 }, "rework")
    local general = spawn("General", 1, at("nw"), { leadership = 3, good_fortune = 2 }, "rework")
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
        assert(values.dread == expected and values.defense_dread == expected)
        assert(values.leadership == 15 and values.defense_leadership == 15)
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
    wesnoth.wml_actions.teleport { x = at("n", "n", "n", "n").x, y = at("n", "n", "n", "n").y,
        clear_shroud = false, tag.filter { id = strong.id } }
    local origin = at("n", "n", "n")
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
        local a = spawn("Vanguard", 1, at(), nil, "rework")
        local d = spawn("Vanguard", 2, at("s"), nil, "rework")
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
        a = spawn("Vanguard", 1, at(), nil, "rework")
        d = spawn("Vanguard", 2, at("s"), nil, "rework")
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
        a = spawn("Vanguard", 1, at(), nil, "rework")
        d = spawn("CP_NE_Creep_0", 8, at("s"), nil, "creep")
        set_level(a, level)
        toughen(d)
        local xp = a.experience
        attack(a, d)
        assert(d.experience == tier and a.experience == xp, "Creep fight XP changed")
        clear()
    end

    -- Item critical hits kill inside the hit event. They must pay the same XP.
    local a = spawn("Duelist", 1, at(), nil, "rework")
    local d = spawn("Vanguard", 2, at("s"), nil, "rework")
    a.variables.cp_shop_inventory = { slot1 = "cp254-crownbreaker", slot2 = "cp254-crownbreaker", slot3 = "cp254-crownbreaker" }
    shop_effects.refresh(a)
    set_level(a, 0)
    set_level(d, 20)
    force(a, true)
    force(d, false)
    d.hitpoints = forecast(a, d).a_dmg + 1
    attack(a, d)
    assert(not d.valid and a.experience == 24, "Level 20 critical kill paid " .. a.experience .. " XP")
    clear()

    local walker = spawn("Vanguard", 1, at("n", "n"), nil, "rework")
    local blocker = spawn("Vanguard", 2, at(), nil, "rework")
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

    -- A save from before the level change shows the hero level as soon as it loads.
    local saved = wesnoth.units.find_on_map { side = 1, canrecruit = true }[1]
    local rank, native = saved.variables.cp_hero_rank, saved.level
    saved.variables.cp_hero_rank, saved.level = 6, 1
    wesnoth.game_events.fire("preload")
    assert(saved.level == 6, "Loading an older save kept the former level")
    saved.variables.cp_hero_rank, saved.level = rank, native
end

-- The unit panel lists each named special. Stacked items must give one line.
local function check_unique_special_names()
    local catalog = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop_catalog.lua")
    local unit = spawn("Duelist", 1, at(), nil, "rework")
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
    local unit = spawn("Vanguard", 1, at(), nil, "rework")
    local healers = {
        spawn("Lightkeeper", 3, at("n"), { radiant_mend = 1 }, "rework"),
        spawn("Frostcaller", 5, at("ne"), { frost_mend = 2 }, "rework"),
        spawn("Frostcaller", 5, at("nw"), { frost_mend = 3 }, "rework"),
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
    local unit = spawn("Vanguard", 1, at(), nil, "rework")
    local healer = spawn("Lightkeeper", 3, at("n"), { radiant_mend = 3 }, "rework")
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
        assert(#shop_effects.recovery_sources(unit) == 1, "Stacked items must share one regen line")
        local total = 3 + dressing + 2 + 6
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
        -- An adjacent cleanse removes Burn before it ticks, so safe recovery continues.
        healer.variables.cp_upgrade_radiant_mend = 4
        text = read()
        assert(text:find("Health regen: +" .. 3 + dressing + 2 + 8 .. " HP at the start of its turn", 1, true)
            and text:find("+3 HP: Safe Recovery 3.", 1, true), "The regen preview ignored a cleanse: " .. text)
        healer.variables.cp_upgrade_radiant_mend = 3
        text, icons = read()
        assert(icons == 2 and text:find("Ember Brand: -5 HP", 1, true) and text:find("Turns left: 2", 1, true)
            and text:find("+0 HP: Safe Recovery 0. Gives", 1, true) and not text:find("No safe recovery", 1, true)
            and text:find("Health regen: +8 HP", 1, true), "Wrong Burn status: " .. text)
        -- The fountain adds to every other source, also when damage stops safe recovery.
        local fountain = wesnoth.current.map.special_locations.sw_fountain
        local x, y = wesnoth.paths.find_vacant_hex(fountain[1], fountain[2], unit)
        wesnoth.units.extract(unit)
        wesnoth.units.to_map(unit, x, y)
        text = read()
        assert(text:find("Health regen: +12 HP", 1, true) and text:find("+0 HP: Safe Recovery 0. Gives", 1, true)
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
        assert(text:find("Health regen: +" .. 8 + dressing + 2 + 10 .. " HP", 1, true)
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
    local unit = spawn("Vanguard", 1, at(), nil, "rework")
    local others = {
        spawn("General", 1, at("nw"), { leadership = 3, good_fortune = 2 }, "rework"),
        spawn("Shieldbearer", 1, at("ne"), { guard_aura = 3 }, "rework"),
        spawn("Frostcaller", 2, at("n"), { winter_dread = 2 }, "rework"),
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
        wesnoth.game_events.fire("preload")
        assert(not table.concat(hero.overlays, ","):find("items/", 1, true), "An older save kept item icons on the map")
    end)
    interface.get_displayed_unit, interface.get_viewing_side = displayed, viewing
    assert(ok, err)
    clear()
end

return function()
    center = free_center(6)
    record_events()
    check_aura_parity()
    check_full_combat()
    check_move_and_attack()
    check_creep_damage()
    check_snapshot_frozen()
    check_accuracy_limits()
    check_revised_aimed_shot()
    check_item_damage()
    check_replacement_damage_scope()
    check_replacement_forecast()
    check_item_critical_and_drain()
    check_conditional_specials()
    check_secondary_damage()
    check_ghost_step_movement()
    check_rider_kill_chain()
    check_lance_charge()
    check_combat_buffers()
    check_winter_dread_radius()
    check_pinpoint_throw()
    check_guiding_light()
    check_riposte()
    check_sweeping_spear()
    check_martial_splash_labels()
    check_aftershock()
    check_aftershock_shock()
    check_revised_critical_strike()
    check_revised_killing_frenzy()
    check_revised_damage_reduction()
    check_heavy_footing()
    check_anchor_guard()
    check_revised_javelin_fan()
    check_javelin_fan_skips_misses()
    check_quiver_item_fan()
    check_cold_snap_fan_order()
    check_frozen_crossing_refunds()
    check_harrier_move_budget()
    check_kite_move_budget()
    check_revised_set_javelin()
    check_chain_arrow()
    check_ember_brand()
    check_backdraft()
    check_revised_fireburst()
    check_fireburst_brand_limit()
    check_revised_cinderfield()
    check_revised_streaks()
    check_revised_woodcraft()
    check_quiet_draw()
    check_weapon_upgrade_steps()
    check_coverage_radii()
    check_level_rewards()
    check_unique_special_names()
    check_health_status()
    check_stacked_mend()
    check_hero_effect_icons()
    check_inspect_attributes()
    check_inspect_aura_visibility()
    for _, id in ipairs(EVENTS) do wesnoth.game_events.remove(id) end
end
