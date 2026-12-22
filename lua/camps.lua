-- Neutral forest camps (Crownstone Pass). Side 9 owns the camp creeps.
-- The map marks each camp hex with a special location named
-- camp_<team>_<kind>_<n>. Maps without these markers have no camps.
local camps = {}
local state = wml.variables

camps.SIDE = 9
local FIRST_TURN = 5
local RESPAWN_DELAY = 10
local RESET_RADIUS = 2
local KINDS = {
    goblins = { type = "CP_Camp_Goblin", gold = 2 },
    bats = { type = "CP_Camp_Bat", gold = 2 },
    wolves = { type = "CP_Camp_Wolf", gold = 3 },
    gryphons = { type = "CP_Camp_Gryphon", gold = 8 },
}
local GOLD = {}
for _, kind in pairs(KINDS) do GOLD[kind.type] = kind.gold end

-- Camps by id, each with its kind and sorted hexes.
local function layout()
    local list = {}
    for name, loc in pairs(wesnoth.current.map.special_locations) do
        local id, kind, index = name:match("^(camp_%a+_(%a+))_(%d+)$")
        if id and KINDS[kind] then
            list[id] = list[id] or { id = id, kind = kind, hexes = {} }
            list[id].hexes[#list[id].hexes + 1] = { loc[1], loc[2], index = tonumber(index) }
        end
    end
    local sorted = {}
    for _, camp in pairs(list) do
        table.sort(camp.hexes, function(a, b) return a.index < b.index end)
        sorted[#sorted + 1] = camp
    end
    table.sort(sorted, function(a, b) return a.id < b.id end)
    return sorted
end

local function active()
    return wesnoth.sides[camps.SIDE] ~= nil
end

local function due_key(camp)
    return "cp_camp_due." .. camp.id
end

local function members(camp)
    return wesnoth.units.find_on_map { side = camps.SIDE, wml.tag.filter_wml { wml.tag.variables { cp_camp = camp.id } } }
end

function camps.layout()
    return layout()
end

-- Schedule the first spawn. A loaded save keeps its own schedule.
function camps.setup()
    if not active() then return end
    for _, camp in ipairs(layout()) do
        if state[due_key(camp)] == nil then state[due_key(camp)] = FIRST_TURN end
    end
end

local function spawn(camp)
    local combat_auras = wesnoth.require("~add-ons/wesnoth-crownstone/lua/combat_auras.lua")
    local kind = KINDS[camp.kind]
    for _, hex in ipairs(camp.hexes) do
        local unit = wesnoth.units.create {
            type = kind.type, side = camps.SIDE, random_traits = false, upkeep = "loyal",
            facing = hex[1] < 21 and "ne" or "sw",
        }
        -- Camp creeps are creeps for item and combat rules. cp_camp marks them
        -- for the lane, hero AI, and reward rules.
        unit.variables.cp_lane = "camp"
        unit.variables.cp_camp = camp.id
        combat_auras.attach(unit)
        wesnoth.units.to_map(unit, hex[1], hex[2])
    end
end

local function free(camp)
    for _, hex in ipairs(camp.hexes) do
        if wesnoth.units.get(hex[1], hex[2]) then return false end
    end
    return true
end

local function threatened(camp)
    for _, hex in ipairs(camp.hexes) do
        for _, unit in ipairs(wesnoth.units.find_on_map {
            wml.tag.filter_location { x = hex[1], y = hex[2], radius = RESET_RADIUS } }) do
            if unit.side ~= camps.SIDE and not unit.status.invulnerable
                and wesnoth.sides.is_enemy(unit.side, camps.SIDE) then
                return true
            end
        end
    end
    return false
end

-- Start of side 9's turn: respawn due camps and reset camps with no enemy near.
function camps.turn()
    if not active() then return end
    local turn = wesnoth.current.turn
    for _, camp in ipairs(layout()) do
        local living = members(camp)
        if #living == 0 then
            local due = state[due_key(camp)]
            if due and turn >= due and free(camp) then
                spawn(camp)
                state[due_key(camp)] = nil
            end
        elseif not threatened(camp) then
            for _, unit in ipairs(living) do unit.hitpoints = unit.max_hitpoints end
        end
    end
end

function camps.bounty(unit)
    return GOLD[unit.type]
end

-- Call from the die event. The last camp creep to die starts the respawn timer.
function camps.died(unit)
    local id = unit.variables.cp_camp
    if not id then return end
    for _, other in ipairs(wesnoth.units.find_on_map { side = camps.SIDE }) do
        if other.id ~= unit.id and other.hitpoints > 0 and other.variables.cp_camp == id then return end
    end
    state["cp_camp_due." .. id] = wesnoth.current.turn + RESPAWN_DELAY
end

return camps
