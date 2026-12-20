--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local icons = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_upgrade_icons.lua")
local path = "~add-ons/wesnoth-crownstone/gui/hero_upgrades.cfg"
local dialog = {}

local function escape(text)
    return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function show(id, heading, entries, read_only, xp)
    local cfg = wml.get_child(wml.load(path), "resolution")
    local selected
    local function preshow(window)
        window.heading.label = heading
        if read_only then
            window.ok.label = _ "Close"
            window.xp.visible = false
        else
            window.xp.label = '<b>' .. escape(xp) .. '</b>'
        end
        local rows, images = {}, {}
        local hero_icons = icons[id] or {}
        for i, entry in ipairs(entries) do
            local row = window.upgrades:add_item()
            images[i] = entry.icon or hero_icons[entry.id] or icons[entry.id] or "icons/amla-default.png"
            row.upgrade_icon.label = images[i] .. "~SCALE(36,36)"
            rows[i] = row.upgrade_name
        end
        local function preview()
            local index = window.upgrades.selected_index
            local entry = entries[index]
            if not entry then return end
            for i, name in ipairs(rows) do
                local label = escape(entries[i].label)
                name.label = i == index and '<b>' .. label .. '</b>' or label
            end
            window.detail_icon.label = images[index] .. "~SCALE(44,44)"
            window.detail_name.label = entry.label
            local prose = escape(entry.prose or entry.description)
            if entry.effect then
                window.details.label = '<span foreground="#a9eb99" weight="bold">'
                    .. escape(entry.effect) .. '</span>\n\n' .. prose
            else
                window.details.label = prose
            end
        end
        window.upgrades.on_modified = preview
        window.upgrades.selected_index = selected or 1
        window.upgrades:focus()
        preview()
    end
    repeat
        local result = gui.show_dialog(cfg, preshow, function(window)
            selected = window.upgrades.selected_index
        end)
        if result == -1 or read_only then return selected end
    until false
end

function dialog.choose(id, heading, xp, entries)
    return show(id, heading, entries, false, xp)
end

function dialog.preview(id, branches)
    local entries = {}
    for i, branch in ipairs(branches) do
        local details = { tostring(branch.description) }
        for i, step in ipairs(branch.ranks) do
            local text = i .. ". " .. tostring(step.description)
            if step.min_rank > 0 then
                text = text .. " " .. tostring(stringx.vformat(_ "(Available from skill point $pick.)", { pick = step.min_rank + 1 }))
            end
            details[#details + 1] = text
        end
        entries[i] = { id = branch.id, icon = branch.icon, label = branch.title,
            description = table.concat(details, "\n") }
    end
    local name = wesnoth.unit_types[id].name
    show(id, stringx.vformat(_ "$hero: Upgrade Branches", { hero = name }), entries, true)
end

return dialog
