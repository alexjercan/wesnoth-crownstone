--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local actions, tags = wesnoth.wml_actions, wml.tag
local traits = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_traits.lua")
local icons = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_upgrade_icons.lua")
local auras = wesnoth.dofile("~add-ons/wesnoth_moba/lua/combat_auras.lua")
local RANK_LIMIT = 20
local function load_catalog(path)
    local catalog = {}
    for hero in wml.child_range(wml.load("~add-ons/wesnoth_moba/lua/" .. path), "hero") do
        local branches = {}
        for branch in wml.child_range(hero, "branch") do
            branches[#branches + 1] = { id = branch.id, title = branch.title, description = branch.description,
                icon = branch.icon, ranks = wml.child_array(branch, "rank") }
        end
        catalog[hero.id] = { role = hero.role, inherited = hero.inherited, branches = branches,
            sprites = { [0] = hero.sprite_0, [10] = hero.sprite_10, [20] = hero.sprite_20 } }
    end
    return catalog
end

local catalog = load_catalog("hero_upgrades.cfg")
local rework_catalog = load_catalog("hero_rework.cfg")
local progression = { catalog = catalog, rework_catalog = rework_catalog }

local function active_catalog(unit)
    return unit.variables.cp_hero_rework and rework_catalog or catalog
end

local function apply_rework_sprite(unit, tier)
    if unit.type == "CP_Hero_Javelineer" then return end
    local sprite = rework_catalog[unit.type].sprites[tier]
    unit:remove_modifications({ id = "cp_hero_sprite" }, "object")
    unit:add_modification("object", { id = "cp_hero_sprite", silent = true,
        tags.effect { apply_to = "image_mod", add = "~O(0)~BLIT(" .. sprite .. ")" },
    })
end

function progression.hero_rank(unit)
    return unit.variables.cp_hero_rank or 0
end

progression.rank = traits.rank

function progression.cost(rank)
    return 10 + 2 * rank
end

