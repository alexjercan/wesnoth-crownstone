local child, children = wml.get_child, wml.child_array
local test = {}
local scoreboard = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/scoreboard.lua")
local metrics = { "last_hits", "gold_earned", "hero_damage_dealt", "damage_taken", "healing_done" }

local function text(column)
    local label = assert(child(column, "label"))
    assert(not label.use_markup, "Scoreboard labels must not interpret player names as markup")
    return tostring(label.label)
end

local function section_rows(section)
    return children(child(child(child(section, "column"), "panel"), "grid"), "row")
end

local function inspect_dialog(cfg, result)
    local dialog = children(child(cfg, "grid"), "row")
    local close = #dialog
    assert(close == (result and 4 or 3) and child(child(dialog[close], "column"), "button").id == "ok",
        "Missing dialog Close button")
    local scroller = child(child(dialog[close - 1], "column"), "scrollbar_panel")
    return text(child(dialog[1], "column")), children(child(scroller, "definition"), "row"), dialog[2]
end

local function check_table(section, expected, viewing_side, missing_names)
    local rows = children(child(child(section_rows(section)[2], "column"), "grid"), "row")
    -- Team kills have their own row, but only if there are any.
    local team_kills = expected.team_kills or 0
    assert(#rows == #expected + 2 + (team_kills > 0 and 1 or 0), "Scoreboard shows unexpected rows")
    local headers = children(rows[1], "column")
    local headings = { "Side", "Player", "Hero", "Level", "K/D/A", "Last hits", "Gold earned", "Hero damage",
        "Damage taken", "Healing done" }
    assert(#headers == #headings, "Wrong number of scoreboard columns")
    for i, heading in ipairs(headings) do
        assert(text(headers[i]) == heading, "Wrong scoreboard heading or order")
    end
    local kills, deaths, assists = 0, 0, 0
    local totals = { 0, 0, 0, 0, 0 }
    for i, want in ipairs(expected) do
        local fields = children(rows[i + 1], "column")
        assert(#fields == #headers, "Wrong number of fields in the scoreboard row")
        local slot = tonumber(text(fields[1]))
        local name = missing_names and (slot == viewing_side and "-" or "AI") or "Player <" .. want[1] .. ">"
        assert(slot == want[1] and text(fields[2]) == name, "Wrong side or player")
        local hero = children(child(child(fields[3], "grid"), "row"), "column")
        assert(text(hero[2]) == want[2]:match("^CP_Hero_(.+)$"), "Wrong short hero name")
        local unit = wesnoth.units.find_on_map { side = slot, canrecruit = true }[1]
        local cfg = unit and unit.__cfg or wml.variables["cp_respawn_" .. slot .. ".unit"]
        local icon = assert(child(hero[1], "image")).label
        assert(cfg and cfg.type == want[2] and filesystem.image_size(cfg.image), "Missing hero art")
        assert(icon == cfg.image .. "~RC(magenta>" .. wesnoth.sides[slot].color .. ")~SCALE(24,24)",
            "Wrong hero icon or team color")
        local row = scoreboard.player_row(slot)
        assert(text(fields[4]) == tostring(row.rank), "Wrong rank")
        assert(text(fields[5]) == ("%d/%d/%d"):format(want[3], want[4], want[5]), "Wrong KDA")
        assert(text(fields[6]) == tostring(want[6]), "Wrong last hits")
        kills, deaths, assists = kills + want[3], deaths + want[4], assists + want[5]
        for j, field in ipairs(metrics) do
            assert(text(fields[j + 5]) == tostring(row[field]), "Wrong field: " .. field)
            totals[j] = totals[j] + row[field]
        end
    end
    if team_kills > 0 then
        local fields = children(rows[#rows - 1], "column")
        assert(#fields == #headers and text(fields[2]) == "Towers and creeps" and text(fields[5]) == tostring(team_kills),
            "Wrong team kill row")
        kills = kills + team_kills
    end
    local footer = children(rows[#rows], "column")
    assert(text(footer[2]) == "Team total" and text(footer[5]) == ("%d/%d/%d"):format(kills, deaths, assists),
        "Wrong KDA totals")
    for i, value in ipairs(totals) do
        assert(text(footer[i + 5]) == tostring(value), "Wrong total: " .. metrics[i])
    end
end

local function check_live(cfg, expected, viewing_side, missing_names)
    local title, sections = inspect_dialog(cfg, false)
    assert(title == "Team Scoreboard" and #sections == 1, "Unexpected live scoreboard sections")
    check_table(sections[1], expected, viewing_side, missing_names)
    local headings = children(child(child(section_rows(sections[1])[2], "column"), "grid"), "row")[1]
    for i, heading in ipairs(children(headings, "column")) do
        if i >= 6 then assert(not child(heading, "label").wrap, "Live scoreboard wrapped a metric heading") end
    end
end

-- Exercise the real [set_menu_item] entry and rendering with local display inputs
-- substituted for the headless test. The actual engine still dispatches the menu.
function test.check(viewing_side, expected)
    local get_viewing_side, sides, show_dialog = wesnoth.interface.get_viewing_side, wesnoth.sides, gui.show_dialog
    local full_view, is_local, controller = false, true, "human"
    local shown, missing_names
    local before = wml.tostring(wml.variables.cp_scoreboard)
    local ok, err = pcall(function()
        wesnoth.interface.get_viewing_side = function() return viewing_side, full_view end
        wesnoth.sides = setmetatable({}, { __index = function(_, key)
            if type(key) ~= "number" or not sides[key] then return sides[key] end
            return setmetatable({ __cfg = { current_player = missing_names and "" or "Player <" .. key .. ">" },
                is_local = key == viewing_side and is_local,
                controller = missing_names and key ~= viewing_side and "ai" or controller }, {
                __index = function(_, field) return sides[key][field] end,
            })
        end })
        gui.show_dialog = function(cfg)
            assert(wesnoth.current.synced_state == "local_choice", "Menu opened a dialog from the synced context")
            shown = cfg
        end

        wesnoth.wml_actions.cp_open_scoreboard()
        assert(not shown, "A synced action opened a local dialog")
        local hex = wesnoth.current.map.special_locations["1"]
        assert(unit_test.fire_wml_menu_item("cp_scoreboard", hex.x, hex.y), "Missing scoreboard menu item")
        check_live(assert(shown, "Menu item did not open a dialog"), expected)
        shown, missing_names = nil, true
        assert(unit_test.fire_wml_menu_item("cp_scoreboard", hex.x, hex.y))
        check_live(assert(shown, "Missing dialog for unnamed players"), expected, viewing_side, missing_names)
        shown, missing_names = nil, false

        wesnoth.sync.run_unsynced(function()
            local function expect_denied()
                assert(not cp_can_open_scoreboard(), "Scoreboard menu visible to a disallowed viewer")
                unit_test.fire_wml_menu_item("cp_scoreboard", hex.x, hex.y)
                wesnoth.wml_actions.cp_open_scoreboard()
                assert(not shown, "A disallowed viewer could open the scoreboard")
            end
            full_view = true
            expect_denied()
            full_view, is_local = false, false -- Observer using single-team fog.
            expect_denied()
            is_local, controller = true, "ai"
            expect_denied()
            controller, viewing_side = "human", 5 -- Empty hero slot.
            expect_denied()
        end)
        assert(wml.tostring(wml.variables.cp_scoreboard) == before, "Opening the scoreboard mutated match stats")
    end)
    wesnoth.interface.get_viewing_side, wesnoth.sides, gui.show_dialog = get_viewing_side, sides, show_dialog
    assert(ok, err)
end

function test.check_result()
    local state = wml.variables
    local sides, show_dialog = wesnoth.sides, gui.show_dialog
    local controlled = 1
    local shown
    local original = state.cp_scoreboard
    local before = wml.tostring(original)
    assert(not state.cp_match_result and not scoreboard.match_summary())
    local ok, err = pcall(function()
        wesnoth.sides = setmetatable({}, { __index = function(_, key)
            if type(key) ~= "number" or key > 4 then return sides[key] end
            return setmetatable({ __cfg = { current_player = "Player <" .. key .. ">" },
                is_local = key == controlled, controller = "human" },
                { __index = function(_, field) return sides[key][field] end })
        end })
        gui.show_dialog = function(cfg)
            assert(wesnoth.current.synced_state == "local_choice" and not shown, "Invalid result dialog context or count")
            shown = cfg
        end
        local show = wesnoth.wml_actions.cp_show_match_result
        wesnoth.sync.run_unsynced(show)
        assert(not shown, "Result shown before Crownstone death")
        state.cp_match_result = { winner_side = 7, turn = 12 }
        show()
        assert(not shown, "Synced action showed the result")

        local sw, ne = tostring(sides[7].user_team_name), tostring(sides[8].user_team_name)
        local function check(ne_team_kills)
            shown = nil
            wesnoth.sync.run_unsynced(show)
            local actual, sections, banner = inspect_dialog(assert(shown, "Missing match result"), true)
            assert(actual == "Match Result", "Result did not use a neutral title")
            local banner_rows = section_rows(banner)
            local banner_top = children(banner_rows[1], "column")
            assert(text(banner_top[1]) == "Winning team: " .. sw and text(banner_top[2]) == "Final turn: 12")
            assert(text(child(banner_rows[2], "column")) == "Hero kills: " .. sw .. " 1 : " .. (ne_team_kills or 0) .. " " .. ne)
            assert(#sections == 3 and text(child(section_rows(sections[1])[1], "column")) == sw
                and text(child(section_rows(sections[2])[1], "column")) == ne, "Wrong result teams")
            check_table(sections[1], { { 1, "CP_Hero_Vanguard", 1, 0, 0, 0 }, { 3, "CP_Hero_Pyromancer", 0, 0, 1, 3 } })
            check_table(sections[2], { { 2, "CP_Hero_Archer", 0, 1, 0, 0 }, { 4, "CP_Hero_Shieldbearer", 0, 0, 0, 0 },
                team_kills = ne_team_kills })
            local awards = section_rows(sections[3])
            local expected = { "Highlights", "Most kills: Player <1> (Vanguard, side 1) (1)",
                "Most assists: Player <3> (Pyromancer, side 3) (1)",
                "Most creep last hits: Player <3> (Pyromancer, side 3) (3)" }
            assert(#awards == #expected, "Wrong award count")
            for i, line in ipairs(expected) do assert(text(child(awards[i], "column")) == line) end
        end
        check() -- Winning client, or its saved replay with the same controller flags.
        controlled = 2
        check() -- Losing client.
        controlled = nil
        check() -- Observer.
        assert(wml.tostring(state.cp_scoreboard) == before, "Showing result mutated match stats")
        state["cp_scoreboard.team_kills_8"] = 2
        check(2) -- Team kills count in the final score, but not in the highlights.
        state["cp_scoreboard.team_kills_8"] = nil

        for _, field in ipairs({ "kills", "assists", "last_hits" }) do
            state["cp_scoreboard.slot_1." .. field] = 9
            state["cp_scoreboard.slot_2." .. field] = 9
        end
        local _, highlights = scoreboard.match_summary()
        for _, field in ipairs({ "kills", "assists", "last_hits" }) do
            assert(highlights[field].side == 1, "A tied award did not go to the lowest slot")
            highlights[field][field] = -1
            assert(state["cp_scoreboard.slot_1." .. field] == 9, "Summary row is not detached")
            for slot = 1, 4 do state[("cp_scoreboard.slot_%d.%s"):format(slot, field)] = 0 end
        end
        shown = nil
        wesnoth.sync.run_unsynced(show)
        local _, sections = inspect_dialog(assert(shown), true)
        assert(#sections == 2, "All-zero awards should be omitted")
        wesnoth.log("warn", "Crownstone match result UI checks passed")
    end)
    wesnoth.sides, gui.show_dialog, state.cp_match_result = sides, show_dialog, nil
    state.cp_scoreboard = original
    assert(ok, err)
end

return test
