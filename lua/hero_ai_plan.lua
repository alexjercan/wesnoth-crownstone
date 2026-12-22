-- Build orders and shopping lists for AI-controlled hero sides.
-- Upgrade orders and item routes follow the Guides in clanker/game-design.html.
-- shop() and upgrade_index() run in synced events, so every client agrees.
local shop = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop.lua")
local shop_effects = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local plan = {}
local FOUNTAIN_RADIUS = 2 -- Match gameplay.lua.
local HEALED_HP, RESTED_HP = 0.9, 0.8 -- Match hero_ai.lua.

-- Twenty picks per hero, in order. Repeating a branch asks for its next rank.
plan.upgrades = {
    CP_Hero_Vanguard = {
        "iron_constitution", "hold_ground", "anchor_stance", "iron_constitution", "sweeping_spear",
        "sweeping_spear", "hold_ground", "sweeping_spear", "intercept", "sweeping_spear",
        "sweeping_spear", "iron_constitution", "iron_constitution", "anchor_stance", "anchor_stance",
        "anchor_stance", "intercept", "intercept", "intercept", "hold_ground",
    },
    CP_Hero_Archer = {
        "aimed_shot", "steady_aim", "aimed_shot", "steady_aim", "chain_arrow",
        "chain_arrow", "chain_arrow", "chain_arrow", "aimed_shot", "woodcraft",
        "chain_arrow", "aimed_shot", "steady_aim", "steady_aim", "woodcraft",
        "woodcraft", "woodcraft", "woodland_marksman", "woodland_marksman", "woodland_marksman",
    },
    CP_Hero_Pyromancer = {
        "ember_brand", "ember_brand", "flame_mastery", "ember_brand", "fireburst",
        "fireburst", "fireburst", "fireburst", "searing_heat", "ember_brand",
        "fireburst", "flame_mastery", "flame_mastery", "flame_mastery", "searing_heat",
        "searing_heat", "searing_heat", "spellshield", "spellshield", "spellshield",
    },
    CP_Hero_Shieldbearer = {
        "shield_lock", "shock", "guard_aura", "shield_lock", "aftershock",
        "aftershock", "aftershock", "aftershock", "shock", "fortitude",
        "aftershock", "shock", "shock", "shield_lock", "shield_lock",
        "guard_aura", "guard_aura", "guard_aura", "fortitude", "fortitude",
    },
    CP_Hero_Duelist = {
        "blade_mastery", "blade_mastery", "evasion", "parry", "critical_strike",
        "evasion", "critical_strike", "critical_strike", "critical_strike", "blade_mastery",
        "critical_strike", "blade_mastery", "evasion", "evasion", "parry",
        "parry", "parry", "ghost_step", "ghost_step", "ghost_step",
    },
    CP_Hero_Rider = {
        "lance_charge", "trailblazer", "lance_charge", "second_wind", "momentum",
        "momentum", "lance_charge", "momentum", "lance_charge", "momentum",
        "momentum", "trailblazer", "recon", "recon", "recon",
        "recon", "second_wind", "second_wind", "second_wind", "trailblazer",
    },
    CP_Hero_Javelineer = {
        "javelin_mastery", "kite", "javelin_mastery", "kite", "javelin_fan",
        "javelin_fan", "javelin_mastery", "javelin_fan", "javelin_fan", "javelin_mastery",
        "javelin_fan", "kite", "kite", "pinpoint_throw", "pinpoint_throw",
        "pinpoint_throw", "pinpoint_throw", "field_armor", "field_armor", "field_armor",
    },
    CP_Hero_General = {
        "leadership", "formation", "good_fortune", "leadership", "grand_rally",
        "grand_rally", "formation", "grand_rally", "good_fortune", "grand_rally",
        "grand_rally", "leadership", "leadership", "formation", "formation",
        "good_fortune", "good_fortune", "reserve_orders", "reserve_orders", "reserve_orders",
    },
    CP_Hero_Frostcaller = {
        "frost_mend", "cold_snap", "frost_mend", "frost_mend", "winter_dread",
        "frost_mend", "winter_dread", "winter_dread", "winter_dread", "rime_armor",
        "winter_dread", "cold_snap", "cold_snap", "cold_snap", "rime_armor",
        "rime_armor", "rime_armor", "frozen_crossing", "frozen_crossing", "frozen_crossing",
    },
    CP_Hero_Lightkeeper = {
        "radiant_mend", "radiant_mend", "beacon", "radiant_mend", "blinding_light",
        "radiant_mend", "blinding_light", "blinding_light", "blinding_light", "blessed_march",
        "blinding_light", "beacon", "beacon", "beacon", "blessed_march",
        "blessed_march", "blessed_march", "guiding_light", "guiding_light", "guiding_light",
    },
}