function progression.initialize(unit, use_rework)
    unit.variables.cp_hero_rank = 0
    unit.max_experience = progression.cost(0)
    if use_rework then
        unit.variables.cp_hero_rework = true
        if unit.type == "CP_Hero_Rider" then
            unit:add_modification("object", { id = "cp_rework_lance", silent = true,
                tags.effect { apply_to = "attack", set_description = _ "lance", set_type = "pierce",
                    set_icon = "attacks/lance.png", set_damage = 11 },
            })
        end
        apply_rework_sprite(unit, 0)
        auras.attach(unit)
        return
    end
    local hero = assert(catalog[unit.type])
    local effects = traits.inherited_effects(unit.type)
    local trait = { id = "cp_inherited" }
    -- Engine abilities and weapon specials already provide their own label.
    if #effects == 0 then
        trait.name, trait.description = hero.inherited:match("^[^.]+"), hero.inherited
    end
    for _, effect in ipairs(effects) do trait[#trait + 1] = effect end
    unit:add_modification("trait", trait)
    auras.attach(unit)
end

function progression.options(unit)
    local hero = active_catalog(unit)[unit.type]
    local rank, available = progression.hero_rank(unit), {}
    if not hero or rank >= RANK_LIMIT or unit.experience < progression.cost(rank) then return available end
    for _, branch in ipairs(hero.branches) do
        local next_rank = progression.rank(unit, branch.id) + 1
        local choice = branch.ranks[next_rank]
        if choice and rank >= choice.min_rank then
            local label = #branch.ranks == 1 and branch.title or string.format("%s %d", branch.title, next_rank)
            available[#available + 1] = { id = branch.id, title = branch.title, label = label, rank = next_rank,
                icon = branch.icon, description = tostring(choice.description) .. "\n" .. tostring(branch.description) }
        end
    end
    return available
end

function progression.purchase(unit, id)
    for _, choice in ipairs(progression.options(unit)) do
        if choice.id == id then
            local rank = progression.hero_rank(unit)
            local xp = unit.experience - progression.cost(rank)
            local trait_id = "cp_upgrade_" .. id
            local new_rank = rank + 1
            local hp, moves, attacks = unit.hitpoints, unit.moves, unit.attacks_left
            local upkeep, resting, halo = unit.upkeep, unit.resting, unit.halo
            local rework = unit.variables.cp_hero_rework
            if not rework and choice.title == catalog[unit.type].inherited:match("^[^.]+") then
                unit:remove_modifications({ id = "cp_inherited" }, "trait")
            end
            unit:remove_modifications({ id = trait_id }, "trait")
            local trait = { id = trait_id, name = choice.label, description = choice.description }
            local effects = rework and traits.rework_effects or traits.effects
            for _, effect in ipairs(effects(id, choice.rank)) do trait[#trait + 1] = effect end
            unit:add_modification("trait", trait)
            unit.variables[trait_id] = choice.rank
            unit.variables.cp_hero_rank = new_rank
            if rework then
                if new_rank == 10 or new_rank == 20 then apply_rework_sprite(unit, new_rank) end
            else
                traits.update(unit)
            end
            unit.level = 1 + new_rank // 10
            unit.experience = xp
            unit.max_experience = new_rank < RANK_LIMIT and progression.cost(new_rank) or 99999
            unit.hitpoints, unit.moves, unit.attacks_left = math.min(hp, unit.max_hitpoints), moves, attacks
            unit.upkeep, unit.resting, unit.halo = upkeep, resting, halo
            if rework and id == "woodcraft" then traits.update_woodcraft_vision(unit) end
            return true
        end
    end
    return false
end

local function choose_upgrade(unit, options)
    local function default() return { index = 1 } end
    if wesnoth.sides[unit.side].controller == "ai" then return 1 end
    local result = wesnoth.sync.evaluate_single(_ "Hero Upgrades", function()
        local cfg = wml.get_child(wml.load("~add-ons/wesnoth_moba/gui/hero_upgrades.cfg"), "resolution")
        local selected
        local function preshow(dialog)
            dialog.heading.label = stringx.vformat(_ "Choose a Rank $rank Upgrade - $xp/$cost XP", {
                rank = progression.hero_rank(unit) + 1, xp = unit.experience, cost = progression.cost(progression.hero_rank(unit)),
            })
            for _, choice in ipairs(options) do
                local row = dialog.upgrades:add_item()
                local hero_icons = icons[unit.type] or {}
                row.upgrade_icon.label = (choice.icon or hero_icons[choice.id] or icons[choice.id] or "icons/amla-default.png") .. "~SCALE(40,40)"
                row.upgrade_name.label = choice.label
            end
            local function preview()
                dialog.details.label = options[dialog.upgrades.selected_index].description
            end
            dialog.upgrades.on_modified = preview
            dialog.upgrades.selected_index = 1
            dialog.upgrades:focus()
            preview()
        end
        repeat
            local result = gui.show_dialog(cfg, preshow, function(dialog)
                selected = dialog.upgrades.selected_index
            end)
            if result == -1 then return { index = selected } end
        until false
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

function progression.kill_xp(level)
    local base = wesnoth.game_config.kill_experience
    return level == 0 and base // 2 or base * level
end

function progression.show_xp(unit, amount)
    if not unit.variables.cp_hero or amount <= 0 or unit.hitpoints <= 0 then return end
    local viewer = wesnoth.interface.get_viewing_side()
    if viewer and viewer > 0 and not unit:matches { tags.filter_vision { side = viewer, visible = true } } then return end
    actions.floating_text { x = unit.x, y = unit.y, text = string.format(tostring(_ "+%d XP"), amount), color = "130,195,255" }
end

function progression.progress_text(unit)
    local rank = progression.hero_rank(unit)
    if rank == RANK_LIMIT then return _ "Hero Rank 20 (maximum)" end
    return stringx.vformat(_ "Hero Rank $rank: $xp/$cost XP toward the next rank.", {
        rank = rank, xp = unit.experience, cost = progression.cost(rank),
    })
end

return progression
