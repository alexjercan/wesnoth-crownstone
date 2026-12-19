local child, children = wml.get_child, wml.child_array
local test = {}
local scoreboard_ui = wesnoth.dofile("~add-ons/wesnoth_moba/lua/scoreboard_ui.lua")

local function text(column)
    local label = assert(child(column, "label"))
    assert(not label.use_markup, "Scoreboard labels must not interpret player names as markup")
    return tostring(label.label)
end

local function check_table(cfg, expected, viewing_side, missing_names)
    local dialog = children(child(cfg, "grid"), "row")
    assert(#dialog == 4 and child(child(dialog[4], "column"), "button").id == "ok",
        "Scoreboard should end with Close, with no acronym legend")
    local rows = children(child(child(dialog[3], "column"), "grid"), "row")
    assert(#rows == #expected + 1, "Scoreboard shows unexpected rows")
    local headers = children(rows[1], "column")
    assert(#headers == 5, "Wrong number of scoreboard columns")
    for i, heading in ipairs({ "Side", "Player", "Hero", "KDA", "Last Hits" }) do
        assert(text(headers[i]) == heading, "Wrong scoreboard heading or order")
    end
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
        assert(icon == cfg.image .. "~RC(magenta>" .. wesnoth.sides[slot].color .. ")~SCALE(32,32)",
            "Wrong hero icon or team color")
        assert(text(fields[4]) == ("%d/%d/%d"):format(want[3], want[4], want[5]), "Wrong KDA")
        assert(text(fields[5]) == tostring(want[6]), "Wrong last hits")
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
        check_table(assert(shown, "Menu item did not open a dialog"), expected)
        shown, missing_names = nil, true
        assert(unit_test.fire_wml_menu_item("cp_scoreboard", hex.x, hex.y))
        check_table(assert(shown, "Missing dialog for unnamed players"), expected, viewing_side, missing_names)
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
    local interface, state = wesnoth.interface, wml.variables
    local get_viewing_side, skipping = interface.get_viewing_side, interface.is_skipping_messages
    local sides, show_prompt = wesnoth.sides, gui.show_prompt
    local view, controlled = 1, 1
    local full_view, no_control, ambiguous, fast_forward = false, false, false, false
    local shown
    local before = wml.tostring(state.cp_scoreboard)
    assert(not state.cp_match_result)
    local ok, err = pcall(function()
        interface.get_viewing_side = function() return view, full_view end
        interface.is_skipping_messages = function() return fast_forward end
        wesnoth.sides = setmetatable({}, { __index = function(_, key)
            if type(key) ~= "number" or key > 4 then return sides[key] end
            return setmetatable({ __cfg = { current_player = "Player <" .. key .. ">" },
                is_local = not no_control and (key == controlled or ambiguous), controller = "human" },
                { __index = function(_, field) return sides[key][field] end })
        end })
        gui.show_prompt = function(title, message, button, markup)
            assert(wesnoth.current.synced_state == "local_choice" and not shown, "Invalid result prompt context or count")
            assert(button == "close" and markup == false, "Wrong result prompt controls")
            shown = { title = tostring(title), message = tostring(message) }
        end
        local show = wesnoth.wml_actions.cp_show_match_result
        wesnoth.sync.run_unsynced(function() show { victory = true } end)
        assert(not shown, "Result shown before Crownstone death")
        state.cp_match_result = { winner_side = 7, turn = 12 }
        show { victory = true }
        assert(not shown, "Synced action showed the result")

        local function check(title, own, hidden)
            shown = nil
            wesnoth.sync.run_unsynced(function() show { victory = controlled == 1 } end)
            assert(shown and shown.title == title,
                "Expected " .. title .. ", got " .. tostring(shown and shown.title))
            local summary = "Winning team: " .. tostring(sides[7].user_team_name) .. "\nFinal turn: 12"
            assert(shown.message:sub(1, #summary) == summary, "Wrong winner or final turn")
            if own then
                assert(shown.message:find(own, 1, true), "Missing own roster or totals")
                assert(not shown.message:find(hidden, 1, true), "Opposing roster leaked into the result")
            else
                assert(shown.message == summary, "Neutral result showed a roster")
            end
        end
        check("Victory", "Player <1> (Vanguard): 1/0/0 KDA, 0 Last Hits", "Player <2>")
        controlled = 2
        -- The losing client's camera can still be on the winning side.
        check("Defeat", "Player <2> (Archer): 0/1/0 KDA, 0 Last Hits", "Player <1>")
        full_view = true
        check("Match Result")
        full_view, no_control = false, true
        check("Match Result")
        no_control, ambiguous = false, true
        check("Match Result")
        ambiguous, fast_forward = false, true
        check("Match Result")
        assert(wml.tostring(state.cp_scoreboard) == before, "Showing result mutated match stats")
    end)
    interface.get_viewing_side, interface.is_skipping_messages = get_viewing_side, skipping
    wesnoth.sides, gui.show_prompt, state.cp_match_result = sides, show_prompt, nil
    assert(ok, err)
end

return test
