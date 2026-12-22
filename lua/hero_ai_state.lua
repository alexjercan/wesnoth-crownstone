-- Game-state features for the hero AI decision trees in lua/hero_guides.lua.
-- Everything here only reads state, so AI evaluation may call it. Features use
-- public information: drafted heroes, held items, the scoreboard, structures and
-- units that the side can see.
local shop = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop.lua")
local state = {}

local HERO_SLOTS = 6
local PLACEHOLDER = "CP_Hero_Placeholder"
local MAGICAL = { fire = true, cold = true, arcane = true }
local DIVERS = { CP_Hero_Duelist = true, CP_Hero_Rider = true }
local CONTROL_HEROES = { CP_Hero_Pyromancer = true }

-- The hero of a side, on the map or waiting for respawn. Returns the unit or
-- the stored config, and its type.
local function hero_of(side)
    local hero = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
    if hero then return hero, hero.type end
    local stored = wml.variables["cp_respawn_" .. side .. ".unit"]
    if stored and stored.type then return stored, stored.type end
end

-- Held items. A dead hero is a stored config; its items count again after respawn.
local function inventory(hero)
    if type(hero) == "userdata" then return shop.inventory(hero) end
    return {}
end

-- Hero sides that play, split into own team and enemy team.
function state.sides(side)
    local team = wesnoth.sides[side].team_name
    local own, enemy = {}, {}
    for other = 1, HERO_SLOTS do
        local player = wesnoth.sides[other]
        if player and player.controller ~= "null" then
            if player.team_name == team then own[#own + 1] = other else enemy[#enemy + 1] = other end
        end
    end
    return own, enemy
end

-- True when every playing hero side has drafted a hero.
function state.draft_done(side)
    local own, enemy = state.sides(side)
    for _, list in ipairs { own, enemy } do
        for _, other in ipairs(list) do
            local _, kind = hero_of(other)
            if not kind or kind == PLACEHOLDER then return false end
        end
    end
    return true
end

local function weapon(kind)
    local unit_type = wesnoth.unit_types[kind]
    local attack = unit_type and unit_type.attacks[1]
    return attack and attack.type, attack and attack.range
end

-- Scoreboard field of a side, or 0.
local function score(side, field)
    return wml.variables["cp_scoreboard.slot_" .. side .. "." .. field] or 0
end

-- The lane of each own hero side. lane_of(side) comes from hero_ai_plan.
function state.features(side, lane_of)
    local own, enemy = state.sides(side)
    local f = { enemy_magic = 0, enemy_pierce = 0, enemy_ranged = 0, enemy_divers = 0, enemy_control = 0,
        gold_lead = 0, death_lead = 0, lane_allies = 0, turn = wesnoth.current.turn }
    local known = 0
    for _, other in ipairs(enemy) do
        local hero, kind = hero_of(other)
        if kind and kind ~= PLACEHOLDER then
            known = known + 1
            local damage, range = weapon(kind)
            if MAGICAL[damage] then f.enemy_magic = f.enemy_magic + 1 end
            if damage == "pierce" then f.enemy_pierce = f.enemy_pierce + 1 end
            if range == "ranged" then f.enemy_ranged = f.enemy_ranged + 1 end
            if DIVERS[kind] then f.enemy_divers = f.enemy_divers + 1 end
            if CONTROL_HEROES[kind] then f.enemy_control = f.enemy_control + 1 end
            for _, id in pairs(inventory(hero)) do
                local item = shop.item(id)
                if item and item.effects.control then f.enemy_control = f.enemy_control + 1 end
            end
        end
    end
    if known > 0 then
        f.enemy_magic, f.enemy_pierce, f.enemy_ranged = f.enemy_magic / known, f.enemy_pierce / known, f.enemy_ranged / known
    end
    local own_gold, enemy_gold = 0, 0
    for _, other in ipairs(own) do own_gold = own_gold + score(other, "gold_earned") end
    for _, other in ipairs(enemy) do enemy_gold = enemy_gold + score(other, "gold_earned") end
    f.gold_lead = own_gold / math.max(1, #own) - enemy_gold / math.max(1, #enemy)
    f.death_lead = score(side, "deaths") - score(side, "kills")
    if lane_of then
        local mine = lane_of(side)
        for _, other in ipairs(own) do
            if other ~= side and lane_of(other) == mine then f.lane_allies = f.lane_allies + 1 end
        end
    end
    return f
end

local LANES = { "north", "south" }
local THREAT_RADIUS = 4

local function opposing(team)
    return team == "sw" and "ne" or "sw"
end

-- The outermost standing tower of a team in a lane, or nil.
local function front_tower(team, lane)
    for _, kind in ipairs { "outer_tower", "inner_tower", "gate", "base_tower" } do
        local unit = wesnoth.units.get(team .. "_" .. lane .. "_" .. kind)
        if unit then return unit end
    end
end

-- Threat near a structure: 3 per enemy hero and 1 per enemy creep in range.
local function threat(near, enemies)
    local total = 0
    for _, unit in ipairs(enemies) do
        if wesnoth.map.distance_between(unit.x, unit.y, near.x, near.y) <= THREAT_RADIUS then
            total = total + (unit.variables.cp_hero and 3 or 1)
        end
    end
    return total
end

-- Lane features for the lane decision tree. home is the side's assigned lane.
-- lane_of(other) gives the current lane of an allied hero side. Returns the
-- features and the targets: the most threatened base structure and the lane
-- to push.
function state.lane_features(side, home, lane_of)
    local team = wesnoth.sides[side].team_name
    local foe = opposing(team)
    local other = home == "north" and "south" or "north"
    local enemies = {}
    for _, unit in ipairs(wesnoth.units.find_on_map { wml.tag.filter_vision { side = side, visible = true } }) do
        if wesnoth.sides.is_enemy(side, unit.side) and (unit.variables.cp_hero or unit.variables.cp_lane)
            and not unit.variables.cp_camp then
            enemies[#enemies + 1] = unit
        end
    end
    local f = { lane_pressure = 0, other_pressure = 0, other_allies = 0, base_pressure = 0, enemy_barracks_lost = 0 }
    local targets = {}
    local home_tower, other_tower = front_tower(team, home), front_tower(team, other)
    if home_tower then f.lane_pressure = threat(home_tower, enemies) end
    if other_tower then f.other_pressure = threat(other_tower, enemies) end
    local own = state.sides(side)
    for _, ally in ipairs(own) do
        if ally ~= side and lane_of(ally) == other then f.other_allies = f.other_allies + 1 end
    end
    -- Threat in the other lane that its allied heroes do not match.
    f.other_need = f.other_pressure - 3 * f.other_allies
    -- Base: the base towers and the Crownstone. Each enemy counts once.
    local base = {}
    for _, id in ipairs { team .. "_north_base_tower", team .. "_south_base_tower", team .. "_crownstone" } do
        local unit = wesnoth.units.get(id)
        if unit then base[#base + 1] = unit end
    end
    local worst
    for _, structure in ipairs(base) do
        local value = threat(structure, enemies)
        if value > 0 and (not worst or value > worst) then worst, targets.defend = value, structure.id end
    end
    for _, unit in ipairs(enemies) do
        for _, structure in ipairs(base) do
            if wesnoth.map.distance_between(unit.x, unit.y, structure.x, structure.y) <= THREAT_RADIUS then
                f.base_pressure = f.base_pressure + (unit.variables.cp_hero and 3 or 1)
                break
            end
        end
    end
    -- Push: a lane whose enemy barracks is down. Prefer the lane with fewer
    -- enemy towers left, then the home lane.
    local best
    for _, lane in ipairs(LANES) do
        if not wesnoth.units.get(foe .. "_" .. lane .. "_barracks") then
            f.enemy_barracks_lost = f.enemy_barracks_lost + 1
            local left = 0
            for _, kind in ipairs { "outer_tower", "inner_tower", "gate", "base_tower" } do
                if wesnoth.units.get(foe .. "_" .. lane .. "_" .. kind) then left = left + 1 end
            end
            if not best or left < best or (left == best and lane == home) then best, targets.push = left, lane end
        end
    end
    return f, targets
end

-- Evaluate a named condition. A leading ! negates it.
function state.test(conditions, name, features)
    local negate = name:sub(1, 1) == "!"
    local rule = assert(conditions[negate and name:sub(2) or name], "Unknown AI condition: " .. name)
    local value, limit = features[rule.feature] or 0, rule.value
    local result
    if rule.op == ">=" then result = value >= limit
    elseif rule.op == "<=" then result = value <= limit
    elseif rule.op == ">" then result = value > limit
    elseif rule.op == "<" then result = value < limit
    else result = value == limit end
    if negate then return not result end
    return result
end

-- Features as one sorted "name=value" line for logs.
function state.describe(features)
    local names = {}
    for name in pairs(features) do names[#names + 1] = name end
    table.sort(names)
    local parts = {}
    for i, name in ipairs(names) do
        local value = features[name]
        parts[i] = name .. "=" .. (math.type(value) == "float" and string.format("%.2f", value) or tostring(value))
    end
    return table.concat(parts, " ")
end

return state
