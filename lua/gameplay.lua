--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local actions = wesnoth.wml_actions
local tags = wml.tag
local state = wml.variables
local select_hero = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_selection.lua")
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local hero_traits = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
local hero_combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
local creeps = wesnoth.require("~add-ons/wesnoth-crownstone/lua/creeps.lua")
local rework_support = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_rework_support.lua")
local shop = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop.lua")
local shop_control = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_control.lua")
local shop_effects = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local shop_ui = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop_ui.lua")
local combat_auras = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/combat_auras.lua")
local inspect_ui = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/inspect_unit.lua")
local scoreboard = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/scoreboard.lua")
local scoreboard_ui = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/scoreboard_ui.lua")
local announce_kill = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/kill_chat.lua")
local hero_ai_plan = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_ai_plan.lua")

local HERO_SLOTS = 6
local WAVE_INTERVAL = 5
local BONUS_INTERVAL = 5
local MELEE_PER_WAVE = 3
local RANGED_PER_WAVE = 2
local HERO_REGEN = { 1, 2, 3, 5, 8 }
local TOWER_RADIUS = 3
local tower_pulses = {
    CP_Outer_Tower = 8,
    CP_Inner_Tower = 16,
    CP_Base_Tower = 24,
}
local FOUNTAIN_RADIUS = 2
local FOUNTAIN_HEAL = 10
local TOWER_ABILITY = "cp_tower_aura"
local TOWER_RECOVERY = 2
local AURA_EDGES = "structures/aura-edges.png"
local UNDEAD_FOUNTAIN_TINT = "~CS(41,-57,8)"
-- Keep the stock silhouette, darken the masonry, and recolor the lantern separately.
local UNDEAD_LIGHTHOUSE_MOD = "GS()~CS(-28,-20,-7)"
    .. "~BLIT(scenery/lighthouse.png~CROP(23,16,24,16)~CS(-79,13,5),23,16)"
local edge_directions = { "n", "ne", "se", "s", "sw", "nw" }
local HERO_PLACEHOLDER = "CP_Hero_Placeholder"
local HERO_ROSTER = {
    "CP_Hero_Vanguard", "CP_Hero_Archer", "CP_Hero_Pyromancer", "CP_Hero_Shieldbearer",
    "CP_Hero_Duelist", "CP_Hero_Rider", "CP_Hero_Javelineer", "CP_Hero_General",
    "CP_Hero_Frostcaller", "CP_Hero_Lightkeeper",
}
local lanes = { "north", "south" }
local armies = { [7] = "sw", [8] = "ne" }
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

local update_night_vision = hero_traits.update_night_vision

function actions.cp_update_vision()
    local phase = wesnoth.schedule.get_time_of_day(nil).id
    local night = phase == "first_watch" or phase == "second_watch"
    if (state.cp_night == true) == night then return end
    state.cp_night = night
    for _, unit in ipairs(wesnoth.units.find_on_map {}) do
        if unit.variables.cp_hero or unit.variables.cp_lane or tower_pulses[unit.type] then
            update_night_vision(unit)
        end
    end
    -- Even an ally that has not taken its turn yet can share stale fog data.
    -- Refog the normal view without removing any permanent home-base overrides.
    for _, side in ipairs(wesnoth.sides.find {}) do side:place_fog({}, true) end
    actions.redraw { clear_shroud = true }
end

function actions.cp_rework_enter_hex()
    local ctx = wesnoth.current.event_context
    local unit = wesnoth.units.get(ctx.x1, ctx.y1)
    if not unit or not unit.variables.cp_hero_rework then actions.allow_undo {}; return end
    if hero_traits.update_woodcraft_vision(unit) then actions.disallow_undo {} else actions.allow_undo {} end
end

local function put_at(unit, id, fixed)
    local x, y = location(id)
    if not fixed then x, y = wesnoth.paths.find_vacant_hex(x, y, unit) end
    if not x or not y then return false end
    wesnoth.units.to_map(unit, x, y)
    return true
end

local function draw_aura(tx, ty, radius, name)
    for _, hex in ipairs(wesnoth.map.find { x = tx, y = ty, radius = radius }) do
        local image
        for i, dir in ipairs(edge_directions) do
            local neighbor = wesnoth.map.get_direction(hex.x, hex.y, dir)
            if wesnoth.map.distance_between(tx, ty, neighbor.x, neighbor.y) > radius then
                local edge = string.format("%s~CROP(%d,0,72,72)", AURA_EDGES, (i - 1) * 72)
                image = image and image .. "~BLIT(" .. edge .. ",0,0)" or edge
            end
        end
        if image then
            actions.item {
                x = hex.x, y = hex.y, image = image, name = name,
                visible_in_fog = false, redraw = false,
            }
        end
    end