-- Purchases in order. A recipe consumes the ingredients that the hero holds.
local function items(...)
    local list = {}
    for i, id in ipairs { ... } do list[i] = "cp254-" .. id end
    return list
end

plan.items = {
    CP_Hero_Vanguard = items("wooden-shield", "iron-rivet", "bulwark-shield", "padded-vest", "bastion-shield",
        "blade", "breaker-blade", "marching-boots", "ironclad-greaves"),
    CP_Hero_Archer = items("blade", "blade", "twinfang-blade", "hunters-bow", "duelists-edge", "stormfang-blade",
        "slayer-bow", "crimson-blade"),
    CP_Hero_Pyromancer = items("oak-staff", "iron-rivet", "starshard-staff", "oak-staff", "soulleech-staff",
        "eclipse-staff", "cloak", "spellguard-cloak", "ironclad-greaves"),
    CP_Hero_Shieldbearer = items("marching-boots", "iron-rivet", "ironclad-greaves", "cloak", "spellguard-cloak",
        "blade", "breaker-blade"),
    CP_Hero_Duelist = items("blade", "blade", "twinfang-blade", "blade", "duelists-edge", "stormfang-blade",
        "blade", "crimson-blade", "ironclad-greaves"),
    CP_Hero_Rider = items("blade", "iron-rivet", "crimson-blade", "blade", "twinfang-blade", "crimson-reaver",
        "blade", "duelists-edge", "bulwark-shield"),
    CP_Hero_Javelineer = items("blade", "padded-vest", "breaker-blade", "blade", "twinfang-blade", "marching-boots",
        "ironclad-greaves"),
    CP_Hero_General = items("wooden-shield", "field-dressing", "field-dressing", "healing-charm", "banner-buckler",
        "marching-boots", "ironclad-greaves", "blade", "breaker-blade"),
    CP_Hero_Frostcaller = items("oak-staff", "field-dressing", "field-dressing", "healing-charm", "menders-staff",
        "wooden-shield", "healing-charm", "banner-buckler", "cloak", "spellguard-cloak"),
    CP_Hero_Lightkeeper = items("oak-staff", "field-dressing", "field-dressing", "healing-charm", "menders-staff",
        "wooden-shield", "healing-charm", "banner-buckler", "marching-boots", "ironclad-greaves"),
}

-- Draft roles, from the hero roles in clanker/game-design.html.
local ROSTER = {
    { "CP_Hero_Vanguard", "tank" }, { "CP_Hero_Shieldbearer", "tank" },
    { "CP_Hero_Archer", "carry" }, { "CP_Hero_Pyromancer", "carry" }, { "CP_Hero_Duelist", "carry" },
    { "CP_Hero_Rider", "carry" }, { "CP_Hero_Javelineer", "carry" },
    { "CP_Hero_General", "support" }, { "CP_Hero_Frostcaller", "support" }, { "CP_Hero_Lightkeeper", "support" },
}
plan.roles = {}
for _, entry in ipairs(ROSTER) do plan.roles[entry[1]] = entry[2] end

-- Team compositions by team size, with draft weights. A solo hero mostly
-- takes a carry. Two heroes take two carries or a carry with a helper.
-- Three heroes mostly take a tank, a carry, and a support.
plan.compositions = {
    { { weight = 8, "carry" }, { weight = 1, "tank" }, { weight = 1, "support" } },
    { { weight = 5, "carry", "carry" }, { weight = 3, "carry", "support" }, { weight = 2, "tank", "carry" } },
    { { weight = 14, "tank", "carry", "support" }, { weight = 3, "tank", "carry", "carry" },
        { weight = 3, "carry", "carry", "support" } },
}

