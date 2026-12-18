--! #textdomain wesnoth-crownstone-pass

local tags, units, actions = wml.tag, wesnoth.units, wesnoth.wml_actions
local traits = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_traits.lua")
local progression = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_progression.lua")
local rank = traits.rank
local OBJECT = "cp_battle_effects"
local SHOCK = "cp_shock_strike"
local directions = { "n", "ne", "se", "s", "sw", "nw" }
local combat = {}
local native_combat

local function rounded(value) return math.floor(value + 0.5) end
local function mobile(unit) return unit.variables.cp_hero or unit.variables.cp_lane end
local function distance(a, b) return wesnoth.map.distance_between(a.x, a.y, b.x, b.y) end

local function modifying(unit, apply)
    local hp, moves, attacks = unit.hitpoints, unit.moves, unit.attacks_left
    local xp, max_xp, level, resting = unit.experience, unit.max_experience, unit.level, unit.resting
    apply()
    unit.hitpoints, unit.moves, unit.attacks_left = hp, moves, attacks
    unit.experience, unit.max_experience, unit.level, unit.resting = xp, max_xp, level, resting
end

local function clear_effects(unit)
    if unit and unit.variables.cp_battle_effects then
        modifying(unit, function() unit:remove_modifications({ id = OBJECT }) end)
        unit.variables.cp_battle_effects = nil
    end
end

local function battle_effects(unit, mine, theirs, offense)
    clear_effects(unit)
    local specials = {}
    local archer = offense and unit.type == "CP_Hero_Archer"
    local penalty = math.max(theirs.sanctuary, offense and mine.blind or 0)
    local fortune = offense and mine.fortune or 0
    if penalty > 0 or fortune > 0 then
        local base = "base_value"
        if archer then
            base = string.format("max(50, min(90, base_value + %d))", 10 * rank(unit, "aimed_shot"))
        end
        if fortune > 0 then base = string.format("min(90, %s + %d)", base, fortune) end
        if penalty > 0 then base = string.format("max(20, %s - %d)", base, penalty) end
        specials[#specials + 1] = tags.chance_to_hit {
            id = "cp_battle_accuracy", name = "Aura accuracy", value = "(" .. base .. ")", cumulative = false,
        }
    end
    if offense and (mine.leadership > 0 or mine.dread > 0) then
        specials[#specials + 1] = tags.damage { id = "cp_battle_damage", name = "Aura damage",
            multiply = (1 + mine.leadership / 100) * (1 - mine.dread / 100) }
    end
    local cfg = { id = OBJECT }
    if #specials > 0 then
        cfg[#cfg + 1] = tags.effect { apply_to = "attack", remove_specials = archer and "cp_steady_aim" or nil,
            tags.set_specials { mode = "append", table.unpack(specials) } }
    end
    if mine.resistance > 0 then
        cfg[#cfg + 1] = tags.effect { apply_to = "new_ability", tags.abilities { tags.resistance {
            id = "cp_battle_resistance", name = "Guard Aura", affect_self = true, add = mine.resistance,
            max_value = unit.type == "CP_Hero_Shieldbearer" and 80 or 100,
        } } }
    end
    if #cfg > 0 then
        modifying(unit, function() unit:add_modification("object", cfg) end)
        unit.variables.cp_battle_effects = true
    end
end

local function pair()
    local ctx = wesnoth.current.event_context
    return units.get(ctx.x1, ctx.y1), units.get(ctx.x2, ctx.y2)
end

function actions.cp_pre_attack()
    local attacker, defender = pair()
    if not attacker or not defender then return end
    attacker.variables.cp_before_attack_moves = attacker.moves
    attacker.variables.cp_shock_chain = nil
    local a, d = traits.auras(attacker), traits.auras(defender)
    battle_effects(attacker, a, d, true)
    battle_effects(defender, d, a, false)
end

local function shock_effect(unit, chain)
    local bonus = rank(unit, "shock") * chain
    if unit.variables.cp_shock_chain then
        modifying(unit, function() unit:remove_modifications({ id = SHOCK }) end)
        unit.variables.cp_shock_chain = nil
    end
    if bonus > 0 then
        modifying(unit, function()
            unit:add_modification("object", { id = SHOCK, tags.effect { apply_to = "attack",
                tags.set_specials { mode = "append", tags.damage { id = SHOCK, name = "Shock", add = bonus, active_on = "offense" } },
            } })
        end)
        unit.variables.cp_shock_chain = chain
    end
