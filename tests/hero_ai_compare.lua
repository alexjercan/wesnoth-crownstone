-- Match log for scripts/compare_hero_ai.py. It reads state and changes nothing.
local SIDES = { 1, 2, 3, 4, 5, 6 }
local STRUCTURES = "CP_Outer_Tower,CP_Inner_Tower,CP_Barracks_Gate,CP_Base_Tower,CP_Barracks,CP_Crownstone"

local function log(text)
    wesnoth.log("warn", "AI compare " .. text)
end

local function report()
    local turn = wesnoth.current.turn
    for _, side in ipairs(SIDES) do
        local row = wml.variables["cp_scoreboard.slot_" .. side] or {}
        local hero = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
        local stored = wml.variables["cp_respawn_" .. side .. ".unit"]
        local rank = hero and hero.variables.cp_hero_rank or stored and wml.get_child(stored, "variables").cp_hero_rank
        log(string.format("row turn=%d side=%d team=%s type=%s rank=%d gold=%d hits=%d kills=%d deaths=%d", turn, side,
            wesnoth.sides[side].team_name, hero and hero.type or stored and stored.type or "none", rank or 0,
            row.gold_earned or 0, row.last_hits or 0, row.kills or 0, row.deaths or 0))
    end
    for _, team in ipairs { "sw", "ne" } do
        local count, hp = 0, 0
        for _, unit in ipairs(wesnoth.units.find_on_map { side = team == "sw" and 7 or 8, type = STRUCTURES }) do
            count, hp = count + 1, hp + unit.hitpoints
        end
        log(string.format("structures turn=%d team=%s standing=%d hp=%d", turn, team, count, hp))
    end
end

wesnoth.game_events.add { name = "new turn", first_time_only = false, action = function()
    if wesnoth.current.turn % 15 == 0 then report() end
end }

-- The last turn without a result scores as a draw.
wesnoth.game_events.add { name = "side turn end", first_time_only = false, action = function()
    if wesnoth.current.turn == wesnoth.scenario.turns and wesnoth.current.side == 6 then report() end
end }

wesnoth.game_events.add { name = "die", first_time_only = false, action = function()
    local ctx = wesnoth.current.event_context
    local victim, killer = wesnoth.units.get(ctx.x1, ctx.y1), ctx.x2 and wesnoth.units.get(ctx.x2, ctx.y2)
    if not victim or victim.variables.cp_lane then return end
    log(string.format("death turn=%d victim=%s side=%d at=%d,%d by=%s side=%d", wesnoth.current.turn, victim.type, victim.side,
        victim.x, victim.y, killer and killer.type or "none", killer and killer.side or 0))
    if victim.type == "CP_Crownstone" then
        report()
        log(string.format("winner team=%s turn=%d", victim.side == 7 and "ne" or "sw", wesnoth.current.turn))
    end
end }