end

local function structure(side, id, type_id)
    local unit = wesnoth.units.create { id = id, type = type_id, side = side, random_traits = false, upkeep = "loyal" }
    unit.status.invulnerable = type_id ~= "CP_Outer_Tower"
    if tower_pulses[type_id] then unit.resting = false end
    if side == 8 and tower_pulses[type_id] then
        unit:add_modification("object", {
            id = "cp_undead_lighthouse",
            tags.effect { apply_to = "image_mod", add = UNDEAD_LIGHTHOUSE_MOD },
        })
    elseif side == 8 and type_id == "CP_Fountain" then
        unit:add_modification("object", {
            id = "cp_undead_fountain",
            tags.effect { apply_to = "image_mod", add = UNDEAD_FOUNTAIN_TINT:sub(2) },
        })
    end
    put_at(unit, id, true)
end

local function unlock(id)
    local unit = wesnoth.units.get(id)
    if unit then unit.status.invulnerable = false end
end

local function setup_fountain(side, team)
    structure(side, team .. "_fountain", "CP_Fountain")
    local fx, fy = location(team .. "_fountain")
    local cx, cy = location(team .. "_crownstone")
    local name = _ "Fountain Shop"
    local tint = team == "ne" and UNDEAD_FOUNTAIN_TINT or ""
    draw_aura(fx, fy, FOUNTAIN_RADIUS, "cp_aura_" .. team .. "_fountain")
    for _, spire in ipairs { "a", "b" } do
        local x, y = location(team .. "_fountain_spire_" .. spire)
        actions.item { x = x, y = y, image = "structures/fountain-spire.png" .. tint, visible_in_fog = false, redraw = false }
    end
    wesnoth.map.add_label {
        x = fx, y = fy, text = _ "Fountain", team_name = team, color = "126,242,219", immutable = true,
    }
    actions.lift_fog {
        x = cx, y = cy, radius = 4, multiturn = true,
        tags["or"] { x = fx, y = fy, radius = FOUNTAIN_RADIUS + 1 },
        tags.filter_side { team_name = team },
    }
    actions.set_menu_item {
        id = "cp_" .. team .. "_shop",
        description = name,
        synced = false,
        tags.filter_location { x = fx, y = fy, radius = FOUNTAIN_RADIUS },
        tags.show_if {
            tags.have_unit {
                side = "$side_number", canrecruit = true,
                tags.filter_wml { tags.variables { cp_hero = true } },
                tags.filter_side { team_name = team },
                tags.filter_location { x = fx, y = fy, radius = FOUNTAIN_RADIUS },
            },
        },
        tags.command { tags.cp_open_shop {} },
    }
end

local function refresh_shop_equipment(hero)
    shop_effects.refresh(hero)

    -- In 1.18, redraw alone does not invalidate the sidebar or gold counter.
    -- Refresh the displayed hero, or re-highlight the current hover hex.
    local displayed = wesnoth.interface.get_displayed_unit()
    local x, y = wesnoth.interface.get_hovered_hex()
    if displayed and displayed.id == hero.id and not displayed.hidden then
        x, y = displayed.x, displayed.y
    end
    if x then wesnoth.interface.highlight_hex(x, y) end
    actions.redraw { clear_shroud = false }
end

wesnoth.custom_synced_commands.cp_shop_transaction = function(choice)
    if shop.transact(choice.hero_id, choice) then
        refresh_shop_equipment(wesnoth.units.get(choice.hero_id))
    end
end

function actions.cp_open_shop()
    local hero = wesnoth.units.find_on_map { side = wesnoth.current.side, canrecruit = true }[1]
    if not hero then return end

    -- Saved menus can still invoke this action as a synced event.
    if wesnoth.current.synced_state == "synced" then
        local selected_index
        repeat
            local applied, _, keep_open = shop.interact(hero.id, function(view)
                local choice
                choice, selected_index = shop_ui.choose(view, selected_index)
                if choice then choice.keep_open = true end
                return choice
            end)
            if not applied then return end
            refresh_shop_equipment(hero)
        until not keep_open
        return
    end

    if not wesnoth.current.user_can_invoke_commands then return end
    local view = shop.status(hero.id)
    if not view then return end
    shop_ui.open(view, function(choice)
        choice.hero_id = hero.id
        wesnoth.sync.invoke_command("cp_shop_transaction", choice)
        return shop.status(hero.id)
    end)
end

local aura_view = wesnoth.require("~add-ons/wesnoth-crownstone/lua/aura_view.lua")

local function visible_to(unit, side)
    return not side or not wesnoth.sides[side] or unit:matches {
        tags.filter_vision { side = side, visible = true },
    }
end