-- Hero sides of a team in side order, with the drafted hero type or nil.
local function team_slots(side)
    local team = wesnoth.sides[side].team_name
    local types = {}
    for _, entry in ipairs(ROSTER) do
        local owner = wml.variables["cp_draft." .. entry[1]]
        if owner then types[owner] = entry[1] end
    end
    local slots = {}
    for other = 1, 6 do
        local player = wesnoth.sides[other]
        if player and player.controller ~= "null" and player.team_name == team then
            slots[#slots + 1] = { side = other, type = types[other] }
        end
    end
    return slots
end

local function weighted(choices)
    local total = 0
    for _, choice in ipairs(choices) do total = total + choice.weight end
    if total <= 0 then return nil end
    local roll = mathx.random(total)
    for _, choice in ipairs(choices) do
        roll = roll - choice.weight
        if roll <= 0 then return choice end
    end
end

-- Remove the roles in taken from the list. Return nil if a taken role is missing.
local function remaining(roles, taken)
    local left = {}
    for _, role in ipairs(roles) do left[#left + 1] = role end
    for _, role in ipairs(taken) do
        local found = false
        for i, other in ipairs(left) do
            if other == role then table.remove(left, i); found = true; break end
        end
        if not found then return nil end
    end
    return left
end

-- Choose a composition for a team of team_size heroes whose drafted heroes
-- have the roles in taken. Keep plan if it still fits. Returns the roles.
function plan.composition(team_size, taken, current)
    if current and remaining(current, taken) then return current end
    local options = {}
    for _, comp in ipairs(plan.compositions[math.max(1, math.min(team_size, 3))]) do
        if remaining(comp, taken) then options[#options + 1] = comp end
    end
    local chosen = weighted(options)
    local roles = {}
    for _, role in ipairs(chosen or {}) do roles[#roles + 1] = role end
    return roles
end

-- Pick a hero from available for a role that comp still needs after taken.
-- Uses the synced random generator, so call it only from a synced event.
function plan.pick(comp, taken, available)
    local order = {}
    for _, role in ipairs(remaining(comp, taken) or {}) do order[#order + 1] = { weight = 1, role = role } end
    -- Try the missing roles in random order, then any hero.
    while order[1] do
        local pick = weighted(order)
        local pool = {}
        for _, id in ipairs(available) do
            if plan.roles[id] == pick.role then pool[#pool + 1] = id end
        end
        if pool[1] then return pool[mathx.random(#pool)] end
        for i, entry in ipairs(order) do
            if entry == pick then table.remove(order, i); break end
        end
    end
    return available[mathx.random(#available)]
end

-- Pick a hero for an AI side. The first AI pick of a team stores the team
-- composition, so later AI picks follow it. Returns nil when the hero AI is
-- off for the side.
function plan.draft(side, available)
    if not plan.active(side) or not available[1] then return nil end
    local slots = team_slots(side)
    local taken = {}
    for _, slot in ipairs(slots) do
        if slot.type then taken[#taken + 1] = plan.roles[slot.type] end
    end
    local key = "cp_ai_composition_" .. wesnoth.sides[side].team_name
    local stored = wml.variables[key]
    local current = stored and stored ~= "" and stringx.split(stored) or nil
    local comp = plan.composition(#slots, taken, current)
    wml.variables[key] = table.concat(comp, ",")
    return plan.pick(comp, taken, available)
end

-- slots lists the team's hero sides in side order, as { side =, type = }.
-- type is nil for a hero that is not drafted yet.
function plan.lane_in(slots, side)
    local index = 1
    for i, slot in ipairs(slots) do
        if slot.side == side then index = i end
    end
    if #slots < 3 then return index % 2 == 1 and "north" or "south" end
    local solo, carries, supports, undrafted = nil, {}, 0, false
    for _, slot in ipairs(slots) do
        local role = slot.type and plan.roles[slot.type]
        if not slot.type then undrafted = true
        elseif role == "tank" then solo = solo or slot.side
        elseif role == "carry" then carries[#carries + 1] = slot.side
        else supports = supports + 1 end
    end
    if not solo and not undrafted then
        solo = (#carries >= 2 or supports == 0) and carries[#carries] or slots[#slots].side
    end
    return solo == side and "south" or "north"
end

function plan.lane(side)
    return plan.lane_in(team_slots(side), side)
end

-- Tests set cp_hero_ai_off to keep scripted heroes still.
function plan.active(side)
    local player = side and side >= 1 and side <= 6 and wesnoth.sides[side]
    return player and player.controller == "ai" and not wml.variables.cp_hero_ai_off or false
end

-- A slot that the lobby or a replaced player hands to a Computer Player also
-- gets the stock RCA main loop. It would move the hero after the hero
-- candidate action ends, so remove it. Call from a synced event.
function plan.prepare(side)
    if not plan.active(side) then return end
    local hero = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
    local mode = hero and hero.variables.cp_ai_return
    if mode then
        local fountain = wesnoth.current.map.special_locations[wesnoth.sides[side].team_name .. "_fountain"]
        local at_fountain = wesnoth.map.distance_between(hero.x, hero.y, fountain.x, fountain.y) <= FOUNTAIN_RADIUS
        if (at_fountain and hero.hitpoints >= hero.max_hitpoints * HEALED_HP)
            or (mode == "heal" and hero.hitpoints >= hero.max_hitpoints * RESTED_HP) then
            hero.variables.cp_ai_return = nil
        end
    end
    for ai_cfg in wml.child_range(wesnoth.sides[side].__cfg, "ai") do
        for stage in wml.child_range(ai_cfg, "stage") do
            if stage.id == "main_loop" then
                wesnoth.sides.delete_ai_component(side, "stage[main_loop]")
                return
            end
        end
    end
end

-- AI evaluation cannot change game state. The hero candidate action starts a
-- retreat ("heal") or a shop trip ("shop") through this synced command, so all
-- clients store the same flag. prepare() clears it.
function wesnoth.custom_synced_commands.cp_hero_ai_return(cfg)
    local side = wesnoth.current.side
    if not plan.active(side) or (cfg.mode ~= "heal" and cfg.mode ~= "shop") then return end
    local hero = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
    if hero and hero.variables.cp_hero then hero.variables.cp_ai_return = cfg.mode end
end

-- The next item on the list, or nil when the list is done.
function plan.next_item(hero)
    local list = plan.items[hero.type]
    return list and list[(hero.variables.cp_ai_shop_step or 0) + 1]
end

-- Net price of the next item, after credit for held ingredients.
function plan.next_price(hero)
    local id = plan.next_item(hero)
    if not id then return end
    local quote, reason = shop.quote(hero, id)
    if not quote or reason == "inventory_full" then return end
    return quote.net_price
end

-- Buy list items in order while the hero stands at its fountain. Skip an item
-- that has no free slot. Stop at the first item that the side cannot afford.
function plan.shop(side)
    if not plan.active(side) then return end
    local hero = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
    if not hero or not hero.variables.cp_hero then return end
    local bought = false
    while true do
        local id = plan.next_item(hero)
        if not id then break end
        local ok, reason = shop.apply(hero.id, id)
        if ok then bought = true end
        if not ok and reason ~= "inventory_full" and reason ~= "unknown_item" then break end
        hero.variables.cp_ai_shop_step = (hero.variables.cp_ai_shop_step or 0) + 1
    end
    if bought then shop_effects.refresh(hero) end
end

-- Choose the earliest unbought pick in the build order. Fall back to the first option.
function plan.upgrade_index(unit, options)
    local order = plan.upgrades[unit.type]
    if not order or not plan.active(unit.side) then return 1 end
    local counts = {}
    for _, branch in ipairs(order) do
        counts[branch] = (counts[branch] or 0) + 1
        for i, option in ipairs(options) do
            if option.id == branch and option.rank == counts[branch] then return i end
        end
    end
    return 1
end

return plan
