local towers = wesnoth.require("~add-ons/wesnoth-crownstone/lua/towers.lua")
local scoreboard = {}
local state = wml.variables
local HERO_SLOTS, SIDES_PER_ROUND = 6, 8

local function row_key(side)
    return "cp_scoreboard.slot_" .. side
end

local function hits_key(side)
    return "cp_scoreboard.hits_" .. side
end

local function contributor_key(victim_side, source_side)
    return hits_key(victim_side) .. ".slot_" .. source_side
end

local function support_key(ally_side, source_side)
    return "cp_scoreboard.support_" .. ally_side .. ".slot_" .. source_side
end

-- Hero kills by the towers and lane creeps of an army. No hero owns these kills.
local function team_kills_key(army_side)
    return "cp_scoreboard.team_kills_" .. army_side
end

local function stamp()
    -- Keep empty slots in the clock so a controller change cannot change the window.
    return wesnoth.current.turn * SIDES_PER_ROUND + wesnoth.current.side
end

local function enrolled_hero(unit)
    return unit and unit.variables.cp_hero and unit.side <= HERO_SLOTS
        and state[row_key(unit.side) .. ".hero_id"] == unit.id
end

local function increment(side, field, amount)
    local key = row_key(side) .. "." .. field
    local count = (state[key] or 0) + (amount or 1)
    state[key] = count
    return count
end

function scoreboard.enroll(hero)
    if wesnoth.current.synced_state ~= "synced" or not hero.variables.cp_hero or hero.side > HERO_SLOTS then return end
    local key = row_key(hero.side)
    if not state[key .. ".hero_id"] then
        state[key] = { hero_id = hero.id, hero_type = hero.type, kills = 0, deaths = 0, assists = 0, last_hits = 0 }
    end
end

-- amount is effective HP removed, including any temporary HP spent by the hit.
function scoreboard.damage(source, victim, amount, absent_source_id)
    if wesnoth.current.synced_state ~= "synced" or not amount or amount <= 0
        or not enrolled_hero(victim) then return end
    increment(victim.side, "damage_taken", amount)
    if enrolled_hero(source) and wesnoth.sides.is_enemy(source.side, victim.side) then
        increment(source.side, "hero_damage_dealt", amount)
        state[contributor_key(victim.side, source.side)] = stamp()
    elseif not source and absent_source_id then
        -- Delayed damage still belongs to the caster. Keep existing assist and
        -- kill eligibility, which require a source on the map, unchanged.
        for side = 1, HERO_SLOTS do
            if state[row_key(side) .. ".hero_id"] == absent_source_id and wesnoth.sides.is_enemy(side, victim.side) then
                increment(side, "hero_damage_dealt", amount)
                break
            end
        end
    end
end

function scoreboard.heal(source, amount)
    if wesnoth.current.synced_state == "synced" and amount > 0 and enrolled_hero(source) then
        increment(source.side, "healing_done", amount)
    end
end

-- SOURCE gave real help to an allied hero: healing that restored HP, a cleanse that
-- removed an effect, an intercepted strike, or temporary HP that absorbed damage.
function scoreboard.support(source, ally)
    if wesnoth.current.synced_state ~= "synced" or not enrolled_hero(source) or not enrolled_hero(ally)
        or source.side == ally.side or wesnoth.sides.is_enemy(source.side, ally.side) then return end
    state[support_key(ally.side, source.side)] = stamp()
end

function scoreboard.earn_gold(side, amount)
    if wesnoth.current.synced_state == "synced" and amount > 0 and state[row_key(side) .. ".hero_id"] then
        increment(side, "gold_earned", amount)
    end
end

-- The engine grants income and resolves native poison between these events.
-- No scenario HP or gold changes run between these samples.
function scoreboard.before_refresh(side)
    if wesnoth.current.synced_state ~= "synced" then return end
    local id = state[row_key(side) .. ".hero_id"]
    if not id then return end
    local hero = wesnoth.units.get(id)
    state["cp_scoreboard.refresh"] = { side = side, turn = wesnoth.current.turn,
        gold = wesnoth.sides[side].gold, poisoned_hp = hero and hero.status.poisoned and hero.hitpoints or nil }
end

function scoreboard.after_refresh(side)
    if wesnoth.current.synced_state ~= "synced" then return end
    local before = state["cp_scoreboard.refresh"]
    if not before or before.side ~= side or before.turn ~= wesnoth.current.turn then return end
    state["cp_scoreboard.refresh"] = nil
    scoreboard.earn_gold(side, wesnoth.sides[side].gold - before.gold)
    if before.poisoned_hp then
        local hero = wesnoth.units.get(state[row_key(side) .. ".hero_id"])
        if hero then scoreboard.damage(nil, hero, before.poisoned_hp - hero.hitpoints) end
    end
end

