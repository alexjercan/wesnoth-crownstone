--! #textdomain wesnoth-crownstone-pass

-- Health icons for the unit sidebar. gameplay.lua collects the values with the
-- same functions that apply them. This file only turns them into elements.
local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local tags = wml.tag
local vformat = stringx.vformat
local health = {}

local REGEN_IMAGE = "icons/amla-default.png~SCALE(13,13)"
local BUFFER_IMAGE = "icons/helmet_great2.png~SCALE(13,13)"
local BRAND_IMAGE = "attacks/sword-flaming.png~SCALE(13,13)"
local BURN_IMAGE = "attacks/fireball.png~SCALE(13,13)"
local TOWER_IMAGE = "structures/aura-status.png~CROP(16,0,16,16)~SCALE(13,13)"

local function tooltip(title, lines)
    local text = { "<b>" .. tostring(title) .. "</b>" }
    for _index, line in ipairs(lines) do text[#text + 1] = tostring(line) end
    return table.concat(text, "\n")
end

-- info.regen is nil when the viewer must not see the recovery of this unit.
local function regen(info)
    if not info.regen or (not info.hero and info.regen == 0) then return end
    local lines = {}
    for _index, part in ipairs(info.parts) do
        lines[#lines + 1] = vformat(_ "+$hp HP: $source", { hp = part.amount, source = part.source })
    end
    if info.paused == "damaged" then
        lines[#lines + 1] = _ "No safe recovery next turn: this hero took damage from a hero or tower."
    elseif info.paused == "threatened" then
        lines[#lines + 1] = _ "No safe recovery next turn: this hero will take the damage shown by the other icons."
    end
    local title = vformat(_ "Health regen: +$hp HP per round", { hp = info.regen })
    local tip = tooltip(title, lines)
    return tags.element { image = REGEN_IMAGE, tooltip = tip },
        tags.element { text = string.format('<span color="#a4d49b" size="small">+%d</span>', info.regen), tooltip = tip }
end

function health.elements(info)
    local result = {}
    local icon, amount = regen(info)
    if icon then result[1], result[2] = icon, amount end
    if info.burn then
        result[#result + 1] = tags.element {
            image = info.burn.brand and BRAND_IMAGE or BURN_IMAGE,
            tooltip = tooltip(vformat(_ "$name: -$hp HP per turn", {
                name = info.burn.brand and _ "Ember Brand" or _ "Burning", hp = info.burn.damage }), {
                vformat(_ "Takes $hp damage at the start of its next turn. Turns left: $n.",
                    { hp = info.burn.damage, n = info.burn.ticks }),
                _ "Resistance does not reduce it. A cleanse removes it. A new brand restarts the duration.",
            }),
        }
    end
    if info.tower then
        result[#result + 1] = tags.element {
            image = TOWER_IMAGE,
            tooltip = tooltip(vformat(_ "Tower aura: -$hp HP", { hp = info.tower }), {
                vformat(_ "Takes $hp damage at the start of the enemy army's turn if it stays within 3 hexes of the tower.",
                    { hp = info.tower }),
                _ "Resistance does not reduce it. Only the strongest tower aura applies.",
            }),
        }
    end
    if info.buffer then
        result[#result + 1] = tags.element {
            image = BUFFER_IMAGE,
            tooltip = tooltip(vformat(_ "Temporary HP: $hp", { hp = info.buffer }), {
                _ "Damage uses these HP first. Does not stack: the strongest source applies.",
            }),
        }
    end
    return result
end

return health