local function inspectable_unit(x, y)
    -- Keep the viewer's fog and concealment checks even in a full-map view.
    local viewer = wesnoth.interface.get_viewing_side()
    if not viewer or not wesnoth.sides[viewer] then return nil end
    local unit = wesnoth.units.get(x, y)
    if aura_view.visible(unit, viewer) then return unit end
end

-- The location filter gets the menu hex, not the selected or hovered unit.
function cp_can_inspect_unit(x, y)
    return inspectable_unit(x, y) ~= nil
end

function cp_can_open_scoreboard()
    return scoreboard_ui.can_open()
end

function actions.cp_open_scoreboard()
    scoreboard_ui.open()
end

function actions.cp_setup()
    actions.set_menu_item {
        id = "cp_scoreboard",
        description = _ "Team Scoreboard",
        synced = false,
        tags.filter_location { lua_function = "cp_can_open_scoreboard" },
        tags.command { tags.cp_open_scoreboard {} },
    }
    actions.set_menu_item {
        id = "cp_inspect_unit",
        description = _ "Inspect Unit",
        synced = false,
        use_hotkey = false,
        tags.filter_location { lua_function = "cp_can_inspect_unit" },
        tags.command { tags.cp_inspect_unit {} },
    }
    -- Make the public roster, structures, and creeps available in Help.
    for _, id in ipairs(HERO_ROSTER) do wesnoth.add_known_unit(id) end
    for _, id in ipairs {
        "CP_Outer_Tower", "CP_Inner_Tower", "CP_Base_Tower", "CP_Barracks", "CP_Crownstone", "CP_Fountain",
    } do wesnoth.add_known_unit(id) end
    for _, team in ipairs { "SW", "NE" } do
        for _, role in ipairs { "Creep", "Ranged" } do
            for tier = 0, 2 do wesnoth.add_known_unit("CP_" .. team .. "_" .. role .. "_" .. tier) end
        end
    end
    for side = 1, HERO_SLOTS do
        local player = wesnoth.sides[side]
        if player.controller ~= "null" then
            local hero = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
            if not hero then
                hero = wesnoth.units.create {
                    type = HERO_PLACEHOLDER, side = side, canrecruit = true, random_traits = false,
                }
                put_at(hero, tostring(side), false)
            end
            hero.status.invulnerable = true
            hero.resting = false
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
            if state.cp_no_outer_towers then
                unlock(prefix .. "_inner_tower")
            else
                structure(side, prefix .. "_outer_tower", "CP_Outer_Tower")
            end
            structure(side, prefix .. "_base_tower", "CP_Base_Tower")
            structure(side, prefix .. "_barracks", "CP_Barracks")
        end
        setup_fountain(side, team)
    end
end

