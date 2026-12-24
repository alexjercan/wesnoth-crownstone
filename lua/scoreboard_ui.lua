--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local tags = wml.tag
local scoreboard = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/scoreboard.lua")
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

local function local_player()
    local side, full_view = wesnoth.interface.get_viewing_side()
    local player = side and wesnoth.sides[side]
    -- An observer can change the viewed team, but does not control that side.
    if not full_view and player and player.is_local and player.controller == "human" then return player, side end
end

local function local_team()
    local player, side = local_player()
    if not player then return end
    local rows = scoreboard.team_rows(side)
    if #rows > 0 then return player.user_team_name, rows, scoreboard.team_kills(side) end
end

local function can_use_live_menu()
    -- Replay disables player commands, even when its view is a recorded human side.
    return wesnoth.current.synced_state ~= "unsynced" or wesnoth.current.user_can_invoke_commands
end

function ui.can_open()
    return can_use_live_menu() and local_team() ~= nil
end

local function label(text, style, wrap_at)
    return tags.label { label = text, definition = style, use_markup = false,
        wrap = wrap_at ~= nil, characters_per_line = wrap_at }
end

local function cell(widget, alignment, gap)
    return tags.column { horizontal_alignment = alignment or "center", border = "top,bottom,left,right",
        border_size = gap or 4, widget }
end

local function block(widget)
    return tags.row { tags.column { horizontal_grow = true, widget } }
end

local function hero_name(row)
    return hero_names[row.hero_type] or wesnoth.unit_types[row.hero_type].name
end

local function hero_cell(row, side)
    local live = wesnoth.units.find_on_map { side = row.side, type = row.hero_type, canrecruit = true }[1]
    local hero = live and live.__cfg or wml.variables["cp_respawn_" .. row.side .. ".unit"]
    local image = hero and hero.image or wesnoth.unit_types[row.hero_type].image
    return cell(tags.grid { tags.row {
        cell(tags.image { label = image .. "~RC(magenta>" .. side.color .. ")~SCALE(24,24)" }, nil, 0),
        cell(label(hero_name(row), nil, 14), "left"),
    } }, "left", 2)
end

local function player_name(player)
    local name = player.__cfg.current_player
    if name and name ~= "" then return name end
    return player.controller == "ai" and _ "AI" or "-"
end

local metrics = {
    { field = "last_hits", heading = _ "Last hits" },
    { field = "gold_earned", heading = _ "Gold earned" },
    { field = "hero_damage_dealt", heading = _ "Hero damage" },
    { field = "damage_taken", heading = _ "Damage taken" },
    { field = "healing_done", heading = _ "Healing done" },
}

-- TEAM_KILLS are the hero kills by towers and lane creeps.
local function team_totals(rows, team_kills)
    local total = { kills = 0, deaths = 0, assists = 0 }
    for _, metric in ipairs(metrics) do total[metric.field] = 0 end
    for _, row in ipairs(rows) do
        for field in pairs(total) do total[field] = total[field] + (row[field] or 0) end
    end
    total.kills = total.kills + team_kills
    return total
end

