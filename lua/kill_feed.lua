--! #textdomain wesnoth-crownstone-pass

-- Kill and objective feed: the announcer banner, one short chat line per
-- event, and the Match Log. cp_death calls feed.record in the synced death
-- event, so every client stores and shows the same events.

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local tags = wml.tag
local state = wml.variables
local feed = {}

local LOG = "cp_match_log"
local FIRST_BLOOD = "cp_kill_feed.first_blood"

local function multi_key(side)
    return "cp_kill_feed.multi_" .. side
end

-- Streak titles. "on" lines say "is on a <title>", the others "is <title>".
local STREAKS = {
    [3] = { on = true, title = _ "Killing Spree", clip = "killing_spree" },
    [4] = { title = _ "Dominating", clip = "dominating" },
    [5] = { on = true, title = _ "Mega Kill", clip = "mega_kill" },
    [6] = { title = _ "Unstoppable", clip = "unstoppable" },
    [7] = { title = _ "Wicked Sick", clip = "wicked_sick" },
    [8] = { on = true, title = _ "Monster Kill", clip = "monster_kill" },
    [9] = { title = _ "Godlike", clip = "godlike" },
    [10] = { title = _ "Beyond Godlike", clip = "beyond_godlike" },
}
local MULTI = { [2] = _ "Double Kill", [3] = _ "Triple Kill" }
local MULTI_CLIPS = { [2] = "double_kill", [3] = "triple_kill" }
-- Optional local voice clips. The add-on does not ship any.
local CLIP_DIR = "~add-ons/wesnoth-crownstone/sounds/announcer/"
local CLIP_EXTENSIONS = { ".ogg", ".wav" }

