--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local actions, tags = wesnoth.wml_actions, wml.tag
local traits = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
local upgrade_dialog = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_upgrade_dialog.lua")
local auras = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/combat_auras.lua")
local ai_plan = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_ai_plan.lua")
local preserve = wesnoth.require("~add-ons/wesnoth-crownstone/lua/unit_state.lua")
local RANK_LIMIT = 21
local function load_catalog()
    local catalog = {}
    for hero in wml.child_range(wml.load("~add-ons/wesnoth-crownstone/lua/hero_rework.cfg"), "hero") do
        local branches = {}
        for branch in wml.child_range(hero, "branch") do
            branches[#branches + 1] = { id = branch.id, title = branch.title, description = branch.description,
                icon = branch.icon, ranks = wml.child_array(branch, "rank") }
        end
        catalog[hero.id] = { role = hero.role, branches = branches }
    end
    return catalog
end

local catalog = load_catalog()
-- Increase RULES when saved heroes, items or creeps need a migration.
local progression = { catalog = catalog, RULES = 8 }

-- The unit level mirrors this value. The variable stays correct while the
-- engine rebuilds a unit, and in saves made before the level showed it.
function progression.hero_rank(unit)
    return unit.variables.cp_hero_rank or 0
end

progression.rank = traits.rank

function progression.cost(rank)
    return 10 + 2 * rank
end