local function draft_hero(side)
    local placeholder = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
    if not placeholder then return end
    local available = {}
    for _, id in ipairs(HERO_ROSTER) do
        if not state["cp_draft." .. id] then available[#available + 1] = id end
    end
    assert(available[1], "No undrafted heroes remain")
    local use_rework = state.cp_hero_rework == true
    local catalog = use_rework and progression.rework_catalog or progression.catalog
    local chosen
    if wesnoth.sides[side].controller == "ai" then
        chosen = hero_ai_plan.draft(side, available) or available[1]
    else
        chosen = select_hero(available, side, catalog)
    end
    state["cp_draft." .. chosen] = side
    local x, y = placeholder.x, placeholder.y
    local hero = wesnoth.units.create {
        id = placeholder.id, type = chosen, side = side, canrecruit = true, random_traits = false, upkeep = "loyal",
    }
    hero.variables.cp_hero = true
    progression.initialize(hero, use_rework)
    update_night_vision(hero)
    hero.resting = false
    hero.moves = 0
    hero.attacks_left = 0
    placeholder:erase()
    wesnoth.units.to_map(hero, x, y)
    scoreboard.enroll(hero)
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
    combat_auras.attach(unit)
    update_night_vision(unit)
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

local function put_at_fountain(hero, side)
    local x, y = location(tostring(side))
    local fx, fy = location(armies[army_for(side)] .. "_fountain")
    local map = wesnoth.current.map
    local best, distance
    for _, hex in ipairs(wesnoth.map.find { x = fx, y = fy, radius = FOUNTAIN_RADIUS }) do
        local d = wesnoth.map.distance_between(x, y, hex.x, hex.y)
        if (not distance or d < distance) and not wesnoth.units.get(hex.x, hex.y)
            and hero:movement_on(map[hex]) <= hero.max_moves then
            best, distance = hex, d
        end
    end
    if not best then return false end
    wesnoth.units.to_map(hero, best.x, best.y)
    return true
end

local function respawn_hero(side, turn)
    local key = respawn_key(side)
    if not state[key .. ".turn"] or state[key .. ".turn"] > turn then return end
    local cfg = state[key .. ".unit"]
    local hero = wesnoth.units.create(cfg)
    -- A hero killed by a WML effect during combat is saved with its combat snapshot.
    hero_combat.clear_combat_state(hero)
    rework_support.clear(hero)
    hero.variables.cp_rescue_moves = nil
    hero.variables.cp_ghost_revealed = nil
    shop_control.clear(hero)
    hero_combat.clear_rework_debuffs(hero)
    combat_auras.attach(hero)
    update_night_vision(hero)
    hero.hitpoints = hero.max_hitpoints
    hero.moves = hero.max_moves
    hero.attacks_left = hero.max_attacks
    hero.status.poisoned = false
    hero.status.slowed = false
    hero.status.petrified = false
    hero.status.unhealable = false
    hero.status.uncovered = false
    hero_combat.clear_burn(hero)
    hero.resting = false
    hero.variables.cp_safe_turns = 0
    hero.variables.cp_took_damage = nil
    if put_at_fountain(hero, side) then
        local x, y = location(tostring(side))
        actions.remove_item { x = x, y = y, image = key }
        respawn_label(side, "")
        state[key] = nil
    end
end

local aura_overlay = wesnoth.require("~add-ons/wesnoth-crownstone/lua/aura_overlay.lua")
local sidebar = wesnoth.interface.game_display
local in_planned_map, actual_report = false, {}

-- In 1.18, layout refreshes report_clock before applying planned moves,
-- then refreshes invalidated reports in name order inside the future map.
-- This theme-only marker runs before report_clock in that second pass.
function sidebar.cp_aura_layout_guard()
    in_planned_map = true
    return {}
end

local function local_report(viewer, full)
    local coverage = aura_overlay.update(viewer, full)
    local status = {}
    if coverage then status[#status + 1] = coverage end
    local unit = wesnoth.interface.get_displayed_unit()
    if not aura_view.visible(unit, viewer) then return status end
    local aura_status = aura_view.status(unit, viewer)
    if aura_status then status[#status + 1] = aura_status end
    if not unit.variables.cp_hero then return status end
    local slots = shop.inventory(unit)
    for slot = 1, shop.capacity do
        local item = shop.item(slots[slot])
        if item then
            local tooltip = item.name .. "\n" .. item.effect_text:gsub(" pp", "%%")
            if not item.stack_duplicates then
                tooltip = tooltip .. "\n" .. _ "Bonuses from duplicate copies do not stack."
            end
            status[#status + 1] = tags.element {
                image = item.image .. "~SCALE(12,12)", tooltip = tooltip,
            }
        end
    end
    return status
end

function sidebar.report_clock()
    if in_planned_map then
        in_planned_map = false
    else
        actual_report = local_report(wesnoth.interface.get_viewing_side())
    end
    return actual_report
end

-- The stock HP tooltip evaluates live resistance against all sources. Keep
-- its HP text, but direct aura recipients to the filtered resistance table.
local stock_unit_hp = sidebar.unit_hp
function sidebar.unit_hp()
    local unit = wesnoth.interface.get_displayed_unit()
    local viewer = wesnoth.interface.get_viewing_side()
    if not aura_view.visible(unit, viewer) then return {} end
    local report = stock_unit_hp()
    if unit.variables.cp_hero or unit.variables.cp_lane then
        for element in wml.child_range(report, "element") do
            element.tooltip = _ "Right-click and choose Inspect Unit to see resistances from visible sources."
        end
    end
    return report
end

local function tower_in_range(unit, tower)
    return wesnoth.map.distance_between(unit.x, unit.y, tower.x, tower.y) <= TOWER_RADIUS
end

local function at_fountain(unit, fx, fy)
    return wesnoth.map.distance_between(unit.x, unit.y, fx, fy) <= FOUNTAIN_RADIUS
end

local function show_aura_status(status, column, tooltip)
    status[#status + 1] = tags.element {
        image = string.format("structures/aura-status.png~CROP(%d,0,16,16)", column * 16),
        tooltip = tooltip,
    }
end

-- This preview is local UI only. Do not reveal a tower through fog or change unit state.
local shop_status = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop_status.lua")
local stock_unit_status = wesnoth.interface.game_display.unit_status
function wesnoth.interface.game_display.unit_status()
    local unit = wesnoth.interface.get_displayed_unit()
    if not unit then return {} end
    local status = stock_unit_status()
    local hero = unit.variables.cp_hero
    if not hero and not unit.variables.cp_lane then return status end
    local viewer, full = wesnoth.interface.get_viewing_side()
    if not full and not visible_to(unit, viewer) then return status end
    local vars = unit.variables
    local marked_by = vars.cp_guiding_side
    if marked_by and (full or not wesnoth.sides[viewer] or not wesnoth.sides.is_enemy(viewer, marked_by)) then
        status[#status + 1] = tags.element {
            image = "attacks/faerie-fire.png~SCALE(16,16)",
            tooltip = _ "Guiding Light: The next strike by another allied hero uses the accuracy bonus and spends the mark, hit or miss.",
        }
    end
    if vars.cp_rescue_moves and (full or not wesnoth.sides[viewer] or not wesnoth.sides.is_enemy(viewer, unit.side)) then
        status[#status + 1] = tags.element {
            image = "icons/boots_elven.png~SCALE(16,16)",
            tooltip = stringx.vformat(_ "Rescue Beacon: Grants $moves extra movement points at the start of this hero's next turn.",
                { moves = vars.cp_rescue_moves }),
        }
    end
    if hero then
        status[#status + 1] = tags.element {
            image = "icons/amla-default.png~SCALE(16,16)", tooltip = progression.progress_text(unit),
        }
        local buffer = unit.variables.cp_temporary_hp or 0
        if unit.type == "CP_Hero_Vanguard" and buffer > 0 then
            status[#status + 1] = tags.element {
                image = "icons/helmet_great2.png~SCALE(16,16)",
                tooltip = stringx.vformat(_ "Temporary HP: $hp remaining. Damage uses these HP first.", { hp = buffer }),
            }
        end
        -- Readiness depends on actual adjacency, including concealed enemies.
        -- Describe the rule without exposing that state on the sidebar.
        if unit.type == "CP_Hero_Javelineer" and unit.side == viewer and unit.variables.cp_hero_rework
            and hero_traits.rank(unit, "pinpoint_throw") > 0 then
            status[#status + 1] = tags.element {
                image = "attacks/spear-simple.png~SCALE(16,16)",
                tooltip = _ "Pinpoint Throw: If no enemy is adjacent at turn start, the first throw when you attack gains accuracy. Combat or turn end consumes the bonus.",
            }
        end
    end

    local frozen = unit.variables.cp_frozen_crossing
    if frozen then
        local lost = unit.variables.cp_frozen_moves_lost
        local tooltip = _ "Frozen Crossing: Loses up to $moves movement points on its next turn (minimum 1 remains)."
        if unit.variables.cp_frozen_move_limit then
            tooltip = lost and _ "Frozen Crossing: Lost $moves movement points at the start of this turn. Ends this turn."
                or _ "Frozen Crossing: Movement reduced by up to $moves points (minimum 1 remains). Ends this turn."
        end
        status[#status + 1] = tags.element {
            image = "attacks/iceball.png~SCALE(16,16)",
            tooltip = stringx.vformat(tooltip, { moves = lost or frozen }),
        }
    end

    local major, other = shop_status.read(unit, viewer)
    for _, entry in ipairs(major) do
        if entry.image then status[#status + 1] = tags.element { image = entry.image, tooltip = entry.text } end
    end
    if #other > 0 then
        local tips = { tostring(shop_status.title) }
        for _, entry in ipairs(other) do tips[#tips + 1] = tostring(entry.text) end
        status[#status + 1] = tags.element { image = shop_status.summary_image, tooltip = table.concat(tips, "\n") }
    end

    local burn = unit.variables.cp_burn_turns or 0
    if burn > 0 then
        local brand_damage = unit.variables.cp_burn_damage
        local tooltip = brand_damage
            and _ "Ember Brand: Takes $damage damage at the start of each of its affected turns. Ticks remaining: $ticks. Reapplying refreshes the brand. Does not stack."
            or _ "Burning: Takes $damage damage at the start of its next turn unless cleansed. Ticks remaining: $ticks."
        status[#status + 1] = tags.element {
            image = brand_damage and "attacks/sword-flaming.png~SCALE(16,16)" or "attacks/fireball.png~SCALE(16,16)",
            tooltip = stringx.vformat(tooltip, { damage = brand_damage or 2, ticks = burn }),
        }
    end
    local damage = 0
    for _, tower in ipairs(wesnoth.units.find_on_map { ability = TOWER_ABILITY }) do
        if wesnoth.sides.is_enemy(unit.side, tower.side) and tower_in_range(unit, tower) and visible_to(tower, viewer) then
            damage = math.max(damage, tower_pulses[tower.type])
        end
    end
    local fx, fy = location(armies[army_for(unit.side)] .. "_fountain")
    if hero and at_fountain(unit, fx, fy) then
        show_aura_status(status, 2, _ "Fountain Aura: Recovers up to 10 HP at the start of this hero's turn. The Fountain Shop is available inside the mint outline.")
    end
    if damage > 0 then
        show_aura_status(status, 1, stringx.vformat(_ "Tower Threat: Takes $hp damage at the start of the enemy tower army's turn.", { hp = damage }))
    end
    return status
end

local function mark_damage(unit, amount, from_hero_or_tower)
    if not unit or not amount or amount <= 0 then return end
    if tower_pulses[unit.type] or (unit.variables.cp_hero and from_hero_or_tower) then
        unit.variables.cp_took_damage = true
    end
    if unit.variables.cp_hero or tower_pulses[unit.type] then
        rework_support.spend(unit, amount)
    end
end

function actions.cp_combat_damage(cfg)
    local amount = tonumber(state.damage_inflicted)
    local ctx = wesnoth.current.event_context
    local attacker = wesnoth.units.get(ctx.x1, ctx.y1)
    local defender = wesnoth.units.get(ctx.x2, ctx.y2)
    local source, victim = attacker, defender
    if not cfg.defender then source, victim = defender, attacker end
    hero_combat.finish_strike_healing(victim, amount)
    local pre_hit_hp = victim and victim.hitpoints + (amount or 0)
    if amount ~= nil then hero_combat.rework_strike(source, victim, true, cfg.defender) end
    if amount == 0 then return end
    mark_damage(victim, amount, source and (source.variables.cp_hero or tower_pulses[source.type]))
    if pre_hit_hp then scoreboard.damage(source, victim, math.min(amount or 0, pre_hit_hp)) end
    -- Initiating heroes resolve their weapon's hit effects before Cold Snap
    -- can remove the target. Other strikes have no offensive-hit callback work.
    local strike = wml.get_child(ctx, cfg.defender and "weapon" or "second_weapon")
    if not cfg.defender or not (source and source.variables.cp_hero) then
        hero_combat.direct_rework_hit(source, victim, amount, cfg.defender, strike and strike.type)
    end
    if not cfg.defender and victim and victim.valid then
        hero_combat.retaliation_hit(source, victim, amount, strike and strike.range)
    end
end

function actions.cp_end_turn()
    local side = wesnoth.current.side
    shop_control.end_turn(side)
    hero_combat.end_rework_control(side)
    for _, unit in ipairs(wesnoth.units.find_on_map { side = side }) do
        if unit.variables.cp_hero or tower_pulses[unit.type] then unit.resting = false end
    end
end

local function hero_recovery(unit, fx, fy, preview)
    local turns = unit.variables.cp_safe_turns or 0
    if unit.variables.cp_took_damage then
        turns = 0
    elseif wesnoth.current.turn > 1 and not unit.status.poisoned then
        turns = math.min(turns + 1, #HERO_REGEN)
    end
    if not preview then
        unit.variables.cp_took_damage = nil
        unit.variables.cp_safe_turns = turns
    end
    if at_fountain(unit, fx, fy) then return FOUNTAIN_HEAL end
    local heal = shop_effects.outside_recovery(unit)
    if turns > 0 and not unit.status.poisoned then
        heal = heal + HERO_REGEN[turns] + shop_effects.recovery(unit)
    end
    return heal
end

function actions.cp_inspect_unit()
    if wesnoth.current.synced_state == "synced" then return end
    local ctx = wesnoth.current.event_context
    local unit = inspectable_unit(ctx.x1, ctx.y1)
    if not unit then return end
    local recovery
    if unit.variables.cp_hero and not wesnoth.sides.is_enemy(wesnoth.interface.get_viewing_side(), unit.side) then
        local fx, fy = location(armies[army_for(unit.side)] .. "_fountain")
        recovery = hero_recovery(unit, fx, fy, true)
    end
    inspect_ui.show(unit, shop, recovery)
end

local function item_healing(unit, side, rescues, contributions)
    local heal, cleanse_burn = 0, false
    if wesnoth.sides.is_enemy(unit.side, side) then return heal, cleanse_burn end
    for x, y in wesnoth.map.iter_adjacent(wesnoth.current.map, unit.x, unit.y) do
        local source = wesnoth.units.get(x, y)
        if source and source.side == side and source.variables.cp_hero then
            local hp, cleanse = shop_effects.ally_healing(source)
            heal = heal + hp
            if contributions and hp > 0 then contributions[#contributions + 1] = { source = source, amount = hp } end
            cleanse_burn = cleanse_burn or cleanse
            if rescues and hp > 0 then rework_support.rescue_candidate(rescues, source, unit) end
        end
    end
    return heal, cleanse_burn
end

local function clear_item_burn(unit)
    local was_burning = (unit.variables.cp_burn_turns or 0) > 0
    hero_combat.clear_burn(unit)
    -- The Burn halo disappears on every cleanse. Only float a label when
    -- the unit cannot also receive a green healing number on the same hex.
    if was_burning and unit.hitpoints >= unit.max_hitpoints and hero_combat.item_feedback_visible(unit) then
        actions.floating_text { x = unit.x, y = unit.y, text = _ "Burn removed", color = "0,255,0" }
    end
end

-- Only the active side can take a Burn tick now. Other allies are cleansed with healing below.
local function cleanse_item_burn(side)
    for _, unit in ipairs(wesnoth.units.find_on_map { side = side }) do
        if (unit.variables.cp_hero or unit.variables.cp_lane) and (unit.variables.cp_burn_turns or 0) > 0 then
            local _, cleanse = item_healing(unit, side)
            if cleanse then clear_item_burn(unit) end
        end
    end
end

local function needs_cleanse(unit)
    local vars, status = unit.variables, unit.status
    return status.poisoned or status.slowed or status.petrified
        or (vars.cp_burn_turns or 0) > 0 or vars.cp_cold_snap or vars.cp_guiding_side
        or vars.cp_frozen_crossing or vars.cp_frozen_move_limit
        or vars.cp_shop_slow_turn or vars.cp_shop_pin_turn or vars.cp_shop_daze_turn
end

local function apply_pulses(side, burn_cleansed)
    local towers = wesnoth.units.find_on_map { ability = TOWER_ABILITY }
    table.sort(towers, function(a, b) return a.id < b.id end)
    local fx, fy = location(armies[army_for(side)] .. "_fountain")
    local viewer, full = wesnoth.interface.get_viewing_side()
    local animator, audible_heal
    local recoveries, hits, rescues, cleanses = {}, {}, {}, {}
    local function animate(unit, flag, amount, color)
        if full or visible_to(unit, viewer) then
            animator = animator or wesnoth.units.create_animator()
            animator:add(unit, flag, "hit", { value = math.abs(amount), text = string.format("%+d", amount), color = color })
            return true
        end
    end
    local function queue_recovery(unit, heal, contributions)
        local gained = math.min(heal, unit.max_hitpoints - unit.hitpoints)
        if gained > 0 then
            recoveries[#recoveries + 1] = { unit = unit, amount = gained, contributions = contributions }
            if animate(unit, "cp_recovery", gained, { 0, 255, 0 }) then audible_heal = true end
        end
    end
    for _, tower in ipairs(towers) do
        if tower.side == side then
            if wesnoth.current.turn > 1 and not tower.variables.cp_took_damage and not tower.status.poisoned then
                queue_recovery(tower, TOWER_RECOVERY)
            end
            tower.variables.cp_took_damage = nil
        end
    end
    for _, unit in ipairs(wesnoth.units.find_on_map {}) do
        local hero = unit.variables.cp_hero
        if hero or unit.variables.cp_lane then
            local support, cleanse, healer = hero_traits.restoration(unit, side)
            if hero and healer then rework_support.rescue_candidate(rescues, healer, unit) end
            local contributions = {}
            if healer then contributions[1] = { source = healer, amount = support } end
            local item_heal, cleanse_burn = item_healing(unit, side, hero and rescues, contributions)
            if cleanse and (burn_cleansed[unit.id] or needs_cleanse(unit)) and (full or visible_to(unit, viewer)) then
                cleanses[#cleanses + 1] = unit
            end
            if cleanse or (hero and unit.side == side and at_fountain(unit, fx, fy)) then
                shop_control.cleanse(unit)
            end
            if cleanse then
                hero_combat.clear_rework_debuffs(unit)
                unit.status.poisoned = false
                unit.status.slowed = false
                unit.status.petrified = false
            end
            if cleanse then hero_combat.clear_burn(unit)
            elseif cleanse_burn then clear_item_burn(unit) end
            if hero and unit.side == side then support = support + hero_recovery(unit, fx, fy) end
            queue_recovery(unit, support + item_heal, contributions)
            local attacker, damage = nil, 0
            for _, tower in ipairs(towers) do
                local pulse = tower_pulses[tower.type]
                if tower.side == side and pulse > damage and tower_in_range(unit, tower)
                    and wesnoth.sides.is_enemy(unit.side, tower.side) then
                    attacker, damage = tower, pulse
                end
            end
            if attacker and not unit.status.invulnerable then
                local burn = attacker.side == 7
                animate(unit, burn and "cp_burn_pulse" or "cp_poison_pulse",
                    -math.min(damage, unit.hitpoints), burn and { 255, 125, 45 } or { 175, 233, 85 })
                hits[#hits + 1] = { unit = unit, amount = damage, tower = attacker.id }
            end
        end
    end
    if audible_heal then wesnoth.audio.play("heal.wav") end
    if animator then animator:run() end
    for _, recovery in ipairs(recoveries) do
        recovery.unit.hitpoints = recovery.unit.hitpoints + recovery.amount
        local remaining = recovery.amount
        for _, contribution in ipairs(recovery.contributions or {}) do
            local credited = math.min(remaining, contribution.amount)
            scoreboard.heal(contribution.source, credited)
            remaining = remaining - credited
        end
    end
    local cleanse_label = _ "Cleansed"
    for _, unit in ipairs(cleanses) do
        wesnoth.interface.float_label(unit.x, unit.y, cleanse_label, "135,215,255")
    end
    rework_support.grant_rescues(rescues)
    for _, hit in ipairs(hits) do
        local unit = hit.unit
        scoreboard.damage(nil, unit, math.min(hit.amount, unit.hitpoints))
        if unit.hitpoints <= hit.amount then
            actions.kill { id = unit.id, fire_event = true, tags.secondary_unit { id = hit.tower } }
        else
            unit.hitpoints = unit.hitpoints - hit.amount
            mark_damage(unit, hit.amount, true)
        end
    end
end

function actions.cp_before_refresh()
    scoreboard.before_refresh(wesnoth.current.side)
    for _, unit in ipairs(wesnoth.units.find_on_map { side = "7,8" }) do
        creeps.restore_level(unit)
        creeps.remove_stock_special(unit)
    end
    -- Older saves can contain stock units spawned by the inherited Plague.
    for _, unit in ipairs(wesnoth.units.find_on_map { side = 8, type = "Walking Corpse" }) do
        unit:erase()
    end
end

function actions.cp_refresh()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    scoreboard.after_refresh(side)
    if turn == 1 and side <= HERO_SLOTS and wesnoth.sides[side].controller ~= "null" then
        draft_hero(side)
    end
    hero_combat.expire_stains(turn)
    hero_combat.refresh_rework_control(side)
    rework_support.expire(side)
    rework_support.start(side)
    for _, unit in ipairs(wesnoth.units.find_on_map { side = side, canrecruit = true }) do
        if unit.variables.cp_hero_rework then
            unit.variables.cp_ghost_revealed = nil
            update_night_vision(unit)
            hero_traits.update_woodcraft_vision(unit)
        end
    end
    -- Burn ticks on the recipient's turn before recovery, unless a healer on that side cleanses it.
    cleanse_item_burn(side)
    apply_pulses(side, hero_combat.burn_turn(side))
    if armies[side] then
        if turn % WAVE_INTERVAL == 0 then
            spawn_wave(side, turn // WAVE_INTERVAL)
        end
    elseif wesnoth.sides[side].controller ~= "null" then
        respawn_hero(side, turn)
        progression.refresh(side)
        hero_ai_plan.prepare(side)
        hero_ai_plan.shop(side)
    end
    rework_support.moves(side)
    hero_combat.apply_frozen_moves(side)
    shop_control.refresh(side)
end

function actions.cp_show_match_result()
    local context = wesnoth.current.synced_state
    if context ~= "unsynced" and context ~= "local_choice" then return end
    local result = state.cp_match_result
    if not result then return end
    scoreboard_ui.show_result(result)
end

local function conclude(loser)
    if state.cp_match_result then return end
    state.cp_match_result = { winner_side = loser == "sw" and 8 or 7, turn = wesnoth.current.turn }
    local results = {
        linger_mode = false,
        carryover_report = false,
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
    local streak = scoreboard.death(victim, killer)
    if killer and killer.variables.cp_hero and army_for(killer.side) ~= army_for(victim.side) then
        local moves_before_kill = killer.moves
        local momentum, used_momentum = hero_combat.momentum(killer, victim)
        hero_combat.shop_kill(killer, victim, used_momentum)
        hero_combat.cap_frozen_moves(killer)
        shop_control.cap_pin_moves(killer, moves_before_kill)
        local bounty = victim.variables.cp_hero and (20 + 2 * progression.hero_rank(victim)) or structure_gold[victim.type]
        if victim.variables.cp_lane then bounty = creeps.bounty(victim) end
        local caption, color
        if bounty then
            local player = wesnoth.sides[killer.side]
            player.gold = player.gold + bounty
            scoreboard.earn_gold(killer.side, bounty)
            caption, color = string.format(tostring(_ "+%d gold"), bounty), "255,220,80"
        end
        if momentum then
            local viewer, full = wesnoth.interface.get_viewing_side()
            if full or visible_to(killer, viewer) then
                local name = momentum == 5 and _ "Unbroken Charge" or _ "Momentum"
                local label = stringx.vformat(_ "$skill: $moves MP, 1 attack", { skill = name, moves = killer.moves })
                caption = caption and (tostring(label) .. "\n" .. caption) or label
                color = "135,215,255"
            end
        end
        if caption then
            actions.floating_text { x = killer.x, y = killer.y, text = caption, color = color }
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
        local delay = 1 + math.floor(progression.hero_rank(victim) / 4)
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
    if streak then announce_kill(killer, victim, streak) end
end
