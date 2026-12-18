--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local actions = wesnoth.wml_actions
local tags = wml.tag
local state = wml.variables

local HERO_SLOTS = 6
local WAVE_INTERVAL = 5
local BONUS_INTERVAL = 5
local MELEE_PER_WAVE = 3
local RANGED_PER_WAVE = 2
local HERO_REGEN = 2
local TOWER_RADIUS = 3
local TOWER_HEAL = 4
local TOWER_DAMAGE = 8
local FOUNTAIN_RADIUS = 2
local FOUNTAIN_HEAL = 8
local TOWER_TYPES = "CP_Outer_Tower,CP_Inner_Tower,CP_Base_Tower"
local FALLBACK_HERO = "CP_Hero_Vanguard"
local lanes = { "north", "south" }
local armies = { [7] = "sw", [8] = "ne" }
local creep_gold = { [0] = 5, [1] = 4, [2] = 3 }
local structure_gold = { CP_Inner_Tower = 25, CP_Outer_Tower = 25, CP_Base_Tower = 25, CP_Barracks = 35 }

local function opposing(team)
    return team == "sw" and "ne" or "sw"
end

local function army_for(side)
    if armies[side] then return side end
    return side % 2 == 1 and 7 or 8
end

local function location(id)
    local loc = assert(wesnoth.current.map.special_locations[id], "Missing Crownstone map location: " .. id)
    return loc[1], loc[2]
end

local function put_at(unit, id, fixed)
    local x, y = location(id)
    if not fixed then x, y = wesnoth.paths.find_vacant_hex(x, y, unit) end
    if not x or not y then return false end
    wesnoth.units.to_map(unit, x, y)
    return true
end

local function structure(side, id, type_id)
    local unit = wesnoth.units.create { id = id, type = type_id, side = side, random_traits = false, upkeep = "loyal" }
    unit.status.invulnerable = type_id ~= "CP_Outer_Tower"
    put_at(unit, id, true)
end

local function unlock(id)
    local unit = wesnoth.units.get(id)
    if unit then unit.status.invulnerable = false end
end

local function setup_fountain(team)
    local fx, fy = location(team .. "_fountain")
    local sx, sy = location(team .. "_shop")
    local cx, cy = location(team .. "_crownstone")
    local name = _ "Fountain Shop"
    actions.item { x = fx, y = fy, image = "scenery/well.png", redraw = false }
    wesnoth.map.add_label { x = fx, y = fy, text = _ "Fountain", team_name = team, immutable = true }
    wesnoth.map.add_label {
        x = sx, y = sy, text = _ "Shop", team_name = team, color = "93,166,255", immutable = true,
    }
    actions.lift_fog {
        x = cx, y = cy, radius = 4, multiturn = true,
        tags["or"] { x = fx, y = fy, radius = FOUNTAIN_RADIUS + 1 },
        tags.filter_side { team_name = team },
    }
    actions.set_menu_item {
        id = "cp_" .. team .. "_shop",
        description = name,
        tags.filter_location { x = fx, y = fy, radius = FOUNTAIN_RADIUS },
        tags.show_if {
            tags.have_unit {
                side = "$side_number", canrecruit = true,
                tags.filter_side { team_name = team },
                tags.filter_location { x = fx, y = fy, radius = FOUNTAIN_RADIUS },
            },
        },
        tags.command {
            tags.message { speaker = "narrator", caption = name, message = _ "TODO: Items will be available in a later version." },
        },
    }
end

function actions.cp_setup()
    for side = 1, HERO_SLOTS do
        local player = wesnoth.sides[side]
        if player.controller ~= "null" then
            local hero = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
            if not hero then
                hero = wesnoth.units.create {
                    type = FALLBACK_HERO, side = side, canrecruit = true,
                    generate_name = true, random_traits = false,
                }
                put_at(hero, tostring(side), false)
            end
            hero.variables.cp_hero = true
            hero.upkeep = "loyal"
            player.recruit = {}
        end
    end
    for side = 7, 8 do
        local team = armies[side]
        structure(side, team .. "_crownstone", "CP_Crownstone")
        for _, lane in ipairs(lanes) do
            local prefix = team .. "_" .. lane
            structure(side, prefix .. "_inner_tower", "CP_Inner_Tower")
            structure(side, prefix .. "_outer_tower", "CP_Outer_Tower")
            structure(side, prefix .. "_base_tower", "CP_Base_Tower")
            structure(side, prefix .. "_barracks", "CP_Barracks")
        end
        setup_fountain(team)
    end
end

local function creep_tier(team, lane)
    local enemy = opposing(team)
    if not wesnoth.units.get(enemy .. "_" .. lane .. "_barracks") then
        local other = lane == "north" and "south" or "north"
        return wesnoth.units.get(enemy .. "_" .. other .. "_barracks") and 1 or 2
    end
    return 0
end

local function spawn_creep(side, lane, tier, wave_number, ranged)
    local team = armies[side]
    local role = ranged and "Ranged" or "Creep"
    local unit = wesnoth.units.create {
        type = "CP_" .. team:upper() .. "_" .. role .. "_" .. tier,
        side = side, random_traits = false, upkeep = "loyal",
    }
    unit.variables.cp_lane = lane
    unit.variables.cp_wave = wave_number
    put_at(unit, team .. "_" .. lane .. "_wave", false)
end

local function spawn_wave(side, wave_number)
    for _, lane in ipairs(lanes) do
        local tier = creep_tier(armies[side], lane)
        for _ = 1, MELEE_PER_WAVE do spawn_creep(side, lane, tier, wave_number, false) end
        for _ = 1, RANGED_PER_WAVE do spawn_creep(side, lane, tier, wave_number, true) end
        if wave_number % BONUS_INTERVAL == 0 then
            spawn_creep(side, lane, math.min(2, tier + 1), wave_number, false)
        end
    end
