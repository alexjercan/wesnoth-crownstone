local units, actions, tag = wesnoth.units, wesnoth.wml_actions, wml.tag
local state = wml.variables
local scoreboard = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/scoreboard.lua")
local scoreboard_ui_test = wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/scoreboard_ui.lua")
local kill_feed_test = wesnoth.dofile("~add-ons/wesnoth-crownstone/tests/kill_feed.lua")
local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local shop = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop.lua")
local shop_effects = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local support = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_rework_support.lua")

local function hero(side)
    return assert(units.find_on_map { side = side, canrecruit = true }[1])
end

local function row(side)
    for _, entry in ipairs(scoreboard.team_rows(side)) do
        if entry.side == side then return entry end
    end
    error("Missing scoreboard row for side " .. side)
end

local function check(side, kills, deaths, assists, last_hits)
    local value = row(side)
    assert(value.kills == kills and value.deaths == deaths and value.assists == assists and value.last_hits == last_hits,
        string.format("Slot %d: expected %d/%d/%d/%d, got %d/%d/%d/%d", side, kills, deaths, assists, last_hits,
            value.kills, value.deaths, value.assists, value.last_hits))
end

local function force_weapon(unit, hits)
    local chance = { id = "cp_test_strike" }
    chance[hits and "add" or "sub"] = 100
    unit:add_modification("object", { id = "cp_test_weapon", tag.effect { apply_to = "attack",
        set_range = "melee", set_attacks = 1, set_damage = 10,
        tag.set_specials { mode = "append", tag.chance_to_hit(chance) } } })
end

local function free(unit, hex)
    return wesnoth.current.map:on_board(hex.x, hex.y) and not units.get(hex.x, hex.y)
        and unit:movement_on(wesnoth.current.map[hex]) <= unit.max_moves
end

local function free_neighbors(unit, hex)
    local count = 0
    for _, near in ipairs(wesnoth.map.find { x = hex.x, y = hex.y, radius = 1 }) do
        if (near.x ~= hex.x or near.y ~= hex.y) and free(unit, near) then count = count + 1 end
    end
    return count
end

-- The base courts have walled corners, and some tests put more units around
-- a placed unit. Use the most open free hex.
local function place_near(unit, x, y, radius)
    local best, open = nil, -1
    for _, hex in ipairs(wesnoth.map.find { x = x, y = y, radius = radius }) do
        local count = free(unit, hex) and free_neighbors(unit, hex) or -1
        if count > open then best, open = hex, count end
    end
    assert(best and open >= 0, "No free test hex")
    units.to_map(unit, best.x, best.y)
end

local function pair(a, d, slot)
    local home = wesnoth.current.map.special_locations[slot or "1"]
    place_near(a, home.x, home.y, 3)
    place_near(d, a.x, a.y, 1)
end

local function attack(a, d)
    assert(a.side == wesnoth.current.side)
    a.attacks_left = 1
    wesnoth.sync.invoke_command("attack", { weapon = 0, defender_weapon = 0,
        tag.source { x = a.x, y = a.y }, tag.destination { x = d.x, y = d.y } })
end

local function creep(side)
    local team = side == 7 and "SW" or "NE"
    local unit = units.create { type = "CP_" .. team .. "_Creep_0", side = side, random_traits = false }
    unit.variables.cp_lane = "north"
    return unit
end

local function kill(victim, killer)
    actions.kill { id = victim.id, fire_event = true, killer and tag.secondary_unit { id = killer.id } }
end

local function check_shop_replay()
    local a = units.create { type = "CP_Hero_Vanguard", side = 1, canrecruit = true, random_traits = false }
    local d = units.create { type = "CP_Hero_Shieldbearer", side = 2, random_traits = false }
    a.variables.cp_hero = true
    progression.initialize(a)
    local side, home = wesnoth.sides[1], wesnoth.current.map.special_locations.sw_fountain
    local gold = side.gold
    place_near(a, home.x, home.y, 2)
    side.gold = 206
    assert(shop.apply(a.id, "cp254-crownbreaker"))
    assert(shop.apply(a.id, "cp254-keen-fang"))
    assert(side.gold == 4 and shop.inventory(a)[2] == "cp254-keen-fang")
    assert(shop.sell(a.id, 2, "cp254-keen-fang") and side.gold == 20)
    shop_effects.refresh(a)
    force_weapon(a, true)
    force_weapon(d, false)
    pair(a, d)
    local _, _, weapon = wesnoth.simulate_combat(a, 1, d, 1)
    local outcomes = {}
    for i = 1, 8 do
        a.experience, d.hitpoints = 0, d.max_hitpoints
        attack(a, d)
        local lost = d.max_hitpoints - d.hitpoints
        assert(lost == weapon.damage or lost == 2 * weapon.damage, "Invalid item critical damage")
        outcomes[i] = lost
    end
    wesnoth.log("warn", "Crownstone shop replay strikes: " .. table.concat(outcomes, ","))
    a:erase()
    d:erase()
    side.gold = gold
