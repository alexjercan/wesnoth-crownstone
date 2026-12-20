--! #textdomain wesnoth-crownstone-pass
-- Isolated Crownstone Pass economy playtest helpers (todo #448).
-- Active only when cp_economy_playtest_variant == "main".

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local actions = wesnoth.wml_actions
local state = wml.variables

local HERO_SLOTS = 6
local SIDES_PER_ROUND = 8
local FLAT_CREEP_KILL_XP = 4

local economy = {}

local function row_key(side)
    return "cp_scoreboard.slot_" .. side
end

local function contributor_key(victim_side, source_side)
    return "cp_scoreboard.hits_" .. victim_side .. ".slot_" .. source_side
end

local function enrolled_hero(unit)
    return unit and unit.variables.cp_hero and unit.side <= HERO_SLOTS
        and state[row_key(unit.side) .. ".hero_id"] == unit.id
end

function economy.variant()
    return state.cp_economy_playtest_variant
end

function economy.is_main()
    return state.cp_economy_playtest_variant == "main"
end

function economy.kill_xp(victim, fallback_kill_xp)
    if economy.is_main() and victim and victim.variables.cp_lane then
        return FLAT_CREEP_KILL_XP
    end
    return fallback_kill_xp(victim.level)
end

-- Runs during attack end, before Wesnoth adds native kill XP.
function economy.adjust_native_kill_xp(unit, opponent, fallback_kill_xp)
    local native_xp = fallback_kill_xp(opponent.level)
    local actual_xp = economy.kill_xp(opponent, fallback_kill_xp)
    if actual_xp ~= native_xp then
        unit.experience = unit.experience - (native_xp - actual_xp)
    end
    return actual_xp
end

-- Mirror scoreboard.death assist eligibility before scoreboard.death clears hits.
function economy.eligible_assists(victim, killer)
    if not economy.is_main() then return nil end
    if not enrolled_hero(victim) or not enrolled_hero(killer)
        or not wesnoth.sides.is_enemy(killer.side, victim.side) then
        return nil
    end
    local now = wesnoth.current.turn * SIDES_PER_ROUND + wesnoth.current.side
    local assists = {}
    for contributor = 1, HERO_SLOTS do
        if contributor ~= killer.side and wesnoth.sides.is_enemy(contributor, victim.side)
            and state[row_key(contributor) .. ".hero_id"] then
            local last = state[contributor_key(victim.side, contributor)]
            if last and now - last <= SIDES_PER_ROUND then
                assists[#assists + 1] = contributor
            end
        end
    end
    return assists
end

function economy.split_hero_bounty(bounty, assist_count)
    if not assist_count or assist_count <= 0 then
        return bounty, 0
    end
    local assist_pool = (bounty * 30) // 100
    local assist_share = assist_pool // assist_count
    local killer_share = bounty - assist_share * assist_count
    return killer_share, assist_share
end

function economy.can_show_feedback(unit, visible_to, viewer, full)
    if not unit then return false end
    if full then return true end
    return visible_to(unit, viewer)
end

function economy.payout_hero_bounty(killer, victim, bounty, assist_sides, scoreboard, visible_to)
    local killer_share, assist_share = economy.split_hero_bounty(bounty, #assist_sides)
    local killer_side = wesnoth.sides[killer.side]
    killer_side.gold = killer_side.gold + killer_share
    scoreboard.earn_gold(killer.side, killer_share)

    local viewer, full = wesnoth.interface.get_viewing_side()
    if assist_share > 0 then
        local text = string.format(tostring(_ "+%d gold"), assist_share)
        for _, side in ipairs(assist_sides) do
            local ally = wesnoth.sides[side]
            ally.gold = ally.gold + assist_share
            scoreboard.earn_gold(side, assist_share)
            local helper_id = state[row_key(side) .. ".hero_id"]
            local helper = helper_id and wesnoth.units.get(helper_id)
            if economy.can_show_feedback(helper, visible_to, viewer, full) then
                actions.floating_text { x = helper.x, y = helper.y, text = text, color = "255,220,80" }
            end
        end
    end
    return killer_share, assist_share
end

return economy
