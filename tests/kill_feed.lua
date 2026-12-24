local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
-- The same module instance as the game uses, so the test drives its queue.
local feed = wesnoth.require("~add-ons/wesnoth-crownstone/lua/kill_feed.lua")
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

-- A test clock. It moves only when settle advances it, so the queue does not
-- depend on how fast the engine runs.
local clock = 0
feed.now = function() return clock end

-- Play every queued callout, one step at a time.
local function settle()
    while feed.pending() > 0 do
        clock = clock + feed.VOICE_STEP_MS
        feed.tick()
    end
    clock = clock + feed.VOICE_STEP_MS
end

function test.count(expected)
    assert(#messages == expected, "Expected " .. expected .. " feed lines, got " .. #messages)
    assert(#feed.entries() == expected, "Expected " .. expected .. " Match Log entries, got " .. #feed.entries())
end

function test.banners(expected)
    settle()
    assert(#banners == expected, "Expected " .. expected .. " banners, got " .. #banners)
end

-- Check that the latest line names each text in PARTS.
function test.latest(...)
    local line = assert(messages[#messages])
    for _, part in ipairs { ... } do
        assert(line:find(tostring(part), 1, true), "Feed line '" .. line .. "' lacks '" .. tostring(part) .. "'")
    end
end

function test.latest_lacks(part)
    local line = assert(messages[#messages])
    assert(not line:find(part, 1, true), "Feed line '" .. line .. "' has '" .. part .. "'")
end

function test.latest_banner(...)
    settle()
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
        -- Logs in older saves have tower and creep deaths as denied.
        local old = feed.describe { kind = "denied", cause = "tower", victim_type = "CP_Hero_Archer", victim_side = 2 }
        assert(old:find("Archer died to a tower", 1, true) and old:find("Denied", 1, true), "Old log entry changed")
    end)
    gui.show_dialog = show_dialog
    assert(ok, err)
end

-- Callout order and the queue: First Blood, then the streak, then the multi
-- kill. One banner and at most one clip per callout, STEP_MS apart, or
-- VOICE_STEP_MS after a clip. Missing
-- clips are silent, but their banners still show.
function test.check_voice()
    settle()
    local function same(got, want)
        assert(table.concat(got, ",") == table.concat(want, ","), "Clips: " .. table.concat(got, ","))
    end
    local function only(...)
        local files = {}
        for _, name in ipairs { ... } do files["~add-ons/wesnoth-crownstone/sounds/announcer/" .. name] = true end
        return function(path) return files[path] == true end
    end
    local all = { first_blood = true, multi = 2, streak = 3, killer_type = "CP_Hero_Duelist", killer_side = 1,
        victim_type = "CP_Hero_Archer", victim_side = 2 }
    same(feed.voice_clips(all), { "first_blood", "killing_spree", "double_kill" })
    same(feed.voice_clips { multi = 5, streak = 12, killer_type = "CP_Hero_Duelist", killer_side = 1 },
        { "beyond_godlike", "triple_kill" })
    local lines = feed.banner_lines(all)
    assert(#lines == 3 and lines[1]:find("First Blood!", 1, true) and lines[2]:find("Killing Spree", 1, true)
        and lines[3]:find("Double Kill", 1, true), "Wrong banner order")
    local names = { "first_blood", "double_kill", "triple_kill" }
    for streak = 3, 10 do names[#names + 1] = feed.voice_clips({ streak = streak, killer_side = 1, killer_type = "CP_Hero_Duelist" })[1] end
    same(names, { "first_blood", "double_kill", "triple_kill", "killing_spree", "dominating", "mega_kill",
        "unstoppable", "wicked_sick", "monster_kill", "godlike", "beyond_godlike" })
    assert(feed.clip_file("first_blood", only("first_blood.wav", "first_blood.ogg")) == "first_blood.ogg")
    assert(feed.clip_file("double_kill", only("double_kill.wav")) == "double_kill.wav")
    assert(feed.clip_file("double_kill", only("killing_spree.ogg")) == nil)

    -- Queue: only killing_spree has a clip. All three banners show in order,
    -- one per step, and only that clip plays, on the second step.
    local clip_file, play = feed.clip_file, wesnoth.audio.play
    local played = {}
    feed.clip_file = function(clip) return clip_file(clip, only("killing_spree.ogg")) end
    wesnoth.audio.play = function(file) played[#played + 1] = file end
    local ok, err = pcall(function()
        local before = #banners
        feed.announce(feed.callouts(all))
        assert(#banners == before + 1 and banners[#banners]:find("First Blood!", 1, true), "First callout did not start")
        assert(#played == 0 and feed.pending() == 2, "Missing clip played or the queue is wrong")
        clock = clock + feed.STEP_MS - 1
        feed.tick()
        assert(#banners == before + 1, "The next callout overlapped the first")
        clock = clock + 1
        feed.tick()
        assert(banners[#banners]:find("Killing Spree", 1, true), "Streak is not second")
        assert(#played == 1 and played[1] == "announcer/killing_spree.ogg", "Streak clip did not play")
        -- After a clip, the next callout waits for the longer voice step.
        clock = clock + feed.STEP_MS
        feed.tick()
        assert(#banners == before + 2, "The multi kill overlapped the streak clip")
        clock = clock + feed.VOICE_STEP_MS - feed.STEP_MS
        feed.tick()
        assert(#banners == before + 3 and banners[#banners]:find("Double Kill", 1, true), "Multi kill is not third")
        assert(#played == 1 and feed.pending() == 0, "Missing clip played")
        -- Callouts that wait too long without a display are dropped.
        feed.announce(feed.callouts(all))
        clock = clock + feed.STALE_MS + 1
        feed.tick()
        assert(feed.pending() == 0 and #banners == before + 3, "Stale callouts were shown")
    end)
    feed.clip_file, wesnoth.audio.play = clip_file, play
    assert(ok, err)
    -- The test profile has no clips: nothing plays and nothing fails.
    assert(feed.clip_file("first_blood") == nil, "The test profile must not have clips")
    settle()
end

return test
