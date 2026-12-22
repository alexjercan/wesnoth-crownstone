-- Crownstone Pass hero candidate action for AI-controlled hero sides (Wesnoth 1.18).
-- Evaluation only reads state. Execution uses engine AI actions and the synced
-- cp_hero_ai_return command from hero_ai_plan.lua.
-- Decision order, first match wins:
--   1. Retreat at low HP: rest at the own tower, or heal at the fountain when very
--      low. Step off lethal hexes.
--   2. Last-hit a creep.  3. Chase a weak enemy hero.  4. Push a structure.
--   5. Fight an enemy hero on a good trade.  Then trade hits with creeps.
--   6. When idle: go to the fountain to buy the next item, or rest if HP is low.
--      A hero with 30 spare gold also skips steps 4 and 5 to go shopping.
--   7. Lane: follow the front allied creep, or wait at the outermost own tower.
--      A lane decision (hero_ai_plan.decide_lane) can change the lane or send
--      the hero to a threatened base structure.
local plan_lib = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_ai_plan.lua")
local creeps = wesnoth.require("~add-ons/wesnoth-crownstone/lua/creeps.lua")
local ca = {}

local towers = wesnoth.require("~add-ons/wesnoth-crownstone/lua/towers.lua")
local TOWER_RADIUS = towers.RADIUS
local STRUCTURES = { CP_Outer_Tower = true, CP_Inner_Tower = true, CP_Barracks_Gate = true,
    CP_Base_Tower = true, CP_Barracks = true, CP_Crownstone = true }
local FOUNTAIN_RADIUS = 2
local RETREAT_HP, FOUNTAIN_HP, RESTED_HP, HEALED_HP = 0.4, 0.25, 0.8, 0.9
local IDLE_HEAL_HP, CHASE_HP, FIGHT_HP, FLOOR_HP = 0.6, 0.4, 0.5, 0.3
local LAST_HIT_CHANCE, CHASE_CHANCE = 0.5, 0.25
local CREEP_HERO_DAMAGE = 0.25 -- Match cp_creep_hero_damage in units/creeps.cfg.
local MAX_ACTIONS = 30
-- Attack priorities. Last hits and chases also outrank a shop trip when rich.
local LAST_HIT, CHASE, PUSH, FIGHT, TRADE = 50000, 40000, 30000, 20000, 10000
local RICH_SURPLUS = 30

local chosen
local budget_key, budget = nil, 0

local function distance(ax, ay, bx, by)
    return wesnoth.map.distance_between(ax, ay, bx, by)
end

local function location(name)
    local loc = wesnoth.current.map.special_locations[name]
    if loc then return loc.x, loc.y end
end

local function opposing(team)
    return team == "sw" and "ne" or "sw"
end

