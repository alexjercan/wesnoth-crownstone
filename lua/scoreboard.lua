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

local function stamp()
    -- Keep empty slots in the clock so a controller change cannot change the window.
    return wesnoth.current.turn * SIDES_PER_ROUND + wesnoth.current.side
end

local function enrolled_hero(unit)
    return unit and unit.variables.cp_hero and unit.side <= HERO_SLOTS
        and state[row_key(unit.side) .. ".hero_id"] == unit.id
end

local function increment(side, field)
    local key = row_key(side) .. "." .. field
    local count = (state[key] or 0) + 1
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

function scoreboard.damage(source, victim, amount)
    if wesnoth.current.synced_state ~= "synced" or not amount or amount <= 0
        or not enrolled_hero(source) or not enrolled_hero(victim)
        or not wesnoth.sides.is_enemy(source.side, victim.side) then return end
    state[contributor_key(victim.side, source.side)] = stamp()
end

function scoreboard.death(victim, killer)
    if wesnoth.current.synced_state ~= "synced" then return end
    local credited = enrolled_hero(killer) and wesnoth.sides.is_enemy(killer.side, victim.side)
    if enrolled_hero(victim) then
        local side = victim.side
        increment(side, "deaths")
        state[row_key(side) .. ".kill_streak"] = nil
        local streak
        if credited then
            increment(killer.side, "kills")
            streak = increment(killer.side, "kill_streak")
            local now = stamp()
            for contributor = 1, HERO_SLOTS do
                if contributor ~= killer.side and wesnoth.sides.is_enemy(contributor, side) then
                    local last = state[contributor_key(side, contributor)]
                    if last and now - last <= SIDES_PER_ROUND then increment(contributor, "assists") end
                end
            end
        end
        -- Clear even after an environmental death, before saving the hero for respawn.
        state[hits_key(side)] = nil
        return streak -- Only an opposing hero kill gets an announcement.
    elseif credited and victim.variables.cp_lane then
        increment(killer.side, "last_hits")
    end
end

-- A detached view for the local UI. No player view means no rows.
function scoreboard.team_rows(viewing_side)
    local rows = {}
    if type(viewing_side) ~= "number" or viewing_side < 1 or viewing_side > HERO_SLOTS
        or not state[row_key(viewing_side) .. ".hero_id"] then return rows end
    for side = 1, HERO_SLOTS do
        if not wesnoth.sides.is_enemy(viewing_side, side) then
            local row = state[row_key(side)]
            if row then
                rows[#rows + 1] = { side = side, hero_type = row.hero_type, kills = row.kills,
                    deaths = row.deaths, assists = row.assists, last_hits = row.last_hits }
            end
        end
    end
    return rows
end

return scoreboard