end

function actions.cp_record_combat_xp()
    local attacker, defender = pair()
    if attacker and defender then
        native_combat = { attacker.id, defender.id, attacker.level, defender.level }
    end
end

local function show_native_awards(attacker, defender)
    local started = native_combat
    native_combat = nil
    if not started then return end
    if attacker and attacker.id ~= started[1] then attacker = nil end
    if defender and defender.id ~= started[2] then defender = nil end
    local rate = wesnoth.game_config.combat_experience
    local function show(unit, opponent, level)
        if not unit then return end
        -- Wesnoth adds this XP after attack end, before the pre advance event.
        local amount = opponent and opponent.hitpoints <= 0 and progression.kill_xp(opponent.level) or rate * level
        progression.show_xp(unit, amount)
    end
    show(attacker, defender, started[4])
    show(defender, attacker, started[3])
end

function actions.cp_attack_end()
    local attacker, defender = pair()
    show_native_awards(attacker, defender)
    clear_effects(attacker)
    clear_effects(defender)
    if not attacker then return end
    shock_effect(attacker, 0)
    local saved = attacker.variables.cp_before_attack_moves
    attacker.variables.cp_before_attack_moves = nil
    if not saved or attacker.hitpoints <= 0 then return end
    local kite, footwork = rank(attacker, "kite"), rank(attacker, "fleet_footwork")
    if kite > 0 then
        attacker.moves = saved + kite
    elseif footwork > 0 and defender and defender.hitpoints <= 0 then
        attacker.moves = footwork
    end
end

local function show_burn(unit, amount)
    if not unit:matches { tags.filter_vision { side = wesnoth.interface.get_viewing_side(), visible = true } } then return end
    local animator = units.create_animator()
    animator:add(unit, "cp_burn_pulse", "hit", { value = amount, text = "-" .. amount, color = { 255, 125, 45 } })
    animator:run()
end

