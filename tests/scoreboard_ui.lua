local child, children = wml.get_child, wml.child_array
local test = {}

local function text(column)
    local label = assert(child(column, "label"))
    assert(not label.use_markup, "Scoreboard labels must not interpret player names as markup")
    return tostring(label.label)
end

local function check_table(cfg, expected)
    local dialog = children(child(cfg, "grid"), "row")
    local rows = children(child(child(dialog[3], "column"), "grid"), "row")
    assert(#rows == #expected + 1, "Scoreboard shows unexpected rows")
    for i, want in ipairs(expected) do
        local fields = children(rows[i + 1], "column")
        local slot = tonumber(text(fields[1]))
        assert(slot == want[1] and text(fields[2]) == "Player <" .. slot .. ">", "Wrong side or player")
        local hero = children(child(child(fields[3], "grid"), "row"), "column")
        assert(text(hero[2]) == tostring(wesnoth.unit_types[want[2]].name), "Wrong hero")
        for stat = 1, 4 do
            assert(tonumber(text(fields[stat + 3])) == want[stat + 2], "Wrong scoreboard total")
        end
    end
end

-- Exercise the real [set_menu_item] entry and rendering with local display inputs
-- substituted for the headless test. The actual engine still dispatches the menu.
function test.check(viewing_side, expected)
    local get_viewing_side, sides, show_dialog = wesnoth.interface.get_viewing_side, wesnoth.sides, gui.show_dialog
    local full_view, is_local, controller = false, true, "human"
    local shown
    local before = wml.tostring(wml.variables.cp_scoreboard)
    local ok, err = pcall(function()
        wesnoth.interface.get_viewing_side = function() return viewing_side, full_view end
        wesnoth.sides = setmetatable({}, { __index = function(_, key)
            if type(key) ~= "number" or not sides[key] then return sides[key] end
            return setmetatable({ __cfg = { current_player = "Player <" .. key .. ">" },
                is_local = key == viewing_side and is_local, controller = controller }, {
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
        shown = nil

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

return test
