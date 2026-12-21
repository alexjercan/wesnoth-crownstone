local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local announce = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/kill_chat.lua")
local test, messages = {}, {}
local add_chat_message = wesnoth.interface.add_chat_message

-- Capture the exact payload and still call the real engine chat API.
wesnoth.interface.add_chat_message = function(header, message)
    assert(tostring(header) == tostring(_ "Crownstone Pass"))
    messages[#messages + 1] = tostring(message)
    add_chat_message(header, message)
end

function test.count(expected)
    assert(#messages == expected, "Expected " .. expected .. " kill chat lines, got " .. #messages)
end

function test.latest(killer_type, victim_type, milestone)
    local line = assert(messages[#messages])
    assert(line:find(tostring(wesnoth.unit_types[killer_type].name), 1, true), "Missing killer hero")
    assert(line:find(tostring(wesnoth.unit_types[victim_type].name), 1, true), "Missing victim hero")
    if milestone then assert(line:find(tostring(milestone), 1, true), "Missing milestone") end
end

function test.check_milestones()
    local labels = { [3] = _ "Killing Spree", [4] = _ "Dominating", [5] = _ "Mega Kill", [6] = _ "Unstoppable",
        [7] = _ "Wicked Sick", [8] = _ "Monster Kill", [9] = _ "Godlike", [10] = _ "Beyond Godlike" }
    local sides = wesnoth.sides
    wesnoth.sides = { { __cfg = { current_player = "<Killer>\nName" } }, { __cfg = {} } }
    local ok, err = pcall(function()
        local killer, victim = { side = 1, type = "CP_Hero_Vanguard" }, { side = 2, type = "CP_Hero_Archer" }
        local names = {
            killer = stringx.vformat(_ "$player ($hero)", {
                player = "<Killer> Name", hero = wesnoth.unit_types[killer.type].name,
            }),
            victim = stringx.vformat(_ "$player ($hero)", {
                player = stringx.vformat(_ "Side $side", { side = 2 }), hero = wesnoth.unit_types[victim.type].name,
            }),
        }
        local initial = #messages
        for streak = 1, 12 do
            announce(killer, victim, streak)
            test.count(initial + streak)
            local label = labels[math.min(streak, 10)]
            assert(streak < 10 or label == labels[10], "No Beyond Godlike at streak " .. streak)
            names.milestone = label
            local expected = stringx.vformat(label and _ "$killer killed $victim. $milestone!"
                or _ "$killer killed $victim.", names)
            assert(messages[#messages] == tostring(expected), "Unexpected chat at streak " .. streak)
        end
    end)
    wesnoth.sides = sides
    assert(ok, err)
end

return test
