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
-- info.regen is the recovery at the start of its own turn. info.ally_regen comes
-- from adjacent healers at the start of each healer's turn.
local function regen(info)
    if not info.regen then return end
    local total = info.regen + info.ally_regen
    if not info.hero and total == 0 then return end
    local lines = {}
    local function add(parts)
        for _index, part in ipairs(parts) do
            lines[#lines + 1] = vformat(_ "+$hp HP: $source", { hp = part.amount, source = part.source })
        end
    end
    if info.hero then
        lines[#lines + 1] = vformat(_ "At the start of its turn: +$hp HP", { hp = info.regen })
        add(info.parts)
    end
    if #info.ally_parts > 0 then
        lines[#lines + 1] = vformat(_ "At the start of each healer's turn: +$hp HP", { hp = info.ally_regen })
        add(info.ally_parts)
    end
    local title = vformat(_ "Health regen: +$hp HP per turn", { hp = total })
    return tags.element { image = REGEN_IMAGE, tooltip = tooltip(title, lines) }
end

function health.elements(info)
    local result = { regen(info) }
    if info.burn then
        result[#result + 1] = tags.element {
            image = info.burn.brand and BRAND_IMAGE or BURN_IMAGE,
            tooltip = tooltip(vformat(_ "$name: -$hp HP per turn", {
                name = info.burn.brand and _ "Ember Brand" or _ "Burning", hp = info.burn.damage }), {
                vformat(_ "Takes $hp damage at the start of its next turn. Turns left: $n.",
                    { hp = info.burn.damage, n = info.burn.ticks }),
                _ "Resistance does not reduce it. A cleanse removes it. A new hit restarts the duration and keeps the strongest Burn.",
            }),
        }
    end
    if info.tower then
        result[#result + 1] = tags.element {
            image = TOWER_IMAGE,
            tooltip = tooltip(vformat(_ "Tower aura: -$hp HP", { hp = info.tower }), {
                vformat(info.tower_estimate
                    and _ "Takes up to $hp damage at the start of the enemy army's turn if it stays within 3 hexes of the tower."
                    or _ "Takes $hp damage at the start of the enemy army's turn if it stays within 3 hexes of the tower.",
                    { hp = info.tower }),
                _ "The tower splits its damage among all enemy heroes and creeps in range. This share uses the current positions and the units you can see.",
                _ "Resistance does not reduce it. Only the largest share from all towers applies.",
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
