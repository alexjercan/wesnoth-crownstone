--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local milestones = {
    [3] = _ "Killing Spree",
    [4] = _ "Dominating",
    [5] = _ "Mega Kill",
    [6] = _ "Unstoppable",
    [7] = _ "Wicked Sick",
    [8] = _ "Monster Kill",
    [9] = _ "Godlike",
    [10] = _ "Beyond Godlike",
}

local function identity(unit)
    local player = wesnoth.sides[unit.side].__cfg.current_player
    -- Keep identities on one chat line even if a saved player name has controls.
    player = tostring(player or ""):gsub("%c", " "):match("^%s*(.-)%s*$")
    if player == "" then player = stringx.vformat(_ "Side $side", { side = unit.side }) end
    return stringx.vformat(_ "$player ($hero)", { player = player, hero = wesnoth.unit_types[unit.type].name })
end

return function(killer, victim, streak)
    -- Every kill after the tenth repeats the last title.
    local milestone = milestones[math.min(streak, 10)]
    local format = milestone and _ "$killer killed $victim. $milestone!" or _ "$killer killed $victim."
    -- This writes to the local chat display, not the network chat channel.
    -- Every client processing the synced death displays the same announcement once.
    wesnoth.interface.add_chat_message(_ "Crownstone Pass", stringx.vformat(format, {
        killer = identity(killer), victim = identity(victim), milestone = milestone,
    }))
end