end

local function respawn_key(side)
    return "cp_respawn_" .. side
end

local function respawn_label(side, text)
    local x, y = location(tostring(side))
    wesnoth.map.add_label {
        x = x, y = y, text = text, color = "245,222,140", immutable = true,
        team_name = armies[army_for(side)], visible_in_fog = false,
    }
end

function actions.cp_countdowns()
    for side = 1, HERO_SLOTS do
        local due = state[respawn_key(side) .. ".turn"]
        if due then respawn_label(side, tostring(math.max(0, due - wesnoth.current.turn))) end
    end
end

local function respawn_hero(side, turn)
    local key = respawn_key(side)
    if not state[key .. ".turn"] or state[key .. ".turn"] > turn then return end
    local cfg = state[key .. ".unit"]
    local hero = wesnoth.units.create(cfg)
    hero.hitpoints = hero.max_hitpoints
    hero.moves = hero.max_moves
    hero.attacks_left = hero.max_attacks
    hero.status.poisoned = false
    hero.status.slowed = false
    if put_at(hero, tostring(side), false) then
        local x, y = location(tostring(side))
        actions.remove_item { x = x, y = y, image = key }
        respawn_label(side, "")
        state[key] = nil
    end
end

local function tower_aura(side)
    local towers = wesnoth.units.find_on_map { type = TOWER_TYPES }
    table.sort(towers, function(a, b) return a.id < b.id end)
    local fx, fy = location(armies[army_for(side)] .. "_fountain")
    for _, unit in ipairs(wesnoth.units.find_on_map { side = side }) do
        local hero = unit.variables.cp_hero
        if hero or unit.variables.cp_lane then
            local heal = hero and HERO_REGEN or 0
            local attacker
            for _, tower in ipairs(towers) do
                if wesnoth.map.distance_between(unit.x, unit.y, tower.x, tower.y) <= TOWER_RADIUS then
                    if wesnoth.sides.is_enemy(side, tower.side) then
                        attacker = attacker or tower
                    else
                        heal = math.max(heal, TOWER_HEAL)
                    end
                end
            end
            if hero and wesnoth.map.distance_between(unit.x, unit.y, fx, fy) <= FOUNTAIN_RADIUS then
                heal = FOUNTAIN_HEAL
            end
            unit.hitpoints = math.min(unit.max_hitpoints, unit.hitpoints + heal)
            if attacker and not unit.status.invulnerable then
                if unit.hitpoints <= TOWER_DAMAGE then
                    actions.kill { id = unit.id, fire_event = true, tags.secondary_unit { id = attacker.id } }
                else
                    unit.hitpoints = unit.hitpoints - TOWER_DAMAGE
                end
            end
        end
    end
end

function actions.cp_refresh()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    tower_aura(side)
    if armies[side] then
        if (turn - 1) % WAVE_INTERVAL == 0 then
            spawn_wave(side, (turn - 1) // WAVE_INTERVAL + 1)
        end
    elseif wesnoth.sides[side].controller ~= "null" then
        respawn_hero(side, turn)
    end
end

local function conclude(loser)
    local results = {
        linger_mode = false,
        carryover_report = false,
        end_text = loser == "sw" and _ "Northeast wins!" or _ "Southwest wins!",
    }
    for side = 1, 8 do
        local lost = armies[army_for(side)] == loser
        results[#results + 1] = tags.result { side = side, result = lost and "defeat" or "victory" }
    end
    actions.endlevel(results)
end

function actions.cp_death()
    local ctx = wesnoth.current.event_context
    local victim = wesnoth.units.get(ctx.x1, ctx.y1)
    if not victim then return end
    local killer = ctx.x2 and ctx.y2 and wesnoth.units.get(ctx.x2, ctx.y2)
    if killer and killer.variables.cp_hero and army_for(killer.side) ~= army_for(victim.side) then
        local bounty = victim.variables.cp_hero and 20 or structure_gold[victim.type]
        if victim.variables.cp_lane then bounty = creep_gold[victim.level] end
        if bounty then
            local player = wesnoth.sides[killer.side]
            player.gold = player.gold + bounty
            actions.floating_text {
                x = killer.x, y = killer.y,
                text = string.format(tostring(_ "+%d gold"), bounty), color = "255,220,80",
            }
        end
    end
    if victim.type == "CP_Outer_Tower" then
        unlock((victim.id:gsub("_outer_tower$", "_inner_tower")))
    elseif victim.type == "CP_Inner_Tower" then
        unlock((victim.id:gsub("_inner_tower$", "_barracks")))
        local team = armies[victim.side]
        for _, lane in ipairs(lanes) do unlock(team .. "_" .. lane .. "_base_tower") end
    elseif victim.type == "CP_Base_Tower" then
        local team = armies[victim.side]
        for _, lane in ipairs(lanes) do
            local guard = wesnoth.units.get(team .. "_" .. lane .. "_base_tower")
            if guard and guard.id ~= victim.id then return end
        end
        unlock(team .. "_crownstone")
    elseif victim.type == "CP_Crownstone" then
        conclude(armies[victim.side])
    elseif victim.variables.cp_hero then
        local key = respawn_key(victim.side)
        local delay = math.min(10, 1 + math.floor(math.log(math.max(1, victim.level), 2)))
        local cfg = victim.__cfg
        state[key .. ".unit"] = cfg
        state[key .. ".turn"] = wesnoth.current.turn + delay
        local x, y = location(tostring(victim.side))
        actions.item {
            x = x, y = y, name = key, image = cfg.image .. "~GS()",
            team_name = armies[army_for(victim.side)], visible_in_fog = false, redraw = false,
        }
        respawn_label(victim.side, tostring(delay))
    end
end
