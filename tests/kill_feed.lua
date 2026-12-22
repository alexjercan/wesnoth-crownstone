local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local feed = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/kill_feed.lua")
local test, messages, banners = {}, {}, {}
local add_chat_message = wesnoth.interface.add_chat_message
local add_overlay_text = wesnoth.interface.add_overlay_text

-- Capture the exact payloads and still call the real engine APIs.
wesnoth.interface.add_chat_message = function(header, message)
    assert(header == "", "Feed lines must not have a sender")
    messages[#messages + 1] = tostring(message)
    add_chat_message(header, message)
end
wesnoth.interface.add_overlay_text = function(text, options)
    banners[#banners + 1] = tostring(text)
    return add_overlay_text(text, options)
end

function test.count(expected)
    assert(#messages == expected, "Expected " .. expected .. " feed lines, got " .. #messages)
    assert(#feed.entries() == expected, "Expected " .. expected .. " Match Log entries, got " .. #feed.entries())
end

function test.banners(expected)
    assert(#banners == expected, "Expected " .. expected .. " banners, got " .. #banners)
end

-- Check that the latest line names each text in PARTS.
function test.latest(...)
    local line = assert(messages[#messages])
    for _, part in ipairs { ... } do
        assert(line:find(tostring(part), 1, true), "Feed line '" .. line .. "' lacks '" .. tostring(part) .. "'")
    end
end

function test.latest_banner(...)
    local text = assert(banners[#banners])
    for _, part in ipairs { ... } do
        assert(text:find(tostring(part), 1, true), "Banner '" .. text .. "' lacks '" .. tostring(part) .. "'")
    end
end

function test.check_milestones()
    local expected = {
        [3] = "Duelist is on a Killing Spree", [4] = "Duelist is Dominating", [5] = "Duelist is on a Mega Kill",
        [6] = "Duelist is Unstoppable", [7] = "Duelist is Wicked Sick", [8] = "Duelist is on a Monster Kill",
        [9] = "Duelist is Godlike", [10] = "Duelist is Beyond Godlike",
    }
    for streak = 1, 12 do
        local line = feed.streak_line("Duelist", streak)
        local want = expected[math.min(streak, 10)]
        assert(line == want, "Streak " .. streak .. ": got " .. tostring(line) .. ", expected " .. tostring(want))
    end
    assert(not feed.multi_title(1) and tostring(feed.multi_title(2)) == "Double Kill"
        and tostring(feed.multi_title(3)) == "Triple Kill" and tostring(feed.multi_title(5)) == "Triple Kill")
end

-- Open the Match Log from its menu item with a stubbed dialog and check its rows.
function test.check_log()
    local show_dialog, shown = gui.show_dialog, nil
    local ok, err = pcall(function()
        gui.show_dialog = function(cfg)
            assert(wesnoth.current.synced_state == "local_choice", "Match Log opened from the synced context")
            shown = cfg
        end
        wesnoth.wml_actions.cp_open_match_log()
        assert(not shown, "A synced action opened the Match Log")
        local hex = wesnoth.current.map.special_locations["1"]
        assert(unit_test.fire_wml_menu_item("cp_match_log", hex.x, hex.y), "Missing Match Log menu item")
        assert(shown, "Menu item did not open the Match Log")
        local text = wml.tostring(shown)
        local entries = feed.entries()
        -- One heading row plus one row per event, newest first.
        local _, rows = text:gsub("%[row%]", "")
        assert(rows >= #entries + 1, "Match Log lacks rows")
        local first = text:find(feed.describe(entries[1], true), 1, true)
        local last = text:find(feed.describe(entries[#entries], true), 1, true)
        assert(first and last and first < last, "Match Log is not newest first")
        assert(text:find("<span foreground=", 1, true), "Match Log lacks side colors")
    end)
    gui.show_dialog = show_dialog
    assert(ok, err)
end

-- Voice clip choice: one clip per kill, First Blood before the multi kill
-- before the streak, .ogg before .wav. Missing files play nothing.
function test.check_voice()
    local function same(got, want)
        assert(table.concat(got, ",") == table.concat(want, ","), "Clips: " .. table.concat(got, ","))
    end
    local function only(...)
        local files = {}
        for _, name in ipairs { ... } do files["~add-ons/wesnoth-crownstone/sounds/announcer/" .. name] = true end
        return function(path) return files[path] == true end
    end
    local all = { first_blood = true, multi = 2, streak = 3 }
    same(feed.voice_clips(all), { "first_blood", "double_kill", "killing_spree" })
    same(feed.voice_clips { multi = 5, streak = 12 }, { "triple_kill", "beyond_godlike" })
    local names = { "first_blood", "double_kill", "triple_kill" }
    for streak = 3, 10 do names[#names + 1] = feed.voice_clips({ streak = streak })[1] end
    same(names, { "first_blood", "double_kill", "triple_kill", "killing_spree", "dominating", "mega_kill",
        "unstoppable", "wicked_sick", "monster_kill", "godlike", "beyond_godlike" })
    assert(feed.pick_voice(all, only("first_blood.wav", "first_blood.ogg")) == "first_blood.ogg")
    assert(feed.pick_voice(all, only("killing_spree.ogg", "double_kill.wav")) == "double_kill.wav")
    assert(feed.pick_voice(all, only("killing_spree.ogg")) == "killing_spree.ogg")
    assert(feed.pick_voice(all, only()) == nil and feed.pick_voice({}, only("first_blood.ogg")) == nil)
    -- The test profile has no clips: nothing plays and nothing fails.
    local play, played = wesnoth.audio.play, 0
    wesnoth.audio.play = function() played = played + 1 end
    local ok, err = pcall(feed.play_voice, all)
    wesnoth.audio.play = play
    assert(ok and played == 0 and feed.pick_voice(all) == nil, "Missing clips must stay silent: " .. tostring(err))
end

return test
