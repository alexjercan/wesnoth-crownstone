--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local icons = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_upgrade_icons.lua")
local path = "~add-ons/wesnoth_moba/gui/hero_upgrades.cfg"
local dialog = {}

local function show(id, heading, entries, read_only)
    local cfg = wml.get_child(wml.load(path), "resolution")
    local selected
    local function preshow(window)
        window.heading.label = heading
        if read_only then window.ok.label = _ "Close" end
        for _, entry in ipairs(entries) do
            local row = window.upgrades:add_item()
            local hero_icons = icons[id] or {}
            row.upgrade_icon.label = (entry.icon or hero_icons[entry.id] or icons[entry.id]
                or "icons/amla-default.png") .. "~SCALE(40,40)"
            row.upgrade_name.label = entry.label
        end
        local function preview()
            local entry = entries[window.upgrades.selected_index]
            window.details.label = entry and entry.description or ""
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

dialog.choose = show

function dialog.preview(id, branches)
    local entries = {}
    for i, branch in ipairs(branches) do
        local details = { tostring(branch.description) }
        for i, step in ipairs(branch.ranks) do
            local text = i .. ". " .. tostring(step.description)
            if step.min_rank > 0 then
                text = text .. " " .. tostring(stringx.vformat(_ "(Requires hero rank $rank.)", { rank = step.min_rank }))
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