local HERO_NAMES = {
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
local STRUCTURES = {
    CP_Outer_Tower = _ "Outer Tower",
    CP_Inner_Tower = _ "Inner Tower",
    CP_Barracks_Gate = _ "Barracks Gate",
    CP_Base_Tower = _ "Guard Tower",
    CP_Barracks = _ "Barracks",
}
local LANES = { north = _ "North", south = _ "South" }
local TOWERS = { CP_Outer_Tower = true, CP_Inner_Tower = true, CP_Barracks_Gate = true, CP_Base_Tower = true }

function feed.hero_name(unit_type)
    return HERO_NAMES[unit_type] or (wesnoth.unit_types[unit_type] and wesnoth.unit_types[unit_type].name) or unit_type
end

-- The streak title for a streak count, or nil below 3. Kills after the tenth repeat the last title.
function feed.streak_title(streak)
    local entry = STREAKS[math.min(streak or 0, 10)]
    return entry and entry.title
end

function feed.multi_title(count)
    return MULTI[math.min(count or 0, 3)]
end

-- "alex's Duelist" for a human player, "Duelist" otherwise.
local function owner_name(side, unit_type)
    local hero = feed.hero_name(unit_type)
    local player = wesnoth.sides[side]
    local name = player and player.controller == "human" and player.__cfg.current_player
    -- Keep names on one line even if a saved player name has controls.
    name = tostring(name or ""):gsub("%c", " "):match("^%s*(.-)%s*$")
    if name == "" then return tostring(hero) end
    return tostring(stringx.vformat(_ "$player's $hero", { player = name, hero = hero }))
end

local function escape(text)
    return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- The side color, mixed 40% toward white so dark colors stay readable on a dark box.
local function side_color(side)
    local player = wesnoth.sides[side]
    local color = player and wesnoth.colors[player.color]
    local hex = color and tostring(color.pango_color):match("^#(%x%x%x%x%x%x)$")
    if not hex then return "#ffffff" end
    local parts = {}
    for index = 1, 5, 2 do
        local value = tonumber(hex:sub(index, index + 1), 16)
        parts[#parts + 1] = string.format("%02x", value + (255 - value) * 2 // 5)
    end
    return "#" .. table.concat(parts)
end

local function paint(text, side, markup)
    if not markup then return tostring(text) end
    return string.format("<span foreground='%s'>%s</span>", side_color(side), escape(text))
end

local function note(text, markup)
    if not markup then return tostring(text) end
    return "<span foreground='#ffcf6a'><b>" .. escape(text) .. "</b></span>"
end

-- Banner markup: the name in its side color, the title large and gold.
local function banner_name(text, side)
    return string.format("<span foreground='%s' weight='bold'>%s</span>", side_color(side), escape(text))
end

local function banner_title(text)
    return "<span font_family='Oldania ADF Std' size='30000' weight='bold' foreground='#ffb347'>"
        .. escape(text) .. "</span>"
end

-- The streak line: "<name> is on a Killing Spree" or "<name> is Dominating".
-- NAME and TITLE_STYLE are optional markup helpers for the banner.
function feed.streak_line(name, streak, title_style)
    local entry = STREAKS[math.min(streak, 10)]
    if not entry then return end
    local format = entry.on and _ "$name is on a $title" or _ "$name is $title"
    local title = title_style and title_style(entry.title) or entry.title
    return tostring(stringx.vformat(format, { name = name, title = title }))
end

-- Text of one log entry. MARKUP adds side colors for the Match Log.
-- WITH_GOLD adds the bounty after the event, before the notes.
function feed.describe(entry, markup, with_gold)
    local text
    if entry.kind == "kill" then
        text = stringx.vformat(_ "$killer killed $victim", {
            killer = paint(feed.hero_name(entry.killer_type), entry.killer_side, markup),
            victim = paint(feed.hero_name(entry.victim_type), entry.victim_side, markup),
        })
    elseif entry.kind == "team_kill" then
        local source = entry.cause == "tower" and _ "$team tower" or _ "$team creep"
        source = stringx.vformat(source, { team = wesnoth.sides[entry.killer_side].user_team_name })
        text = stringx.vformat(_ "$killer killed $victim", {
            killer = paint(source, entry.killer_side, markup),
            victim = paint(feed.hero_name(entry.victim_type), entry.victim_side, markup),
        })
    elseif entry.kind == "death" then
        text = stringx.vformat(_ "$victim died", {
            victim = paint(feed.hero_name(entry.victim_type), entry.victim_side, markup),
        })
    elseif entry.kind == "denied" then
        -- New entries are neutral only. The other causes are in logs from older saves.
        local formats = {
            creep = _ "$victim died to a creep", tower = _ "$victim died to a tower",
            crownstone = _ "$victim died to the Crownstone", neutral = _ "$victim died to a neutral",
        }
        text = stringx.vformat(formats[entry.cause] or _ "$victim died", {
            victim = paint(feed.hero_name(entry.victim_type), entry.victim_side, markup),
        })
    else
        local structure = stringx.vformat(_ "$lane $structure", {
            lane = LANES[entry.lane] or "", structure = STRUCTURES[entry.victim_type] or entry.victim_type,
        })
        structure = paint(structure, entry.victim_side, markup)
        if entry.killer_type then
            text = stringx.vformat(_ "$structure destroyed by $killer", {
                structure = structure, killer = paint(feed.hero_name(entry.killer_type), entry.killer_side, markup),
            })
        else
            text = stringx.vformat(_ "$structure destroyed by creeps", { structure = structure })
        end
    end
    text = tostring(text)
    if with_gold and entry.gold then
        text = tostring(stringx.vformat(_ "$event +$gold gold", { event = text, gold = entry.gold }))
    end
    local notes = {}
    if entry.first_blood then notes[#notes + 1] = note(_ "First Blood", markup) end
    if entry.kind == "denied" then notes[#notes + 1] = note(_ "Denied", markup) end
    if entry.multi then notes[#notes + 1] = note(feed.multi_title(entry.multi), markup) end
    if entry.streak then notes[#notes + 1] = note(feed.streak_title(entry.streak), markup) end
    for _, item in ipairs(notes) do text = text .. " · " .. item end
    return text
end

local function chat_line(entry)
    local line = stringx.vformat(_ "T$turn $event", { turn = entry.turn, event = feed.describe(entry, false, true) })
    -- An empty sender shows the line without a name tag. It stays local to this client.
    wesnoth.interface.add_chat_message("", tostring(line))
end

local banner = { valid = false }

-- LINES hold markup. The banner fades by itself. It does not stop play.
-- A new banner replaces the previous one.
function feed.show_banner(lines, duration)
    if #lines == 0 then return end
    if banner.valid then banner:remove() end
    local text = {}
    for index, line in ipairs(lines) do text[index] = "  " .. line .. "  " end
    local ok, handle = pcall(wesnoth.interface.add_overlay_text, table.concat(text, "\n"), {
        size = 18, color = { 255, 236, 200 }, bgcolor = { 12, 10, 8 }, bgalpha = 215,
        duration = duration or 3000, fade_time = 500, max_width = "80%",
    })
    if ok and handle then banner = handle end
end

local function cause_of(killer)
    if not killer then return end
    if killer.variables.cp_camp then return "neutral" end
    if killer.variables.cp_lane then return "creep" end
    if TOWERS[killer.type] then return "tower" end
end

local function lane_of(unit)
    return unit.id:match("^%a+_(%a+)_")
end

-- Record one death. STREAK is the killer's new streak after a hero kill, or nil.
-- GOLD is the bounty paid to the killer, or nil. TEAM_KILL is true if a tower or
-- lane creep of the enemy army killed a hero.
function feed.record(killer, victim, streak, gold, team_kill)
    if wesnoth.current.synced_state ~= "synced" then return end
    local turn = wesnoth.current.turn
    local entry
    if victim.variables.cp_hero then
        -- A death ends the victim's multi kill.
        state[multi_key(victim.side)] = nil
        if streak then
            entry = { kind = "kill", killer_type = killer.type, killer_side = killer.side, gold = gold }
            if not state[FIRST_BLOOD] then
                state[FIRST_BLOOD] = true
                entry.first_blood = true
            end
            local key = multi_key(killer.side)
            local last, count = state[key .. ".turn"], state[key .. ".count"] or 0
            -- Kills in the same turn or in consecutive turns chain.
            count = (last and turn - last <= 1) and count + 1 or 1
            state[key .. ".turn"], state[key .. ".count"] = turn, count
            if feed.multi_title(count) then entry.multi = count end
            if feed.streak_title(streak) then entry.streak = streak end
        elseif team_kill then
            entry = { kind = "team_kill", cause = cause_of(killer), killer_side = killer.side }
        elseif cause_of(killer) == "neutral" then
            entry = { kind = "denied", cause = "neutral" }
        else
            entry = { kind = "death" }
        end
        entry.victim_type, entry.victim_side = victim.type, victim.side
    elseif STRUCTURES[victim.type] then
        entry = { kind = "structure", victim_type = victim.type, victim_side = victim.side, lane = lane_of(victim) }
        if killer and killer.variables.cp_hero then
            entry.killer_type, entry.killer_side, entry.gold = killer.type, killer.side, gold
        end
    else
        return
    end
    entry.turn = turn
    local count = #wml.array_access.get(LOG)
    state[LOG .. "[" .. count .. "]"] = entry
    chat_line(entry)
    if entry.kind ~= "kill" then return end
    feed.announce(feed.callouts(entry))
end

-- Callouts for one kill entry, in the order they play: First Blood, then the
-- streak, then the multi kill. Each has a banner line with markup and a clip name.
function feed.callouts(entry)
    local name = banner_name(owner_name(entry.killer_side, entry.killer_type), entry.killer_side)
    local list = {}
    if entry.first_blood then
        list[#list + 1] = { clip = "first_blood", line = tostring(stringx.vformat(_ "$title $killer killed $victim", {
            title = banner_title(_ "First Blood!"), killer = name,
            victim = banner_name(owner_name(entry.victim_side, entry.victim_type), entry.victim_side),
        })) }
    end
    if entry.streak then
        list[#list + 1] = { clip = STREAKS[math.min(entry.streak, 10)].clip,
            line = feed.streak_line(name, entry.streak, banner_title) }
    end
    if entry.multi then
        list[#list + 1] = { clip = MULTI_CLIPS[math.min(entry.multi, 3)], line = tostring(stringx.vformat(
            _ "$name got a $title", { name = name, title = banner_title(feed.multi_title(entry.multi)) })) }
    end
    return list
end

function feed.voice_clips(entry)
    local clips = {}
    for index, callout in ipairs(feed.callouts(entry)) do clips[index] = callout.clip end
    return clips
end

function feed.banner_lines(entry)
    local lines = {}
    for index, callout in ipairs(feed.callouts(entry)) do lines[index] = callout.line end
    return lines
end

-- The clip file as "name.ext", or nil if it is missing. HAVE_FILE checks a
-- path; it defaults to filesystem.have_file.
function feed.clip_file(clip, have_file)
    have_file = have_file or filesystem.have_file
    for _, extension in ipairs(CLIP_EXTENSIONS) do
        if have_file(CLIP_DIR .. clip .. extension) then return clip .. extension end
    end
end

-- Callouts play one at a time. Each shows its banner and plays its clip, if
-- the clip exists. The next one starts STEP_MS later, or VOICE_STEP_MS later
-- after a clip, so clips up to that length do not overlap. The queue is local
-- to this client and does not touch the synced state. feed.tick runs on every
-- frame from the sidebar clock report, so play never waits. Without a display
-- the ticks stop; callouts that wait longer than STALE_MS are dropped.
feed.STEP_MS, feed.VOICE_STEP_MS, feed.STALE_MS = 2200, 3500, 15000
feed.now = function() return wesnoth.ms_since_init() end
local queue, next_at = {}, nil

-- Returns true if a clip file exists and was sent to the mixer.
function feed.play_clip(clip)
    local file = feed.clip_file(clip)
    return file ~= nil and pcall(wesnoth.audio.play, "announcer/" .. file)
end

function feed.tick()
    local now = feed.now()
    if #queue == 0 or (next_at and now < next_at) then return end
    while queue[1] and now - queue[1].queued > feed.STALE_MS do table.remove(queue, 1) end
    local callout = table.remove(queue, 1)
    if not callout then return end
    local step = feed.clip_file(callout.clip) and feed.VOICE_STEP_MS or feed.STEP_MS
    feed.show_banner({ callout.line }, step)
    feed.play_clip(callout.clip)
    next_at = now + step
end

function feed.announce(callouts)
    local now = feed.now()
    for _, callout in ipairs(callouts) do
        callout.queued = now
        queue[#queue + 1] = callout
    end
    feed.tick()
end

function feed.pending()
    return #queue
end

-- Log entries, newest first.
function feed.entries()
    local entries = wml.array_access.get(LOG)
    local result = {}
    for index = #entries, 1, -1 do result[#result + 1] = entries[index] end
    return result
end

local function cell(widget, alignment)
    return tags.column { horizontal_alignment = alignment or "left", border = "top,bottom,left,right",
        border_size = 4, widget }
end

local function label(text, style, markup)
    return tags.label { label = text, definition = style, use_markup = markup or false }
end

function feed.open_log()
    local context = wesnoth.current.synced_state
    if context ~= "unsynced" and context ~= "local_choice" then return end
    local rows = { tags.row {
        cell(label(_ "Turn", "default_bold")), cell(label(_ "Event", "default_bold")),
        cell(label(_ "Gold", "default_bold"), "right"),
    } }
    for _, entry in ipairs(feed.entries()) do
        rows[#rows + 1] = tags.row {
            cell(label(tostring(entry.turn)), "right"),
            cell(label(feed.describe(entry, true), nil, true)),
            cell(label(entry.gold and ("+" .. entry.gold) or "-"), "right"),
        }
    end
    if #rows == 1 then
        rows[#rows + 1] = tags.row { cell(tags.spacer {}), cell(label(_ "No events yet.")), cell(tags.spacer {}) }
    end
    gui.show_dialog {
        maximum_width = "(screen_width - 24)", maximum_height = "(screen_height - 24)",
        tags.tooltip { id = "tooltip_large" }, tags.helptip { id = "tooltip_large" },
        tags.grid {
            tags.row { cell(label(_ "Match Log", "title")) },
            tags.row { tags.column { horizontal_grow = true, tags.scrollbar_panel {
                vertical_scrollbar_mode = "initial_auto", horizontal_scrollbar_mode = "initial_auto",
                tags.definition { tags.row { tags.column { horizontal_grow = true, tags.grid(rows) } } },
            } } },
            tags.row { cell(tags.button { id = "ok", label = _ "Close" }, "right") },
        },
    }
end

return feed