local function upgrade_trait(unit, branch, rank)
    local id, ranks = "cp_upgrade_" .. branch.id, branch.ranks
    local label = #ranks == 1 and branch.title or string.format("%s %d", branch.title, rank)
    local trait = { id = id, name = label, description = tostring(ranks[rank].description) .. "\n" .. tostring(branch.description) }
    for _, effect in ipairs(traits.effects(branch.id, rank)) do trait[#trait + 1] = effect end
    unit:remove_modifications({ id = id }, "trait")
    unit:add_modification("trait", trait)
    unit.variables[id] = rank
end

progression.MAX_RANK = RANK_LIMIT

function progression.at_max_rank(unit)
    return unit.variables.cp_hero and progression.hero_rank(unit) >= RANK_LIMIT
end

-- A max-level hero has no XP to spend, so it keeps none. XP is never negative.
function progression.clamp_xp(unit)
    if not unit.variables.cp_hero then return end
    if progression.at_max_rank(unit) then
        unit.experience, unit.max_experience = 0, progression.cost(RANK_LIMIT)
    elseif unit.experience < 0 then
        unit.experience = 0
    end
end

function progression.initialize(unit)
    unit.variables.cp_hero_rank = 0
    unit.variables.cp_hero_rework = true
    unit.variables.cp_rules = progression.RULES
    unit.level = 0
    unit.max_experience = progression.cost(0)
    auras.attach(unit)
end

function progression.options(unit)
    local hero = catalog[unit.type]
    local rank, available = progression.hero_rank(unit), {}
    if not hero or rank >= RANK_LIMIT or unit.experience < progression.cost(rank) then return available end
    for _, branch in ipairs(hero.branches) do
        local next_rank = progression.rank(unit, branch.id) + 1
        local choice = branch.ranks[next_rank]
        if choice and rank >= choice.min_rank then
            local label = #branch.ranks == 1 and branch.title or string.format("%s %d", branch.title, next_rank)
            available[#available + 1] = { id = branch.id, branch = branch, title = branch.title, label = label, rank = next_rank,
                icon = branch.icon, effect = choice.effect or choice.description, prose = branch.description,
                description = tostring(choice.description) .. "\n" .. tostring(branch.description) }
        end
    end
    return available
end

function progression.purchase(unit, id)
    for _, choice in ipairs(progression.options(unit)) do
        if choice.id == id then
            local rank = progression.hero_rank(unit)
            local xp, new_rank = unit.experience - progression.cost(rank), rank + 1
            preserve(unit, function() upgrade_trait(unit, choice.branch, choice.rank) end)
            unit.variables.cp_hero_rank = new_rank
            unit.level = new_rank
            unit.experience, unit.max_experience = xp, progression.cost(new_rank)
            progression.clamp_xp(unit)
            traits.update_percent_hp(unit)
            if id == "woodcraft" then traits.update_woodcraft_vision(unit) end
            if id == "recon" then traits.update_night_vision(unit) end
            return true
        end
    end
    return false
end

-- Skills of the first rework version that have a replacement keep their rank.
local RENAMED = {
    flurry = "blade_mastery", riposte = "parry", cinderfield = "flame_mastery", backdraft = "searing_heat",
    heavy_footing = "fortitude", quiet_draw = "woodland_marksman", javelin_quiver = "javelin_mastery",
    set_javelin = "field_armor", rescue_beacon = "blessed_march",
}

-- Rebuild a hero from a save with older rules. A hero with skills that no longer
-- exist gets its XP back, and chooses again at its next turn.
function progression.migrate(unit)
    local vars, previous = unit.variables, {}
    if vars.cp_rules == progression.RULES then return false end
    for _, branch in ipairs(catalog[unit.type].branches) do previous[branch.id] = 0 end
    local level, total, valid = progression.hero_rank(unit), 0, vars.cp_hero_rework
    for name, value in pairs(vars.__cfg) do
        local id = type(name) == "string" and name:match("^cp_upgrade_([%w_]+)$")
        if id then
            local current = RENAMED[id] or id
            if previous[current] then
                previous[current], total = math.max(previous[current], value), total + value
            else
                valid = false
            end
            vars[name] = nil
        end
    end
    valid = valid and total == level
    preserve(unit, function()
        for trait in wml.child_range(wml.get_child(unit.__cfg, "modifications") or {}, "trait") do
            if trait.id == "cp_inherited" or tostring(trait.id):match("^cp_upgrade_") then
                unit:remove_modifications({ id = trait.id }, "trait")
            end
        end
        for _, id in ipairs { "cp_strong_hp", "cp_archer_aim" } do unit:remove_modifications { id = id } end
        unit:remove_modifications { id = auras.OBJECT }
        for _, branch in ipairs(catalog[unit.type].branches) do
            local rank = valid and math.min(previous[branch.id], #branch.ranks) or 0
            if rank > 0 then upgrade_trait(unit, branch, rank) end
        end
        auras.attach(unit)
    end)
    vars.cp_hero_rework = true
    vars.cp_rules = progression.RULES
    if not valid then
        for rank = 0, level - 1 do unit.experience = unit.experience + progression.cost(rank) end
        vars.cp_hero_rank = 0
        level = 0
    end
    unit.level = level
    unit.max_experience = progression.cost(level)
    progression.clamp_xp(unit)
    return true
end

local function choose_upgrade(unit, options)
    local function default() return { index = 1 } end
    if wesnoth.sides[unit.side].controller == "ai" then return ai_plan.upgrade_index(unit, options) end
    local result = wesnoth.sync.evaluate_single(_ "Hero Upgrades", function()
        local rank = progression.hero_rank(unit)
        local heading = stringx.vformat(_ "Choose a Level $rank Upgrade", { rank = rank + 1 })
        local xp = stringx.vformat(_ "$xp/$cost XP", { xp = unit.experience, cost = progression.cost(rank) })
        return { index = upgrade_dialog.choose(heading, xp, options) }
    end, default, unit.side)
    return options[result.index] and result.index or 1
end

function progression.advance(unit, max_ranks)
    if not unit or not unit.variables.cp_hero or unit.hitpoints <= 0 then return end
    for _ = 1, max_ranks or RANK_LIMIT do
        local options = progression.options(unit)
        if not options[1] then return end
        local choice = options[choose_upgrade(unit, options)]
        if not progression.purchase(unit, choice.id) then return end
    end
end

function progression.refresh(side)
    for _, hero in ipairs(wesnoth.units.find_on_map { side = side, canrecruit = true }) do
        progression.advance(hero)
    end
end

function actions.cp_advance_hero()
    local ctx = wesnoth.current.event_context
    progression.advance(wesnoth.units.get(ctx.x1, ctx.y1))
end

-- The level that sets XP rewards. Hero levels 0-9, 10-19, and 20-21 count as 1, 2,
-- and 3. The level 0 Gryphon camp creep counts as level 1. Other units use their native level.
local XP_LEVEL = { CP_Camp_Gryphon = 1 }
function progression.xp_level(unit)
    return unit.variables.cp_hero and 1 + progression.hero_rank(unit) // 10 or XP_LEVEL[unit.type] or unit.level
end

-- Gold for the kill of HERO. The assist pool is a part of the same value.
function progression.hero_bounty(hero)
    return 4 * (progression.hero_rank(hero) + 1)
end

function progression.kill_xp(level)
    local base = wesnoth.game_config.kill_experience
    return level == 0 and base // 2 or base * level
end

function progression.show_xp(unit, amount)
    if not unit.variables.cp_hero or amount <= 0 or unit.hitpoints <= 0 or progression.at_max_rank(unit) then return end
    local viewer = wesnoth.interface.get_viewing_side()
    if viewer and viewer > 0 and not unit:matches { tags.filter_vision { side = viewer, visible = true } } then return end
    actions.floating_text { x = unit.x, y = unit.y, text = string.format(tostring(_ "+%d XP"), amount), color = "130,195,255" }
end

return progression
