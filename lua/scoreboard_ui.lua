--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local tags = wml.tag
local scoreboard = wesnoth.dofile("~add-ons/wesnoth_moba/lua/scoreboard.lua")
local ui = {}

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

local function hero_cell(hero, side)
    return cell(tags.grid { tags.row {
        cell(tags.image { label = hero.image .. "~RC(magenta>" .. side.color .. ")~SCALE(32,32)" }),
        cell(label(hero.name, nil, 18), "left"),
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
        cell(label(_ "K", "default_bold")), cell(label(_ "D", "default_bold")),
        cell(label(_ "A", "default_bold")), cell(label(_ "LH", "default_bold")),
    } }
    for _, row in ipairs(rows) do
        local player = wesnoth.sides[row.side]
        local name = player.__cfg.current_player
        if not name or name == "" then name = player.controller == "ai" and _ "AI" or "-" end
        columns[#columns + 1] = tags.row {
            cell(label(tostring(row.side))), cell(label(name, nil, 20), "left"),
            hero_cell(wesnoth.unit_types[row.hero_type], player),
            stat(row.kills), stat(row.deaths), stat(row.assists), stat(row.last_hits),
        }
    end

    gui.show_dialog {
        maximum_width = 580, maximum_height = 360,
        tags.tooltip { id = "tooltip_large" }, tags.helptip { id = "tooltip_large" },
        tags.grid {
            tags.row { cell(label(_ "Team Scoreboard", "title"), "left") },
            tags.row { cell(label(team, "default_bold"), "left") },
            tags.row { cell(tags.grid(columns), "left") },
            tags.row { cell(label(_ "K: Kills   D: Deaths   A: Assists   LH: Creep last hits", nil, 48), "left") },
            tags.row { cell(tags.button { id = "ok", label = _ "Close" }, "right") },
        },
    }
end

return ui