end

local function check_chain_replay()
    local center
    for _, hex in ipairs(wesnoth.map.find {}) do
        if hex.x > 3 and hex.y > 3 and hex.x < 38 and hex.y < 38
            and #units.find_on_map { x = hex.x, y = hex.y, radius = 3 } == 0 then
            center = hex
            break
        end
    end
    assert(center, "No clear hex for Chain Arrow replay")
    local archer = units.create { type = "CP_Hero_Archer", side = 1, random_traits = false }
    archer.variables.cp_hero = true
    progression.initialize(archer, true)
    for i, branch in ipairs { "aimed_shot", "steady_aim", "aimed_shot", "steady_aim", "chain_arrow", "aimed_shot",
        "chain_arrow", "aimed_shot", "chain_arrow", "woodcraft", "chain_arrow", "woodcraft", "chain_arrow" } do
        archer.experience = progression.cost(progression.hero_rank(archer))
        assert(progression.purchase(archer, branch), "Cannot purchase " .. branch .. " at step " .. i)
    end
    force_weapon(archer, true)
    units.to_map(archer, center.x, center.y)
    local function target_at(loc)
        local target = creep(8)
        target:add_modification("object", { tag.effect { apply_to = "hitpoints", increase_total = 100, heal_full = true },
            tag.effect { apply_to = "resistance", replace = true, tag.resistance { pierce = 100 } } })
        units.to_map(target, loc.x, loc.y)
        return target
    end
    local primary_hex = wesnoth.map.get_direction(center.x, center.y, "s")
    local primary = target_at(primary_hex)
    local step = wesnoth.map.get_direction(primary_hex.x, primary_hex.y, "s")
    local distant = target_at(wesnoth.map.get_direction(step.x, step.y, "s"))
    local _, _, weapon = wesnoth.simulate_combat(archer, 1, primary, nil)
    attack(archer, primary)
    assert(primary.max_hitpoints - primary.hitpoints == weapon.damage and distant.hitpoints == distant.max_hitpoints,
        "Chain Arrow hopped when the only other enemy was two hexes away")

    distant:erase()
    primary.hitpoints = primary.max_hitpoints
    local targets = { primary, target_at(wesnoth.map.get_direction(center.x, center.y, "se")),
        target_at(wesnoth.map.get_direction(center.x, center.y, "sw")) }
    attack(archer, primary)
    -- Each bounce keeps 70% of the previous raw damage, at least 1. The two side
    -- targets are not adjacent, so odd bounces hit a random side target and even
    -- bounces return to the primary target.
    local primary_expected, side_expected, raw = 0, 0, weapon.damage
    for hop = 1, 10 do
        raw = math.max(1, raw * 7 // 10)
        if hop % 2 == 0 then
            primary_expected = primary_expected + raw
        else
            side_expected = side_expected + raw
        end
    end
    local losses = {}
    for i, target in ipairs(targets) do
        losses[i] = target.max_hitpoints - target.hitpoints - (i == 1 and weapon.damage or 0)
        target:erase()
    end
    assert(losses[1] == primary_expected and losses[2] + losses[3] == side_expected,
        "Chain Arrow did not deal ten decaying bounces: primary " .. losses[1] .. "/" .. primary_expected
        .. ", sides " .. (losses[2] + losses[3]) .. "/" .. side_expected)
    wesnoth.log("warn", "Crownstone Chain Arrow replay bounces: " .. table.concat(losses, ","))
    archer:erase()
end

local function check_drain_and_sale()
    local a, target = hero(1), creep(8)
    local player, home = wesnoth.sides[1], wesnoth.current.map.special_locations.sw_fountain
    local wallet, before = player.gold, row(1)
    if wesnoth.map.distance_between(a.x, a.y, home.x, home.y) > 2 then place_near(a, home.x, home.y, 2) end
    assert(shop.apply(a.id, "cp254-siphon-vial"))
    shop_effects.refresh(a)
    place_near(target, a.x, a.y, 1)
    force_weapon(target, true)
    target:add_modification("object", { tag.effect { apply_to = "hitpoints", increase_total = 100, heal_full = true } })
    target.status.undrainable = false
    a:add_modification("object", { id = "cp_test_drain_damage", tag.effect { apply_to = "attack", set_damage = 25 } })
    a.hitpoints = a.max_hitpoints - 1
    attack(a, target)
    assert(a.hitpoints < a.max_hitpoints and row(1).healing_done == before.healing_done + 1,
        "Native drain before a landed retaliation did not credit exactly the missing HP")
    assert(row(1).damage_taken - before.damage_taken == a.max_hitpoints - a.hitpoints)
    assert(row(1).hero_damage_dealt == before.hero_damage_dealt, "A strike against a creep counted as hero damage")
    target:remove_modifications { id = "cp_test_weapon" }
    force_weapon(target, false)
    a.hitpoints = a.max_hitpoints
    attack(a, target)
    assert(row(1).healing_done == before.healing_done + 1, "Drain credited overhealing")
    assert(shop.sell(a.id, 1, "cp254-siphon-vial") and player.gold == wallet - 16)
    assert(row(1).gold_earned == before.gold_earned, "Shop purchase or sale changed gold earned")
    a:remove_modifications { id = "cp_test_drain_damage" }
    shop_effects.refresh(a)
    target:erase()
end

-- A hero killed by a high-level attacker keeps its XP for the respawn.
local function check_attack_death_xp()
    local victim = hero(1)
    local killer = units.create { type = "CP_Hero_Archer", side = 2, random_traits = false }
    killer.variables.cp_hero = true
    progression.initialize(killer)
    killer.variables.cp_hero_rank = 20
    killer.level, killer.experience = 21, 0
    force_weapon(killer, true)
    place_near(killer, victim.x, victim.y, 3)
    place_near(victim, killer.x, killer.y, 1)
    victim.hitpoints, victim.experience = 1, 7
    local id, reward = victim.id, progression.kill_xp(progression.xp_level(victim))
    attack(killer, victim)
    assert(not units.get(id), "The attack fixture did not kill the hero")
    assert(state["cp_respawn_1.unit.experience"] == 7, "Attack death changed the dead hero's XP: "
        .. tostring(state["cp_respawn_1.unit.experience"]))
    assert(killer.experience == reward,
        "Attack kill paid the wrong XP: " .. killer.experience)
end

-- A hero kill of a camp creep pays the camp gold and XP, counts as a last hit,
-- and adds no log line. Camp creep damage stops hero recovery.
local function check_camp_rewards(side)
    local killer = hero(side)
    local log_size = #wml.array_access.get("cp_match_log")
    for _, case in ipairs { { "CP_Camp_Wolf", 3, 4 }, { "CP_Camp_Gryphon", 8, 8 } } do
        local camp = units.create { type = case[1], side = 9, random_traits = false }
        camp.variables.cp_lane, camp.variables.cp_camp = "camp", "camp_test_" .. case[1]
        force_weapon(killer, true)
        force_weapon(camp, true)
        local home = wesnoth.current.map.special_locations[tostring(side)]
        place_near(killer, home.x, home.y, 2)
        -- Camp creeps have no moves, so place by the killer's movement.
        local spot
        for x, y in wesnoth.map.iter_adjacent(wesnoth.current.map, killer.x, killer.y) do
            if not spot and free(killer, { x = x, y = y }) then spot = { x, y } end
        end
        units.to_map(camp, assert(spot, "No free camp test hex")[1], spot[2])
        killer.hitpoints, killer.variables.cp_took_damage = killer.max_hitpoints, nil
        attack(killer, camp)
        assert(units.get(camp.id) and killer.variables.cp_took_damage,
            "Camp creep retaliation did not stop hero recovery: " .. case[1])
        -- Start from 0 XP so that the kill cannot buy a rank.
        killer.experience = 0
        local gold, xp, hits = wesnoth.sides[side].gold, killer.experience, row(side).last_hits
        camp.hitpoints = 1
        local id = camp.id
        attack(killer, camp)
        assert(not units.get(id), "The camp fixture did not die: " .. case[1])
        local bonus = shop_effects.creep_gold(killer)
        assert(wesnoth.sides[side].gold == gold + case[2] + bonus,
            string.format("%s paid %d gold", case[1], wesnoth.sides[side].gold - gold))
        assert(killer.experience == xp + case[3], string.format("%s paid %d XP", case[1], killer.experience - xp))
        assert(row(side).last_hits == hits + 1, "A camp kill did not count as a last hit: " .. case[1])
        killer:remove_modifications { id = "cp_test_weapon" }
    end
    assert(#wml.array_access.get("cp_match_log") == log_size, "A camp kill added a log line")
end

-- Slot 2 waits to respawn after it hit the victim. Slot 4 only supported slot 2.
local function check_team_kill_assists()
    local now = wesnoth.current.turn * 8 + wesnoth.current.side
    local victim, helper = hero(3), hero(4)
    local southwest, northeast = creep(7), creep(8)
    place_near(southwest, helper.x, helper.y, 3)
    place_near(northeast, victim.x, victim.y, 3)
    for level, gold in pairs { [0] = 4, [1] = 8, [8] = 36, [9] = 40, [10] = 44, [19] = 80, [20] = 84, [21] = 88 } do
        victim.variables.cp_hero_rank = level
        assert(progression.hero_bounty(victim) == gold, "Wrong hero bounty at level " .. level)
    end
    victim.variables.cp_hero_rank = 0 -- The pool is 1 gold. The first helper gets it.
    state["cp_scoreboard.hits_3"] = nil
    state["cp_scoreboard.hits_3.slot_2"] = now - 8
    state["cp_scoreboard.support_2.slot_4"] = now
    local before = { [2] = row(2), [4] = row(4) }
    local gold2, gold4, xp4 = wesnoth.sides[2].gold, wesnoth.sides[4].gold, helper.experience
    local xp2 = assert(state["cp_respawn_2.unit.experience"], "Slot 2 must wait to respawn")
    local pool = progression.kill_xp(progression.xp_level(victim)) // 2
    local kills = scoreboard.team_kills(2)
    kill(victim, northeast)
    assert(scoreboard.team_kills(2) == kills + 1, "A helped creep kill did not count once")
    for slot, old in pairs(before) do
        assert(row(slot).assists == old.assists + 1 and row(slot).kills == old.kills, "Wrong team kill credit for slot " .. slot)
    end
    assert(wesnoth.sides[2].gold == gold2 + 1 and wesnoth.sides[4].gold == gold4, "Wrong team kill gold shares")
    assert(state["cp_respawn_2.unit.experience"] == xp2 + pool - pool // 2 and helper.experience == xp4 + pool // 2,
        "A helper that waits to respawn lost its team kill XP")

    -- An expired hit gives no assist. The kill still counts.
    state["cp_scoreboard.hits_4"] = nil
    state["cp_scoreboard.hits_4.slot_1"] = now - 9
    local count, assists = scoreboard.team_kills(1), row(1).assists
    local streak, helpers, team_kill = scoreboard.death(helper, southwest)
    assert(not streak and #helpers == 0 and team_kill and scoreboard.team_kills(1) == count + 1 and row(1).assists == assists,
        "An expired hit changed a team kill")

    -- A neutral finish gives nothing, even with a recent hit.
    local camp = units.create { type = "CP_Camp_Wolf", side = 9, random_traits = false }
    camp.variables.cp_lane, camp.variables.cp_camp = "camp", "camp_test_denied"
    units.to_map(camp, wesnoth.paths.find_vacant_hex(helper.x, helper.y)) -- It has no moves for place_near.
    state["cp_scoreboard.hits_4.slot_1"] = now
    local gold, deaths = wesnoth.sides[1].gold, row(4).deaths
    kill(helper, camp)
    kill_feed_test.latest("Shieldbearer died to a neutral", "Denied")
    assert(scoreboard.team_kills(1) == count + 1 and row(1).assists == assists and wesnoth.sides[1].gold == gold
        and row(4).deaths == deaths + 1, "A neutral kill gave credit")
end

function actions.cp_test_scoreboard()
    local turn, side = wesnoth.current.turn, wesnoth.current.side
    assert(wesnoth.current.synced_state == "synced")
    if turn == 1 and side == 2 then
        local a, d = hero(2), hero(1)
        force_weapon(a, false)
        force_weapon(d, true)
        pair(a, d)
        local hp = a.hitpoints
        attack(a, d)
        assert(a.hitpoints < hp, "Retaliation did not land")
        assert(row(1).hero_damage_dealt == hp - a.hitpoints and row(2).damage_taken == hp - a.hitpoints)
        assert(row(1).gold_earned == 0 and row(2).gold_earned == 0, "Starting gold counted as income")
        assert(state["cp_scoreboard.hits_2.slot_1"], "Retaliation did not record the correct source")
    elseif turn == 1 and side == 3 then
        local a, d = hero(3), hero(2)
        force_weapon(a, true)
        pair(a, d)
        for _ = 1, 2 do
            d.hitpoints = d.max_hitpoints
            attack(a, d)
            assert(d.hitpoints < d.max_hitpoints, "Native contribution did not land")
        end
        assert(state["cp_scoreboard.hits_2.slot_3"] == 11, "Native assist timestamp is incorrect")
        -- Slot 1 hit this creep, but a creep kill pays only the killer: 5 gold and 4 XP.
        local target = creep(8)
        pair(a, target)
        scoreboard.damage(hero(1), target, 1)
        local ally_gold, ally_xp, xp = wesnoth.sides[1].gold, hero(1).experience, a.experience
        target.hitpoints = 1
        attack(a, target)
        check(3, 0, 0, 0, 1)
        assert(a.experience == xp + 4 and wesnoth.sides[1].gold == ally_gold and hero(1).experience == ally_xp,
            "A creep kill shared its reward or paid the wrong XP")

        -- Stage an unlocked Fireburst without adding unrelated traits.
        -- It hits a hero and finishes a creep, but the primary creep survives.
        a.variables.cp_hero_rank = 4
        a.experience = progression.cost(4)
        assert(progression.purchase(a, "fireburst"))
        a.experience = 0
        local splash, primary = creep(8), creep(8)
        pair(a, primary)
        place_near(splash, primary.x, primary.y, 1)
        place_near(d, primary.x, primary.y, 1)
        d.hitpoints, splash.hitpoints = d.max_hitpoints, 1
        local dealt, taken, hp = row(3).hero_damage_dealt, row(2).damage_taken, d.hitpoints
        attack(a, primary)
        assert(primary.valid and hp > d.hitpoints and row(3).hero_damage_dealt - dealt == hp - d.hitpoints
            and row(2).damage_taken - taken == hp - d.hitpoints, "Fireburst counted the wrong HP loss")
        assert(row(3).rank == progression.hero_rank(a) and row(3).rank > 0)
        primary:erase()
        check(3, 0, 0, 0, 2)

        for index = 1, 2 do
            target = creep(8)
            place_near(target, a.x, a.y, 1)
            target.hitpoints = 2
            target.variables.cp_burn_turns = 1
            target.variables.cp_burn_damage = 10 -- Kills through any fire resistance.
            target.variables.cp_burn_source = index == 1 and a.id or "off_map_hero"
            combat.burn_turn(8)
            check(3, 0, 0, 0, 3)
        end
        assert(row(3).gold_earned == 15, "Creep bounties did not match gold earned")
    elseif turn == 1 and side == 4 then
        kill_feed_test.count(0)
        assert(not state["cp_scoreboard.slot_3.kill_streak"], "Creep last hits advanced a streak")
        local allies = scoreboard.team_rows(1)
        assert(#allies == 2 and allies[1].side == 1 and allies[2].side == 3, "Wrong team rows")
        assert(#scoreboard.team_rows(2) == 2 and #scoreboard.team_rows(5) == 0
            and #scoreboard.team_rows(7) == 0 and #scoreboard.team_rows(nil) == 0, "Empty slots or observer saw rows")
        allies[2].last_hits = -1
        check(3, 0, 0, 0, 3)
        scoreboard.damage(hero(1), hero(4), 0)
        assert(not state["cp_scoreboard.hits_4.slot_1"], "Zero damage qualified for an assist")
    elseif turn == 1 and side == 7 then
        local victim = hero(4)
        local taken, dealt = row(4).damage_taken, row(3).hero_damage_dealt
        local rank = victim.variables.cp_upgrade_shield_lock
        victim.variables.cp_upgrade_shield_lock = 4
        assert(support.shield_lock(victim) > 0, "Shield Lock fixture gave no temporary HP")
        victim.variables.cp_upgrade_shield_lock = rank
        local hp = victim.hitpoints
        victim.variables.cp_burn_turns = 1
        victim.variables.cp_burn_damage = 2
        victim.variables.cp_burn_source = hero(3).id
        local tick = combat.brand_tick(victim)
        combat.burn_turn(4)
        assert(tick > 0 and victim.hitpoints == hp - tick and state["cp_scoreboard.hits_4.slot_3"],
            "A nonlethal burn tick did not record the hero who applied it")
        assert(row(4).damage_taken == taken + tick and row(3).hero_damage_dealt == dealt + tick)
        support.clear(victim)
        assert(row(4).damage_taken == taken + tick, "Buffer expiry counted as damage")
    elseif turn == 1 and side == 8 then
        local a = hero(1)
        local home = wesnoth.current.map.special_locations.sw_fountain
        place_near(a, home.x, home.y, 1)
        a.status.poisoned, a.hitpoints = true, 3
        wesnoth.sides[1].base_income = 30
        state.cp_stats_taken_before_poison = row(1).damage_taken
    elseif turn == 2 and side == 1 then
        assert(row(1).gold_earned == 30, "Native income was not credited once")
        assert(row(1).damage_taken == state.cp_stats_taken_before_poison + 2, "Poison loss was not capped at 1 HP remaining")
        assert(row(1).healing_done == 0, "Fountain recovery counted as healing done")
        wesnoth.sides[1].base_income = 1
        check_drain_and_sale()
        check_shop_replay()
        check_chain_replay()
    elseif turn == 2 and side == 2 then
        assert(row(2).gold_earned == 1, "Passive income must count as 1 gold earned on turn 2")
        -- The item heals at the start of the carrier's turn, on side 3.
        local a, carrier = hero(1), hero(3)
        place_near(carrier, a.x, a.y, 1)
        a.hitpoints = a.max_hitpoints - 1
        carrier.variables.cp_shop_inventory = { slot2 = "cp254-banner-buckler" }
        state.cp_stats_healing_before = row(3).healing_done
        state.cp_stats_recipient_before = row(1).healing_done
    elseif turn == 2 and side == 3 then
        local a, d = hero(1), hero(2)
        assert(a.hitpoints == a.max_hitpoints
            and row(3).healing_done == state.cp_stats_healing_before + 1, string.format(
            "Allied healing was not credited once: HP %d/%d, healing %d to %d, distance %d", a.hitpoints, a.max_hitpoints,
            state.cp_stats_healing_before, row(3).healing_done, wesnoth.map.distance_between(a, hero(3))))
        assert(row(1).healing_done == state.cp_stats_recipient_before,
            "Healing went to the recipient instead of the source")
        hero(3).variables.cp_shop_inventory = nil
        -- The heal counts as support for an assist. Clear it, so that the assist checks below use only hits.
        assert(state["cp_scoreboard.support_1.slot_3"] == turn * 8 + side, "Allied healing did not count as support")
        state["cp_scoreboard.support_1.slot_3"] = nil
        -- Reserve Orders gives the General support credit when it absorbs
        -- damage. Shield Lock damage alone does not.
        local rank = a.variables.cp_upgrade_shield_lock
        a.variables.cp_reserve_hp, a.variables.cp_reserve_source, a.variables.cp_reserve_side = 2, hero(3).id, 3
        a.variables.cp_upgrade_shield_lock = 4
        assert(support.shield_lock(a) > 0, "Shield Lock fixture gave no temporary HP")
        a.variables.cp_upgrade_shield_lock = rank
        local buffered = a.variables.cp_temporary_hp
        assert(buffered > 2, "Reserve Orders and Shield Lock did not add up")
        a.hitpoints = a.hitpoints - 3
        support.spend(a, 3)
        assert(state["cp_scoreboard.support_1.slot_3"] == turn * 8 + side, "Reserve Orders absorption did not count as support")
        assert(a.variables.cp_temporary_hp == buffered - 3 and not a.variables.cp_reserve_hp, "Damage did not drain Reserve Orders first")
        state["cp_scoreboard.support_1.slot_3"] = nil
        a.hitpoints = a.hitpoints - 1
        support.spend(a, 1)
        assert(not state["cp_scoreboard.support_1.slot_3"], "Shield Lock absorption counted as Reserve Orders support")
        support.clear(a)
        state.cp_scoreboard_test_hero = d.id
        d.variables.cp_hero_rank = math.max(4, progression.hero_rank(d))
        d.experience = progression.cost(progression.hero_rank(d))
        assert(progression.purchase(d, "chain_arrow"))
        state.cp_stats_rank_before_death = row(2).rank
        -- Refresh the killer's own contribution; it must not count as an assist.
        scoreboard.damage(a, d, 1)
        state["cp_scoreboard.slot_2.kill_streak"] = 2
        local helper, killer_gold = hero(3), wesnoth.sides[1].gold
        local helper_gold, helper_xp, helper_earned = wesnoth.sides[3].gold, helper.experience, row(3).gold_earned
        local bounty = 4 * (progression.hero_rank(d) + 1)
        kill(d, a)
        -- The killer keeps the full bounty. The pool is 40% of the gold and 50% of the 8 XP.
        assert(wesnoth.sides[1].gold == killer_gold + bounty, "The assist pool reduced the killer's bounty")
        assert(wesnoth.sides[3].gold == helper_gold + bounty * 40 // 100 and helper.experience == helper_xp + 4
            and row(3).gold_earned == helper_earned + bounty * 40 // 100, "The only helper did not get the whole pool")
        state.cp_stats_helper_gold = wesnoth.sides[3].gold
        kill_feed_test.count(1)
        kill_feed_test.latest("Vanguard killed Archer +" .. bounty .. " gold", "First Blood")
        kill_feed_test.banners(1)
        kill_feed_test.latest_banner("First Blood!", "Vanguard", "Archer")
        assert(state["cp_scoreboard.slot_1.kill_streak"] == 1 and not state["cp_scoreboard.slot_2.kill_streak"],
            "Hero kill did not update both streaks")
        check(1, 1, 0, 0, 0)
        check(2, 0, 1, 0, 0)
        assert(not units.get(state.cp_scoreboard_test_hero) and row(2).rank == state.cp_stats_rank_before_death
            and row(2).rank > 0)
        check(3, 0, 0, 1, 3) -- Two hits, one assist, exactly eight side slots later.
        scoreboard_ui_test.check(1, { { 1, "CP_Hero_Vanguard", 1, 0, 0, 0 }, { 3, "CP_Hero_Pyromancer", 0, 0, 1, 3 } })
        scoreboard_ui_test.check(2, { { 2, "CP_Hero_Archer", 0, 1, 0, 0 }, { 4, "CP_Hero_Shieldbearer", 0, 0, 0, 0 } })
        scoreboard_ui_test.check_result()
        assert(not state["cp_scoreboard.hits_2.slot_3"], "Death did not clear the assist history")
        local tower = assert(units.get("ne_north_outer_tower"))
        kill(tower, a)
        assert(wesnoth.sides[3].gold == state.cp_stats_helper_gold, "A structure kill paid an assist")
        kill_feed_test.count(2)
        kill_feed_test.latest("North Outer Tower destroyed by Vanguard +25 gold")
        kill_feed_test.banners(1)
        assert(state["cp_scoreboard.slot_1.kill_streak"] == 1, "Structure kill advanced a streak")
        check(1, 1, 0, 0, 0)
    elseif turn == 2 and side == 8 then
        local helper_gold = wesnoth.sides[3].gold
        kill(hero(4), hero(1))
        assert(wesnoth.sides[3].gold == helper_gold, "An expired assist was paid")
        kill_feed_test.count(3)
        kill_feed_test.latest("Vanguard killed Shieldbearer", "Double Kill")
        kill_feed_test.banners(2)
        kill_feed_test.latest_banner("Vanguard", "got a", "Double Kill")
        check(4, 0, 1, 0, 0)
        check(3, 0, 0, 1, 3) -- Nine side slots have passed; the assist has expired.
    elseif turn == 4 and side == 2 then
        local a, d = hero(2), hero(1)
        assert(a.id == state.cp_scoreboard_test_hero and not state["cp_scoreboard.hits_2.slot_3"], "Stale respawn state")
        check(2, 0, 1, 0, 0)
        scoreboard_ui_test.check(2, { { 2, "CP_Hero_Archer", 0, 1, 0, 0 }, { 4, "CP_Hero_Shieldbearer", 0, 1, 0, 0 } })
        pair(a, d, "2")
        a.hitpoints = 1
        local taken, dealt, earned = row(2).damage_taken, row(1).hero_damage_dealt, row(1).gold_earned
        local bounty = 4 * (progression.hero_rank(a) + 1)
        -- A high-level killer must not move XP off the dead hero.
        local level, killer_xp = d.level, d.experience
        d.level, a.experience = 15, 5
        local reward = progression.kill_xp(progression.xp_level(a))
        attack(a, d)
        d.level = level
        assert(state["cp_respawn_2.unit.experience"] == 5, "Retaliation death changed the dead hero's XP: "
            .. tostring(state["cp_respawn_2.unit.experience"]))
        assert(d.experience == killer_xp + reward,
            "Retaliation kill paid the wrong XP: " .. d.experience - killer_xp)
        assert(row(2).damage_taken == taken + 1 and row(1).hero_damage_dealt == dealt + 1,
            "Lethal retaliation counted overkill")
        assert(row(1).gold_earned == earned + bounty, "Hero bounty did not count once")
        kill_feed_test.count(4)
        kill_feed_test.latest("Vanguard killed Archer", "Killing Spree")
        kill_feed_test.banners(3)
        kill_feed_test.latest_banner("Vanguard", "is on a", "Killing Spree")
        assert(state["cp_scoreboard.slot_1.kill_streak"] == 3, "Retaliation kill did not advance the streak")
        check(1, 3, 0, 0, 0)
        check(2, 0, 2, 0, 0)
        local home = wesnoth.current.map.special_locations["1"]
        d.hitpoints = d.max_hitpoints
        place_near(d, home.x, home.y, 1)
    elseif turn == 4 and side == 4 then
        local victim, tower = hero(4), assert(units.get("sw_north_outer_tower"))
        place_near(victim, tower.x, tower.y, 2)
        victim.hitpoints = 1
        state["cp_scoreboard.slot_4.kill_streak"] = 6
        scoreboard.damage(hero(1), victim, 1)
        scoreboard.damage(hero(3), victim, 1)
        state.cp_stats_taken_before_pulse = row(4).damage_taken
        -- A pool of 3 gold does not divide evenly. Slot 1 gets the remainder.
        victim.variables.cp_hero_rank = 1
        state.cp_test_pulse_xp = progression.kill_xp(progression.xp_level(victim)) // 2
        for _, slot in ipairs { 1, 3 } do
            state["cp_test_pulse_gold_" .. slot] = wesnoth.sides[slot].gold
            state["cp_test_pulse_xp_" .. slot] = hero(slot).experience
        end
    elseif turn == 4 and side == 7 then
        assert(row(4).damage_taken == state.cp_stats_taken_before_pulse + 1, "Lethal tower pulse counted overkill")
        kill_feed_test.count(5)
        kill_feed_test.latest("Southwest tower killed Shieldbearer")
        kill_feed_test.latest_lacks("Denied")
        kill_feed_test.latest_lacks("gold")
        kill_feed_test.banners(3)
        assert(not state["cp_scoreboard.slot_4.kill_streak"], "Tower death did not reset a streak")
        check(4, 0, 2, 0, 0)
        check(1, 3, 0, 1, 0)
        check(3, 0, 0, 2, 3)
        assert(scoreboard.team_kills(1) == 1 and scoreboard.team_kills(2) == 0, "A tower kill did not count once for its team")
        assert(state["cp_scoreboard.slot_1.kill_streak"] == 3, "A team kill changed the streak of a helper")
        local xp = state.cp_test_pulse_xp
        for slot, want in pairs { [1] = { 2, xp - xp // 2 }, [3] = { 1, xp // 2 } } do
            local gold = wesnoth.sides[slot].gold - state["cp_test_pulse_gold_" .. slot]
            local bonus = hero(slot).experience - state["cp_test_pulse_xp_" .. slot]
            assert(gold == want[1] and bonus == want[2],
                string.format("Team kill paid slot %d %d gold and %d XP", slot, gold, bonus))
        end
        assert(not state["cp_scoreboard.hits_4.slot_3"], "Tower death left stale assist history")
    elseif turn == 4 and side == 8 then
        local a, d = creep(8), hero(3)
        force_weapon(a, true)
        local home = wesnoth.current.map.special_locations["3"]
        place_near(d, home.x, home.y, 2)
        place_near(a, d.x, d.y, 1)
        d.hitpoints = 1
        state["cp_scoreboard.slot_3.kill_streak"] = 3
        attack(a, d)
        kill_feed_test.count(6)
        kill_feed_test.latest("Northeast creep killed Pyromancer")
        kill_feed_test.latest_lacks("Denied")
        kill_feed_test.banners(3)
        assert(scoreboard.team_kills(2) == 1 and scoreboard.team_kills(1) == 1, "A creep kill without help did not count once")
        check(2, 0, 2, 0, 0)
        scoreboard_ui_test.check(1, { { 1, "CP_Hero_Vanguard", 3, 0, 1, 0 }, { 3, "CP_Hero_Pyromancer", 0, 1, 2, 3 },
            team_kills = 1 })
        assert(not state["cp_scoreboard.slot_3.kill_streak"], "Creep death did not reset a streak")
        state["cp_respawn_3.turn"] = 5 -- Slot 3 must be back for the last team kill checks.
        check(3, 0, 1, 2, 3)
        a:erase()
    elseif turn == 5 and side == 1 then
        check_camp_rewards(1)
    elseif turn == 6 and side == 2 then
        state["cp_scoreboard.slot_2.kill_streak"] = 10
        local dead_caster = hero(2).id
        kill(hero(2))
        local target = hero(1)
        local taken, dealt = row(1).damage_taken, row(2).hero_damage_dealt
        target.hitpoints = target.max_hitpoints
        target.variables.cp_burn_turns = 1
        target.variables.cp_burn_damage = 2
        target.variables.cp_burn_source = dead_caster
        local tick = combat.brand_tick(target)
        combat.burn_turn(1)
        assert(tick > 0 and row(1).damage_taken == taken + tick and row(2).hero_damage_dealt == dealt + tick
            and not state["cp_scoreboard.hits_1.slot_2"], "Delayed damage lost its off-map caster or granted an assist")
        kill_feed_test.count(7)
        kill_feed_test.latest("Archer died")
        kill_feed_test.latest_lacks("Denied")
        assert(scoreboard.team_kills(1) == 1, "A source-less death counted as a team kill")
        kill_feed_test.banners(3)
        kill_feed_test.check_log()
        assert(not state["cp_scoreboard.slot_2.kill_streak"], "Source-less death did not reset a streak")
        kill_feed_test.check_milestones()
        kill_feed_test.check_voice()
        check(2, 0, 3, 0, 0)
        check(1, 3, 0, 1, 2)
        check(3, 0, 1, 2, 3)
        local totals = {}
        for slot = 1, 4 do
            local value = scoreboard.player_row(slot)
            totals[slot] = table.concat({ value.rank, value.gold_earned, value.hero_damage_dealt,
                value.damage_taken, value.healing_done }, ",")
        end
        wesnoth.log("warn", "Crownstone stat totals: " .. table.concat(totals, ";"))
        check_attack_death_xp()
        check_team_kill_assists()
        wesnoth.log("warn", "Crownstone scoreboard checks passed")
        unit_test.succeed()
    end
    for _, unit in ipairs(units.find_on_map { side = side, canrecruit = true }) do
        unit.moves, unit.attacks_left = 0, 0
    end
end