local function lane_order(team, lane)
    local other = lane == "north" and "south" or "north"
    local order = { team .. "_" .. lane .. "_outer_tower", team .. "_" .. lane .. "_inner_tower" }
    -- With barracks gates, the guards open only after a barracks falls.
    if wml.variables.cp_barracks_gates then
        order[#order + 1] = team .. "_" .. lane .. "_gate"
        order[#order + 1] = team .. "_" .. lane .. "_barracks"
    end
    for _, id in ipairs { team .. "_" .. lane .. "_base_tower", team .. "_" .. other .. "_base_tower", team .. "_crownstone" } do
        order[#order + 1] = id
    end
    return order
end

local function first_alive(ids)
    for _, id in ipairs(ids) do
        local unit = wesnoth.units.get(id)
        if unit then return unit end
    end
end

local function context(side, hero)
    local team = wesnoth.sides[side].team_name
    local foe = opposing(team)
    local fx, fy = location(team .. "_fountain")
    local ctx = { side = side, hero = hero, team = team, foe = foe, fx = fx, fy = fy,
        lane = plan_lib.lane(side), towers = {}, heroes = {}, creeps = {}, structures = {}, allies = {} }
    -- A lane decision can send the hero to defend a base structure.
    ctx.defend = hero.variables.cp_ai_defend and wesnoth.units.get(hero.variables.cp_ai_defend)
    for _, unit in ipairs(wesnoth.units.find_on_map { ability = "cp_tower_aura" }) do
        if wesnoth.sides.is_enemy(side, unit.side) then ctx.towers[#ctx.towers + 1] = unit end
    end
    -- Allied heroes and creeps share each enemy tower pulse with this hero.
    ctx.pulse_targets = {}
    for _, unit in ipairs(wesnoth.units.find_on_map {}) do
        if (unit.variables.cp_hero or unit.variables.cp_lane) and unit.id ~= hero.id and not unit.status.invulnerable
            and not wesnoth.sides.is_enemy(side, unit.side) then
            ctx.pulse_targets[#ctx.pulse_targets + 1] = unit
        end
    end
    local visible = wesnoth.units.find_on_map { wml.tag.filter_vision { side = side, visible = true } }
    table.sort(visible, function(a, b) return a.id < b.id end)
    for _, unit in ipairs(visible) do
        if wesnoth.sides.is_enemy(side, unit.side) and unit.hitpoints > 0 and not unit.status.invulnerable then
            if unit.variables.cp_hero then ctx.heroes[#ctx.heroes + 1] = unit
            elseif unit.variables.cp_camp then -- The hero AI leaves neutral camps alone.
            elseif unit.variables.cp_lane then ctx.creeps[#ctx.creeps + 1] = unit
            elseif STRUCTURES[unit.type] then ctx.structures[#ctx.structures + 1] = unit end
        elseif not wesnoth.sides.is_enemy(side, unit.side) and unit.variables.cp_lane == ctx.lane then
            ctx.allies[#ctx.allies + 1] = unit
        end
    end
    return ctx
end

-- The largest share of an enemy tower pulse at a hex, with the allies where
-- they are now. Pulses hit at the start of the tower's army turn.
local function tower_danger(ctx, x, y, ignore)
    local worst = 0
    for _, tower in ipairs(ctx.towers) do
        if (not ignore or tower.id ~= ignore.id) and distance(x, y, tower.x, tower.y) <= TOWER_RADIUS then
            local targets = { { id = "cp_ai_hex", x = x, y = y } }
            for _, unit in ipairs(ctx.pulse_targets) do
                if unit.x ~= x or unit.y ~= y then targets[#targets + 1] = unit end
            end
            worst = math.max(worst, towers.share(tower, targets, "cp_ai_hex"))
        end
    end
    return worst
end

-- A rough estimate of the damage that visible enemy heroes can deal at a hex next turn.
local function hero_threat(ctx, x, y, ignore)
    local total = 0
    for _, enemy in ipairs(ctx.heroes) do
        if (not ignore or enemy.id ~= ignore.id) and distance(x, y, enemy.x, enemy.y) <= enemy.max_moves + 1 then
            local best = 0
            for _, attack in ipairs(enemy.attacks) do
                best = math.max(best, attack.damage * attack.number)
            end
            total = total + best * 0.6
        end
    end
    return total
end

-- Read-only helpers for tests/combat_rules.lua.
ca.test = { context = context, tower_danger = tower_danger }

local function danger(ctx, x, y, ignore)
    return tower_danger(ctx, x, y, ignore) + hero_threat(ctx, x, y, ignore)
end

-- A rough estimate of the damage that the four strongest nearby enemy creeps
-- can deal next turn. Use it only to decide a retreat.
local function creep_threat(ctx, x, y)
    local hits = {}
    for _, creep in ipairs(ctx.creeps) do
        if distance(x, y, creep.x, creep.y) <= creep.max_moves + 1 then
            local best = 0
            for _, attack in ipairs(creep.attacks) do best = math.max(best, attack.damage * attack.number) end
            -- Creep weapons deal a quarter of their damage to heroes. Assume half the strikes hit.
            hits[#hits + 1] = best * CREEP_HERO_DAMAGE * 0.5
        end
    end
    table.sort(hits, function(a, b) return a > b end)
    local total = 0
    for i = 1, math.min(6, #hits) do total = total + hits[i] end
    return total
end

local function reach_of(hero)
    local reach = {}
    for _, loc in ipairs(wesnoth.paths.find_reach(hero)) do
        local x, y = loc[1], loc[2]
        local occupant = wesnoth.units.get(x, y)
        if not occupant or occupant.id == hero.id then
            reach[#reach + 1] = { x = x, y = y, moves = loc[3] }
        end
    end
    return reach
end

-- Weapon outcomes from the hero's current hex. Terrain at the attack hex is ignored.
local function best_weapon(hero, target, score)
    local best
    for weapon = 1, #hero.attacks do
        local att, def = wesnoth.simulate_combat(hero, weapon, target)
        local outcome = {
            weapon = weapon, kill = def.hp_chance[0] or 0, death = att.hp_chance[0] or 0,
            dealt = target.hitpoints - def.average_hp, hp_after = att.average_hp,
        }
        outcome.score = score(outcome)
        if not best or outcome.score > best.score then best = outcome end
    end
    return best
end

-- The safest reachable hex adjacent to a target. Prefer low danger, then
-- good defense, then the most remaining movement.
local function attack_hex(ctx, reach, hero, target, ignore)
    local best, best_key
    for _, hex in ipairs(reach) do
        if distance(hex.x, hex.y, target.x, target.y) == 1 then
            local risk = danger(ctx, hex.x, hex.y, ignore)
            local defense = hero:defense_on(wesnoth.current.map[{ hex.x, hex.y }])
            local key = { risk, -defense, -hex.moves, hex.x, hex.y }
            local better = not best_key
            if not better then
                for i = 1, #key do
                    if key[i] ~= best_key[i] then
                        better = key[i] < best_key[i]
                        break
                    end
                end
            end
            if better then best, best_key = hex, key end
        end
    end
    return best, best_key and best_key[1]
end

local function attack_plan(ctx, reach)
    local hero = ctx.hero
    local floor = hero.max_hitpoints * FLOOR_HP
    local best
    local function consider(target, priority, outcome, safety_ignore)
        if not outcome then return end
        local likely_kill = outcome.kill >= LAST_HIT_CHANCE
        local hex, risk = attack_hex(ctx, reach, hero, target, likely_kill and safety_ignore or nil)
        if not hex or outcome.death > 0.1 or outcome.hp_after - risk < floor then return end
        local score = priority + outcome.score
        if not best or score > best.score then
            best = { mode = "attack", x = hex.x, y = hex.y, target = target, weapon = outcome.weapon, score = score,
                priority = priority }
        end
    end
    for _, creep in ipairs(ctx.creeps) do
        local outcome = best_weapon(hero, creep, function(o)
            return o.kill * 100 + o.dealt - (hero.hitpoints - o.hp_after)
        end)
        if outcome.kill >= LAST_HIT_CHANCE then
            -- 2. Last hit.
            consider(creep, LAST_HIT + (creeps.bounty(creep) or 0) * 10, outcome)
        elseif outcome.hp_after >= hero.max_hitpoints * FIGHT_HP then
            -- Trade hits with creeps to set up later last hits.
            consider(creep, TRADE, outcome)
        end
    end
    for _, enemy in ipairs(ctx.heroes) do
        local outcome = best_weapon(hero, enemy, function(o)
            return o.kill * 200 + o.dealt - (hero.hitpoints - o.hp_after)
        end)
        if outcome.kill >= CHASE_CHANCE then
            -- 3. Chase down a hero that this attack can kill.
            consider(enemy, CHASE, outcome, enemy)
        elseif outcome.dealt >= hero.hitpoints - outcome.hp_after
            and outcome.hp_after >= hero.max_hitpoints * FIGHT_HP then
            -- 5. Fight on a good trade.
            consider(enemy, FIGHT, outcome)
        end
    end
    for _, structure in ipairs(ctx.structures) do
        -- 4. Push. Structures do not retaliate, so the hex safety check decides.
        local outcome = best_weapon(hero, structure, function(o) return o.kill * 100 + o.dealt end)
        consider(structure, PUSH, outcome, structure)
    end
    return best
end

-- Move along the route to a goal. Stop at the furthest safe, free hex in
-- reach that satisfies stop(hex), or the nearest one if nearest is set.
-- Return nil when no hex improves on the current one.
local function move_toward(ctx, reach, gx, gy, safe, stop, nearest)
    local hero = ctx.hero
    local free = {}
    for _, hex in ipairs(reach) do free[hex.x .. ":" .. hex.y] = hex end
    local path = wesnoth.paths.find_path(hero, gx, gy, { ignore_units = true })
    local target
    local first, last, step = #path, 2, -1
    if nearest then first, last, step = 2, #path, 1 end
    for i = first, last, step do
        local x, y = path[i][1], path[i][2]
        local hex = free[x .. ":" .. y]
        if hex and safe(x, y) and (not stop or stop(x, y)) then
            target = hex
            break
        end
    end
    if not target then
        -- No route hex in reach: take the safe hex closest to the goal.
        local here = distance(hero.x, hero.y, gx, gy)
        for _, hex in ipairs(reach) do
            local d = distance(hex.x, hex.y, gx, gy)
            if d < here and safe(hex.x, hex.y) and (not stop or stop(hex.x, hex.y)) then
                target, here = hex, d
            end
        end
    end
    if target and (target.x ~= hero.x or target.y ~= hero.y) then
        return { mode = "move", x = target.x, y = target.y }
    end
end

local function at_fountain(ctx, x, y)
    return distance(x, y, ctx.fx, ctx.fy) <= FOUNTAIN_RADIUS
end

-- Rest within two hexes of the outermost own tower in the lane, where hero
-- regeneration heals without the long walk to the fountain. Return the move,
-- and true when the hero already rests there. Return nothing if no spot is safe.
local function rest(ctx, reach)
    local hero = ctx.hero
    local tower = first_alive(lane_order(ctx.team, ctx.lane))
    if not tower then return end
    local function safe(x, y)
        return tower_danger(ctx, x, y) == 0
            and danger(ctx, x, y) + creep_threat(ctx, x, y) < hero.hitpoints * 0.5
    end
    local function near(x, y) return distance(x, y, tower.x, tower.y) <= 2 end
    if near(hero.x, hero.y) and safe(hero.x, hero.y) then return nil, true end
    return move_toward(ctx, reach, tower.x, tower.y, safe, near)
end

local function retreat(ctx, reach)
    local function safe(x, y) return tower_danger(ctx, x, y) == 0 end
    local plan = move_toward(ctx, reach, ctx.fx, ctx.fy, safe)
    if plan then plan.mode = "retreat" end
    return plan
end

-- 7. Lane: stay one or two hexes behind the front allied creep. Without a
-- wave, wait within two hexes of the outermost own tower in the lane.
local function lane(ctx, reach)
    local hero = ctx.hero
    if ctx.defend then
        -- Base defense: stand within two hexes of the threatened structure.
        local goal = ctx.defend
        local function safe(x, y) return tower_danger(ctx, x, y) == 0 end
        local function near(x, y) return distance(x, y, goal.x, goal.y) <= 2 end
        if near(hero.x, hero.y) then return end
        return move_toward(ctx, reach, goal.x, goal.y, safe, near)
    end
    local objective = first_alive(lane_order(ctx.foe, ctx.lane))
    local front, front_distance
    if objective then
        for _, creep in ipairs(ctx.allies) do
            local d = distance(creep.x, creep.y, objective.x, objective.y)
            if not front_distance or d < front_distance then front, front_distance = creep, d end
        end
    end
    local function safe(x, y)
        return tower_danger(ctx, x, y) == 0 and hero_threat(ctx, x, y) < hero.hitpoints * 0.6
    end
    -- Heroes easily survive creep hits. Without allied creeps, meet the enemy
    -- wave in this lane outside tower range instead of waiting at home.
    local goal = front
    if not goal then
        local nearest
        for _, creep in ipairs(ctx.creeps) do
            if creep.variables.cp_lane == ctx.lane and tower_danger(ctx, creep.x, creep.y) == 0 then
                local d = distance(hero.x, hero.y, creep.x, creep.y)
                if not nearest or d < nearest then goal, nearest = creep, d end
            end
        end
    end
    goal = goal or first_alive(lane_order(ctx.team, ctx.lane))
    if not goal then return end
    if distance(hero.x, hero.y, goal.x, goal.y) <= 2 and safe(hero.x, hero.y) then return end
    return move_toward(ctx, reach, goal.x, goal.y, safe, function(x, y)
        return not front or distance(x, y, objective.x, objective.y) >= front_distance
    end)
end

-- Move toward a weak enemy hero that is out of reach this turn.
local function pursue(ctx, reach)
    local hero = ctx.hero
    if hero.hitpoints < hero.max_hitpoints * FIGHT_HP then return end
    for _, enemy in ipairs(ctx.heroes) do
        if enemy.hitpoints <= enemy.max_hitpoints * CHASE_HP
            and distance(hero.x, hero.y, enemy.x, enemy.y) <= hero.max_moves * 2 then
            local plan = move_toward(ctx, reach, enemy.x, enemy.y, function(x, y)
                return tower_danger(ctx, x, y) == 0
            end)
            if plan then plan.mode = "chase" return plan end
        end
    end
end

-- 6. Shop trip: a hero with no attack or chase this turn is idle. It goes
-- back if it can afford the next item or needs healing. A rich hero, with 30
-- gold to spare after the next item, goes back unless it can last-hit or chase.
-- Return the trip mode: "shop" to buy, or "heal" to rest and recover.
local function wants_fountain(ctx)
    local hero = ctx.hero
    local price = plan_lib.next_price(hero)
    if price ~= nil and wesnoth.sides[ctx.side].gold >= price then return "shop" end
    if hero.hitpoints < hero.max_hitpoints * IDLE_HEAL_HP then return "heal" end
end

local function rich(ctx)
    local price = plan_lib.next_price(ctx.hero)
    return price ~= nil and wesnoth.sides[ctx.side].gold >= price + RICH_SURPLUS
end

local function decide(ctx)
    local hero = ctx.hero
    local hp = hero.hitpoints / hero.max_hitpoints
    local here_fountain = at_fountain(ctx, hero.x, hero.y)
    local mode = hero.variables.cp_ai_return
    -- 1. Heal at the fountain. The turn refresh clears the return flag once healed.
    if here_fountain and (mode or hp < HEALED_HP) then return end
    local reach = hero.moves > 0 and reach_of(hero) or { { x = hero.x, y = hero.y, moves = 0 } }
    local new_mode = not mode and hp < RETREAT_HP and "heal"
    if mode or new_mode then
        if hero.moves == 0 then return end
        local plan, resting
        if (mode or new_mode) == "heal" and hp >= FOUNTAIN_HP then plan, resting = rest(ctx, reach) end
        if resting then return end
        plan = plan or retreat(ctx, reach)
        if plan and new_mode then plan.mark_return = new_mode end
        return plan
    end
    -- On a hex where the next enemy turn could kill the hero, fall back
    -- toward the fountain to the nearest hex that is not lethal.
    local function survivable(x, y)
        return danger(ctx, x, y) + creep_threat(ctx, x, y) < hero.hitpoints
    end
    if hero.moves > 0 and not survivable(hero.x, hero.y) then
        local plan = move_toward(ctx, reach, ctx.fx, ctx.fy, survivable, nil, true)
        if plan then
            plan.mode = "fall back"
            return plan
        end
    end
    local attack = hero.attacks_left > 0 and attack_plan(ctx, reach)
    if attack and (attack.priority >= CHASE or not (hero.moves > 0 and rich(ctx))) then return attack end
    if hero.moves == 0 then return attack end
    local chase = pursue(ctx, reach)
    if chase then return chase end
    local trip_mode = wants_fountain(ctx)
    if trip_mode then
        -- At the fountain, wait for the next turn refresh to buy.
        if here_fountain then return end
        local trip, resting
        if trip_mode == "heal" then trip, resting = rest(ctx, reach) end
        if resting then return end
        trip = trip or retreat(ctx, reach)
        if trip then
            -- Commit to the trip so that a new target next turn does not turn the hero around.
            trip.mode, trip.mark_return = trip_mode, trip_mode
            return trip
        end
    end
    return attack or lane(ctx, reach)
end

function ca:evaluation()
    chosen = nil
    local side = wesnoth.current.side
    if not plan_lib.active(side) then return 0 end
    local key = wesnoth.current.turn .. ":" .. side
    if key ~= budget_key then budget_key, budget = key, 0 end
    if budget >= MAX_ACTIONS then return 0 end
    local hero = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
    if not hero or not hero.variables.cp_hero or (hero.moves == 0 and hero.attacks_left == 0) then return 0 end
    chosen = decide(context(side, hero))
    if chosen then
        chosen.unit = hero
        return 100000
    end
    return 0
end

function ca:execution()
    local action = chosen
    chosen = nil
    if not action then return end
    budget = budget + 1
    local hero = action.unit
    if action.mark_return then
        -- Keep the retreat or shop trip until prepare() clears it, even if
        -- regeneration lifts HP above the threshold or a new target appears.
        wesnoth.sync.invoke_command("cp_hero_ai_return", { mode = action.mark_return })
    end
    if action.mode == "attack" then
        if hero.x ~= action.x or hero.y ~= action.y then
            if not ai.check_move(hero, action.x, action.y).ok then
                budget = MAX_ACTIONS
                return
            end
            ai.move(hero, action.x, action.y)
        end
        local target = action.target
        if hero.valid and target.valid and hero.x == action.x and hero.y == action.y
            and ai.check_attack(hero, target, action.weapon).ok then
            ai.attack(hero, target, action.weapon)
        end
    elseif ai.check_move(hero, action.x, action.y).ok then
        ai.move_full(hero, action.x, action.y)
    else
        budget = MAX_ACTIONS
    end
end

return ca