local function append_score(cells, row, style)
    cells[#cells + 1] = cell(label(string.format("%d/%d/%d", row.kills, row.deaths, row.assists), style))
    for _, metric in ipairs(metrics) do
        cells[#cells + 1] = cell(label(tostring(row[metric.field] or 0), style), "right")
    end
end

local function team_table(name, rows, totals, team_kills, live)
    local headings = {
        cell(label(_ "Side", "default_bold")),
        cell(label(_ "Player", "default_bold"), "left"),
        cell(label(_ "Hero", "default_bold"), "left"),
        cell(label(_ "Level", "default_bold")),
        cell(label(_ "K/D/A", "default_bold")),
    }
    local heading_wrap = not live and 8 or nil
    for _, metric in ipairs(metrics) do
        headings[#headings + 1] = cell(label(metric.heading, "default_bold", heading_wrap), "right")
    end
    local table_rows = { tags.row(headings) }
    for _, row in ipairs(rows) do
        local player = wesnoth.sides[row.side]
        local cells = {
            cell(label(tostring(row.side))), cell(label(player_name(player), nil, 14), "left"),
            hero_cell(row, player), cell(label(tostring(row.rank or 0))),
        }
        append_score(cells, row)
        table_rows[#table_rows + 1] = tags.row(cells)
    end
    if team_kills > 0 then
        local cells = { cell(tags.spacer {}), cell(label(_ "Towers and creeps", nil, 14), "left"),
            cell(tags.spacer {}), cell(tags.spacer {}), cell(label(tostring(team_kills))) }
        for _index = 1, #metrics do cells[#cells + 1] = cell(tags.spacer {}) end
        table_rows[#table_rows + 1] = tags.row(cells)
    end
    local footer = { cell(tags.spacer {}), cell(label(_ "Team total", "default_bold"), "left"),
        cell(tags.spacer {}), cell(tags.spacer {}) }
    append_score(footer, totals, "default_bold")
    table_rows[#table_rows + 1] = tags.row(footer)
    return block(tags.panel { tags.grid {
        tags.row { cell(label(name, "default_bold", 44), "left") },
        block(tags.grid(table_rows)),
    } })
end

local function show_tables(title, header, sections)
    local layout = { tags.row { cell(label(title, "title"), "left") } }
    if header then layout[#layout + 1] = header end
    layout[#layout + 1] = block(tags.scrollbar_panel {
        vertical_scrollbar_mode = "initial_auto", horizontal_scrollbar_mode = "initial_auto",
        tags.definition(sections),
    })
    layout[#layout + 1] = tags.row { cell(tags.button { id = "ok", label = _ "Close" }, "right") }
    gui.show_dialog {
        maximum_width = "(screen_width - 24)", maximum_height = "(screen_height - 24)",
        tags.tooltip { id = "tooltip_large" }, tags.helptip { id = "tooltip_large" },
        tags.grid(layout),
    }
end

function ui.open()
    local context = wesnoth.current.synced_state
    -- An unsynced menu fired during a synced event temporarily enters local_choice.
    if context ~= "unsynced" and context ~= "local_choice" then return end
    if not can_use_live_menu() then return end
    local team, rows, team_kills = local_team()
    if not rows then return end
    show_tables(_ "Team Scoreboard", nil, { team_table(team, rows, team_totals(rows, team_kills), team_kills, true) })
end

local awards = {
    { field = "kills", format = _ "Most kills: $player ($value)" },
    { field = "assists", format = _ "Most assists: $player ($value)" },
    { field = "last_hits", format = _ "Most creep last hits: $player ($value)" },
}

local function hero_player(row)
    return stringx.vformat(_ "$player ($hero, side $side)", {
        side = row.side, player = player_name(wesnoth.sides[row.side]), hero = hero_name(row),
    })
end

function ui.show_result(result)
    local teams, highlights = scoreboard.match_summary()
    if not teams then return end
    local winner = stringx.vformat(_ "Winning team: $team", { team = wesnoth.sides[result.winner_side].user_team_name })
    local turn = stringx.vformat(_ "Final turn: $turn", { turn = result.turn })
    local sections, names, totals = {}, {}, {}
    for i, team in ipairs(teams) do
        names[i] = wesnoth.sides[team.side].user_team_name
        totals[i] = team_totals(team.rows, team.team_kills)
        sections[#sections + 1] = team_table(names[i], team.rows, totals[i], team.team_kills)
    end
    local score = stringx.vformat(_ "Hero kills: $first $kills1 : $kills2 $second", {
        first = names[1], kills1 = totals[1].kills, kills2 = totals[2].kills, second = names[2],
    })
    if next(highlights) then
        local lines = { tags.row { cell(label(_ "Highlights", "default_bold"), "left") } }
        for _, award in ipairs(awards) do
            local row = highlights[award.field]
            if row then
                local text = stringx.vformat(award.format, { player = hero_player(row), value = row[award.field] })
                lines[#lines + 1] = tags.row { cell(label(text, nil, 60), "left", 2) }
            end
        end
        sections[#sections + 1] = block(tags.panel { tags.grid(lines) })
    end
    local banner = block(tags.panel { tags.grid {
        tags.row { cell(label(winner, "default_bold", 44), "left"), cell(label(turn), "right") },
        tags.row { cell(label(score, nil, 48), "left"), cell(tags.spacer {}) },
    } })
    -- Replay can restore the recording client's local controller flags.
    -- Use the recorded winner, not a local Victory or Defeat heading.
    show_tables(_ "Match Result", banner, sections)
end

return ui
