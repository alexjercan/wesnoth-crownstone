--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local tags = wml.tag
local scoreboard = wesnoth.dofile("~add-ons/wesnoth_moba/lua/scoreboard.lua")
local ui = {}
local hero_names = {
    CP_Hero_Vanguard = _ "Vanguard",
    CP_Hero_Archer = _ "Archer",
    CP_Hero_Pyromancer = _ "Pyromancer",
    CP_Hero_Shieldbearer = _ "Shieldbearer",
    CP_Hero_Duelist = _ "Duelist",
    CP_Hero_Rider = _ "Rider",
    CP_Hero_Javelineer = _ "Javelineer",
    CP_Hero_General = _ "General",
    CP_Hero_Frostcaller = _ "Frostcaller",
    CP_Hero_Lightkeeper = _ "Lightkeeper",
}

local function local_team()
    local side, full_view = wesnoth.interface.get_viewing_side()
    local player = side and wesnoth.sides[side]
    -- An observer can change the viewed team, but does not control that side.
    if full_view or not player or not player.is_local or player.controller ~= "human" then return end
    local rows = scoreboard.team_rows(side)
    if #rows > 0 then return player.user_team_name, rows end
end

function ui.can_open()
    return local_team() ~= nil
end

local function label(text, style, wrap_at)
    return tags.label { label = text, definition = style, use_markup = false,
        wrap = wrap_at ~= nil, characters_per_line = wrap_at }
end

local function cell(widget, alignment, gap)
    return tags.column { horizontal_alignment = alignment or "center", border = "bottom,left,right",
        border_size = gap or 5, widget }
end

local function stat(value)
    return cell(label(tostring(value), "default_bold"))
end

local function hero_cell(row, side)
    local hero_type = wesnoth.unit_types[row.hero_type]
    local live = wesnoth.units.find_on_map { side = row.side, type = row.hero_type, canrecruit = true }[1]
    local hero = live and live.__cfg or wml.variables["cp_respawn_" .. row.side .. ".unit"]
    local image = hero and hero.image or hero_type.image
    return cell(tags.grid { tags.row {
        cell(tags.image { label = image .. "~RC(magenta>" .. side.color .. ")~SCALE(32,32)" }),
        cell(label(hero_names[row.hero_type] or hero_type.name, nil, 18), "left"),
    } }, "left")
end

function ui.open()
    local context = wesnoth.current.synced_state
    -- An unsynced menu fired during a synced event temporarily enters local_choice.
    if context ~= "unsynced" and context ~= "local_choice" then return end
    local team, rows = local_team()
    if not rows then return end

    local columns = { tags.row {
        cell(label(_ "Side", "default_bold")),
        cell(label(_ "Player", "default_bold"), "left"),
        cell(label(_ "Hero", "default_bold"), "left"),
        cell(label(_ "KDA", "default_bold")), cell(label(_ "Last Hits", "default_bold")),
    } }
    for i, row in ipairs(rows) do
        local player = wesnoth.sides[row.side]
        local name = player.__cfg.current_player
        if not name or name == "" then name = player.controller == "ai" and _ "AI" or "-" end
        columns[i + 1] = tags.row {
            cell(label(tostring(row.side))), cell(label(name, nil, 20), "left"),
            hero_cell(row, player),
            stat(string.format("%d/%d/%d", row.kills, row.deaths, row.assists)), stat(row.last_hits),
        }
    end

    gui.show_dialog {
        maximum_width = 580, maximum_height = 360,
        tags.tooltip { id = "tooltip_large" }, tags.helptip { id = "tooltip_large" },
        tags.grid {
            tags.row { cell(label(_ "Team Scoreboard", "title"), "left") },
            tags.row { cell(label(team, "default_bold"), "left") },
            tags.row { cell(tags.grid(columns), "left") },
            tags.row { cell(tags.button { id = "ok", label = _ "Close" }, "right") },
        },
    }
end

return ui