-- Sides that helped KILLER_SIDE to kill the hero of VICTIM_SIDE within one full
-- round: they damaged the victim, or supported a hero who did. KILLER_SIDE is a
-- hero slot, or an army for a team kill.
local function assistants(victim_side, killer_side)
    local now, fighters, result = stamp(), { [killer_side] = true }, {}
    local function recent(key)
        local last = state[key]
        return last and now - last <= SIDES_PER_ROUND
    end
    for side = 1, HERO_SLOTS do
        if wesnoth.sides.is_enemy(side, victim_side) and recent(contributor_key(victim_side, side)) then fighters[side] = true end
    end
    for side = 1, HERO_SLOTS do
        if side ~= killer_side and not wesnoth.sides.is_enemy(side, killer_side) then
            local helped = fighters[side]
            for ally = 1, HERO_SLOTS do
                helped = helped or (fighters[ally] and recent(support_key(ally, side)))
            end
            if helped then result[#result + 1] = side end
        end
    end
    return result
end

-- A tower or lane creep of an army that is an enemy of VICTIM.
local function army_killer(killer, victim)
    return killer and (towers.pulses[killer.type] or killer.variables.cp_lane and not killer.variables.cp_camp)
        and wesnoth.sides.is_enemy(killer.side, victim.side)
end

-- Return the killer's streak, the assisting sides, and true for a team kill.
-- A team kill has no streak. Other deaths of a hero return nothing.
function scoreboard.death(victim, killer)
    if wesnoth.current.synced_state ~= "synced" then return end
    local credited = enrolled_hero(killer) and wesnoth.sides.is_enemy(killer.side, victim.side)
    if enrolled_hero(victim) then
        local side = victim.side
        increment(side, "deaths")
        state[row_key(side) .. ".kill_streak"] = nil
        local streak, helpers
        local team_kill = not credited and army_killer(killer, victim) or false
        if credited then
            increment(killer.side, "kills")
            streak = increment(killer.side, "kill_streak")
        elseif team_kill then
            local key = team_kills_key(killer.side)
            state[key] = (state[key] or 0) + 1
        end
        if credited or team_kill then
            helpers = assistants(side, killer.side)
            for _, helper in ipairs(helpers) do increment(helper, "assists") end
        end
        -- Clear even after an environmental death, before saving the hero for respawn.
        state[hits_key(side)] = nil
        return streak, helpers, team_kill -- Only an opposing hero kill gets an announcement.
    elseif credited and victim.variables.cp_lane then
        increment(killer.side, "last_hits")
    end
end

local function hero_rank(side, row)
    local hero = wesnoth.units.get(row.hero_id)
    if hero then return hero.variables.cp_hero_rank or 0 end
    local stored = state["cp_respawn_" .. side .. ".unit"]
    local variables = stored and wml.get_child(stored, "variables")
    return variables and variables.cp_hero_rank or 0
end

-- Detached data for one enrolled slot, including heroes waiting to respawn.
function scoreboard.player_row(side)
    if type(side) ~= "number" or side < 1 or side > HERO_SLOTS then return end
    local row = state[row_key(side)]
    if not row then return end
    return { side = side, hero_type = row.hero_type, kills = row.kills, deaths = row.deaths,
        assists = row.assists, last_hits = row.last_hits, rank = hero_rank(side, row),
        gold_earned = row.gold_earned or 0, hero_damage_dealt = row.hero_damage_dealt or 0,
        damage_taken = row.damage_taken or 0, healing_done = row.healing_done or 0 }
end

-- A detached view for the local UI. No player view means no rows.
function scoreboard.team_rows(viewing_side)
    local rows = {}
    if type(viewing_side) ~= "number" or viewing_side < 1 or viewing_side > HERO_SLOTS
        or not state[row_key(viewing_side) .. ".hero_id"] then return rows end
    for side = 1, HERO_SLOTS do
        if not wesnoth.sides.is_enemy(viewing_side, side) then
            rows[#rows + 1] = scoreboard.player_row(side)
        end
    end
    return rows
end

-- Hero kills by the towers and lane creeps of the army on the team of SIDE.
function scoreboard.team_kills(side)
    local army = wesnoth.sides.is_enemy(7, side) and 8 or 7
    return state[team_kills_key(army)] or 0
end

function scoreboard.match_summary()
    if not state.cp_match_result then return end
    local teams = {
        { side = 7, rows = {}, team_kills = scoreboard.team_kills(7) },
        { side = 8, rows = {}, team_kills = scoreboard.team_kills(8) },
    }
    local highlights = {}
    for side = 1, HERO_SLOTS do
        local row = scoreboard.player_row(side)
        if row then
            local team = wesnoth.sides.is_enemy(7, side) and teams[2] or teams[1]
            team.rows[#team.rows + 1] = row
            -- Scan in slot order and keep the first positive maximum on ties.
            for _, field in ipairs({ "kills", "assists", "last_hits" }) do
                local leader = highlights[field]
                if row[field] > (leader and leader[field] or 0) then highlights[field] = row end
            end
        end
    end
    return teams, highlights
end

return scoreboard