local function harm(unit, amount, source, burn)
    if not unit or unit.hitpoints <= 0 or amount <= 0 or unit.status.invulnerable then return end
    if burn then show_burn(unit, math.min(unit.hitpoints, amount)) end
    if unit.variables.cp_hero then unit.variables.cp_took_damage = true end
    if unit.hitpoints > amount then
        unit.hitpoints = unit.hitpoints - amount
    else
        local hero_source = source and source.variables.cp_hero
        if hero_source then
            local amount = progression.kill_xp(unit.level)
            source.experience = source.experience + amount
            progression.show_xp(source, amount)
        end
        local cfg = { id = unit.id, fire_event = true }
        if source then cfg[#cfg + 1] = tags.secondary_unit { id = source.id } end
        actions.kill(cfg)
        -- When a combat is active, its native advancement check runs after all strikes.
        if hero_source and not native_combat and units.get(source.id) then progression.advance(source) end
    end
end

function combat.burn_turn(side)
    for _, unit in ipairs(units.find_on_map { side = side }) do
        local duration = unit.variables.cp_burn_turns
        if duration and duration > 0 then
            local _, cleanse = traits.restoration(unit)
            if cleanse then duration = 0 else duration = duration - 1 end
            local source = unit.variables.cp_burn_source and units.get(unit.variables.cp_burn_source)
            unit.variables.cp_burn_turns = duration > 0 and duration or nil
            if duration == 0 then unit.variables.cp_burn_source = nil end
            if not cleanse then harm(unit, 2, source, true) end
        end
    end
end

function combat.momentum(killer, victim)
    if not killer or killer.side ~= wesnoth.current.side or not mobile(victim)
        or killer.hitpoints <= 0 then return end
    local purchased = rank(killer, "momentum")
    if purchased == 0 then return end
    local turn = wesnoth.current.turn
    local used = killer.variables.cp_momentum_turn == turn and killer.variables.cp_momentum_used or 0
    if used >= math.min(purchased, 4) then return end
    used = used + 1
    killer.variables.cp_momentum_turn, killer.variables.cp_momentum_used = turn, used
    killer.moves = purchased == 5 and killer.max_moves or math.max(1, killer.max_moves // 2 ^ used)
    killer.attacks_left = 1
end

local function enemies(source)
    local result = {}
    for _, unit in ipairs(units.find_on_map {}) do
        if mobile(unit) and unit.hitpoints > 0 and not unit.status.invulnerable
            and wesnoth.sides.is_enemy(source.side, unit.side) then result[#result + 1] = unit end
    end
    table.sort(result, function(a, b) return a.x == b.x and a.y < b.y or a.x < b.x end)
    return result
end

local function splash(source, target, damage, type_id, reach)
    local target_id = target.id
    for _, unit in ipairs(enemies(source)) do
        if unit.id ~= target_id then
            local scale = reach(unit)
            if scale and scale > 0 then
                local defense = unit:resistance_against(type_id, false)
                harm(unit, rounded(damage * scale * (100 - defense) / 100), source)
            end
        end
    end
end

local function chain(source, target, damage, hops)
    local previous = { x = target.x, y = target.y }
    for _ = 1, hops do
        local next_unit
        for _, unit in ipairs(enemies(source)) do
            if distance(previous, unit) == 1 then next_unit = unit; break end
        end
        if not next_unit then return end
        previous = { x = next_unit.x, y = next_unit.y }
        harm(next_unit, rounded(damage * (100 - next_unit:resistance_against("pierce", false)) / 100), source)
    end
end

local function fan(source, target, damage, level)
    local allowed = {}
    local facing = wesnoth.map.get_relative_dir(source.x, source.y, target.x, target.y)
    for i, dir in ipairs(directions) do
        if dir == facing then
            allowed[dir] = true
            allowed[directions[(i - 2) % 6 + 1]] = true
            allowed[directions[i % 6 + 1]] = true
            break
        end
    end
    splash(source, target, damage, "pierce", function(unit)
        local d = distance(source, unit)
        if d == 1 and level >= 4 then return 1 end
        if d <= (level == 5 and 2 or 1)
            and allowed[wesnoth.map.get_relative_dir(source.x, source.y, unit.x, unit.y)] then
            return ({ 0.5, 0.75, 1, 1, 1 })[level]
        end
    end)
end

function actions.cp_offensive_miss()
    local attacker = pair()
    if attacker then shock_effect(attacker, 0) end
end

function actions.cp_offensive_hit()
    local source, target = pair()
    local damage = tonumber(wml.variables.damage_inflicted)
    if not source or not target or not source.variables.cp_hero or not damage or damage <= 0 then return end
    local weapon = source.attacks[1]
    local defense = target:resistance_against(weapon.type, false)
    local raw = defense < 100 and damage * 100 / (100 - defense) or weapon.damage
    local source_type = source.type
    if source_type == "CP_Hero_Vanguard" then
        local level = rank(source, "sweeping_spear")
        splash(source, target, raw, "pierce", function(unit)
            local d = distance(source, unit)
            if d == 1 then return ({ 0.1, 0.25, 0.5, 1, 1 })[level] end
            if d == 2 and level == 5 then return 0.5 end
        end)
    elseif source_type == "CP_Hero_Archer" then
        local level = rank(source, "chain_arrow")
        chain(source, target, raw, level == 5 and 10 or level)
    elseif source_type == "CP_Hero_Pyromancer" then
        if target.hitpoints > 0 and mobile(target) then
            target.variables.cp_burn_turns = rank(source, "ember_trail") + 1
            target.variables.cp_burn_source = source.id
        end
        local scale = ({ 0.1, 0.25, 0.5, 1, 2 })[rank(source, "fireburst")]
        if scale then splash(source, target, raw, "fire", function(unit) if distance(target, unit) == 1 then return scale end end) end
    elseif source_type == "CP_Hero_Shieldbearer" then
        local level = rank(source, "aftershock")
        local scales = ({ { 0.25 }, { 0.5 }, { 0.5, 0.25 }, { 0.5, 0.25, 0.125 }, { 1, 0.5, 0.25 } })[level]
        if scales then splash(source, target, raw, "impact", function(unit) return scales[math.min(distance(source, unit), distance(target, unit))] end) end
        if rank(source, "shock") > 0 then shock_effect(source, (source.variables.cp_shock_chain or 0) + 1) end
    elseif source_type == "CP_Hero_Duelist" then
        local level = rank(source, "critical_strike")
        if level > 0 and level < 5 and target.hitpoints > 0 and mathx.random(100) <= 10 * level then
            local retreat = rank(source, "fleet_footwork")
            if target.hitpoints <= damage and retreat > 0 then source.moves = retreat end
            harm(target, damage, source)
        end
    elseif source_type == "CP_Hero_Javelineer" then
        local level = rank(source, "javelin_fan")
        if level > 0 then fan(source, target, raw, level) end
    end
end

return combat
