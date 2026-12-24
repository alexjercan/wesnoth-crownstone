-- Draft, lanes, guides and shopping for AI-controlled hero sides.
-- Guides come from data/hero-guides.json (see clanker/hero-ai.md).
-- shop() and upgrade_index() run in synced events, so every client agrees.
local shop = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop.lua")
local shop_effects = wesnoth.require("~add-ons/wesnoth-crownstone/lua/shop_effects.lua")
local guides = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_guides.lua")
local ai_state = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_ai_state.lua")
local plan = {}

-- Guides, skill orders and item steps come from data/hero-guides.json through
-- the generated lua/hero_guides.lua. Each hero picks one guide per match.
plan.guides = guides

-- Conditions in a decision tree read these features. lane_of keeps
-- lane_allies in step with the lane split below.
function plan.features(side)
    return ai_state.features(side, function(other) return plan.lane(other) end)
end

-- Draft roles, from the hero roles in web/src/site/content/skills.ts.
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

-- The lane from the team split, before any lane decision.
function plan.home_lane(side)
    return plan.lane_in(team_slots(side), side)
end

-- The lane that the hero plays now: a stored lane decision, else the home lane.
function plan.lane(side)
    local hero = wesnoth.sides[side] and wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
    local chosen = hero and hero.variables.cp_ai_lane
    if chosen and chosen ~= "" then return chosen end
    return plan.home_lane(side)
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
    if hero and hero.variables.cp_hero then
        -- Decide an open if node now, so the hero has a price to go home for.
        if plan.resync(hero) then plan.items(hero, true) end
        plan.decide_lane(side, hero)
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

-- Info level stays off screen. The AI test enables it with --log-info=wml.
local function log(text)
    wesnoth.log("info", "Hero AI " .. text)
end

-- Walk a pick tree to its weighted leaf.
local function leaf(tree, features)
    while tree.cond do
        tree = ai_state.test(guides.conditions, tree.cond, features) and tree.yes or tree.no
    end
    return tree.weights
end

-- The lane tree's action for these features. Lane leaves have one choice, so
-- this does not use the random generator.
function plan.lane_action(features)
    return weighted(leaf(guides.lanes, features)).choice
end

-- Lane decision at the start of each AI turn (synced). Stores the lane in
-- cp_ai_lane and a base structure to defend in cp_ai_defend.
function plan.decide_lane(side, hero)
    local home = plan.home_lane(side)
    local features, targets = ai_state.lane_features(side, home, function(other) return plan.lane(other) end)
    local general = plan.features(side)
    for name, value in pairs(general) do features[name] = features[name] or value end
    local action = plan.lane_action(features)
    -- Hold: a hero that defends the other lane stays there while enemies are
    -- still near its tower and the home lane is calm. This stops lane flips
    -- when one creep dies or leaves vision.
    if action == "stay" and (hero.variables.cp_ai_lane_key or ""):match("^defend_other:")
        and features.other_pressure >= 2 and features.lane_pressure <= 1 then
        action = "defend_other"
    end
    local lane, defend = home, nil
    if action == "defend_other" then lane = home == "north" and "south" or "north"
    elseif action == "defend_base" and targets.defend then
        defend = targets.defend
        lane = defend:match("_(north)_") or defend:match("_(south)_") or home
    elseif action == "group_push" and targets.push then lane = targets.push end
    local key = action .. ":" .. lane .. ":" .. (defend or "")
    if key ~= (hero.variables.cp_ai_lane_key or "stay:" .. home .. ":") then
        log(string.format("side %d %s lane %s %s%s: %s", side, hero.type, action, lane,
            defend and (" " .. defend) or "", ai_state.describe(features)))
    end
    hero.variables.cp_ai_lane_key = key
    hero.variables.cp_ai_lane = lane ~= home and lane or nil
    hero.variables.cp_ai_defend = defend
end

-- The guide that the hero follows, or nil before the pick.
function plan.guide(hero)
    local hero_guides = guides.heroes[hero.type]
    local id = hero.variables.cp_ai_guide
    return hero_guides and id and hero_guides.guides[id]
end

-- Pick a guide once every hero is drafted. The first purchase waits for it, so
-- the opener already fits the matchup. Uses the synced random generator.
function plan.choose_guide(side, hero)
    if hero.variables.cp_ai_guide then return plan.guide(hero) end
    local hero_guides = guides.heroes[hero.type]
    if not hero_guides or not ai_state.draft_done(side) then return end
    local features = plan.features(side)
    local choice = weighted(leaf(hero_guides.pick, features))
    hero.variables.cp_ai_guide = choice.choice
    hero.variables.cp_ai_guide_path = plan.signature(hero_guides.guides[choice.choice])
    log(string.format("side %d %s guide %s: %s", side, hero.type, choice.choice, ai_state.describe(features)))
    return hero_guides.guides[choice.choice]
end

local function decisions(hero)
    local stored, map = hero.variables.cp_ai_choices or "", {}
    for node, branch in stored:gmatch("(%d+)=(%a+)") do map[tonumber(node)] = branch end
    return map
end

-- A number that changes when the item path of a guide changes.
function plan.signature(guide)
    local hash = 7
    local function add(text)
        for i = 1, #text do hash = (hash * 31 + text:byte(i)) % 1000000007 end
    end
    local function walk(steps)
        for _, step in ipairs(steps) do
            if type(step) == "string" then add(step .. ",")
            else
                add("(" .. step.node .. step.cond .. "?")
                walk(step.yes)
                add(":")
                walk(step.no)
                add(")")
            end
        end
    end
    walk(guide.items)
    return hash
end

-- Every way through the if nodes: { items, nodes }. A node stores its branch and
-- the number of items before it.
local function paths(steps)
    local result = { { items = {}, nodes = {} } }
    for _, step in ipairs(steps) do
        local extended = {}
        for _, path in ipairs(result) do
            for _, branch in ipairs(type(step) == "string" and { "item" } or { "yes", "no" }) do
                local tails = branch == "item" and { { items = { step }, nodes = {} } } or paths(step[branch])
                for _, tail in ipairs(tails) do
                    local items, nodes = { table.unpack(path.items) }, { table.unpack(path.nodes) }
                    if branch ~= "item" then nodes[#nodes + 1] = { node = step.node, branch = branch, at = #path.items } end
                    for _, node in ipairs(tail.nodes) do
                        nodes[#nodes + 1] = { node = node.node, branch = node.branch, at = node.at + #path.items }
                    end
                    for _, id in ipairs(tail.items) do items[#items + 1] = id end
                    extended[#extended + 1] = { items = items, nodes = nodes }
                end
            end
        end
        result = extended
    end
    return result
end

-- A saved hero can hold a step number of an older item path. Find its place on
-- the current path from the items that it holds. Held items later on the path go
-- into cp_ai_shop_skip, so the hero does not buy them again. Returns true if the
-- hero moved to a new path.
function plan.resync(hero)
    local guide = plan.guide(hero)
    if not guide then return end
    local vars, signature = hero.variables, plan.signature(guide)
    if vars.cp_ai_guide_path == signature then return end
    vars.cp_ai_guide_path = signature
    if (vars.cp_ai_shop_step or 0) == 0 then return end
    local by_id, slots, saved, best = shop.catalog.by_id, shop.inventory(hero), decisions(hero), nil
    local held = {}
    for i = 1, shop.capacity do
        if slots[i] and by_id[slots[i]] then held[#held + 1] = slots[i] end
    end
    -- Recipes first, so that they claim their own components.
    local function price(id) return by_id[id].purchase_gold or by_id[id].recipe.total_gold end
    table.sort(held, function(a, b)
        if price(a) ~= price(b) then return price(a) > price(b) end
        return a < b
    end)
    for _, path in ipairs(paths(guide.items)) do
        local entry = { path = path, matched = {}, direct = 0, agreed = 0, last = 0 }
        -- The components of a held recipe only stand for the steps before it, never
        -- for a later separate purchase.
        local function use(id, step)
            entry.matched[step] = true
            entry.last = math.max(entry.last, step)
            for _, ingredient in ipairs(by_id[id].recipe and by_id[id].recipe.ingredients or {}) do
                local left = ingredient.count
                for i = step - 1, 1, -1 do
                    if left > 0 and path.items[i] == ingredient.id and not entry.matched[i] then
                        left = left - 1
                        use(ingredient.id, i)
                    end
                end
            end
        end
        for _, id in ipairs(held) do
            for i, listed in ipairs(path.items) do
                if listed == id and not entry.matched[i] then
                    entry.direct = entry.direct + 1
                    use(id, i)
                    break
                end
            end
        end
        for _, node in ipairs(path.nodes) do
            if saved[node.node] == node.branch then entry.agreed = entry.agreed + 1 end
        end
        -- The held items choose the branches. The saved branches break a tie.
        if not best or entry.direct > best.direct
            or entry.direct == best.direct and entry.agreed > best.agreed then best = entry end
    end
    -- The first step that the hero still needs. A missing component before the last
    -- held item was sold, unless a missing recipe still uses it.
    local items, step = best.path.items, #best.path.items
    for i, id in ipairs(items) do
        local needed = not best.matched[i]
        if needed and i < best.last and not by_id[id].recipe then
            needed = false
            for later = i + 1, #items do
                if not best.matched[later] then
                    for _, ingredient in ipairs(by_id[items[later]].recipe and by_id[items[later]].recipe.ingredients or {}) do
                        needed = needed or ingredient.id == id
                    end
                end
            end
        end
        if needed then step = i - 1; break end
    end
    local skip, choices = {}, {}
    for i = step + 1, #items do
        if best.matched[i] then skip[#skip + 1] = i end
    end
    for _, node in ipairs(best.path.nodes) do
        if node.at < math.max(step, best.last) then choices[#choices + 1] = node.node .. "=" .. node.branch .. ";" end
    end
    log(string.format("side %d %s guide path changed: step %d to %d", hero.side, hero.type, vars.cp_ai_shop_step, step))
    vars.cp_ai_shop_step, vars.cp_ai_choices = step, table.concat(choices)
    vars.cp_ai_shop_skip = skip[1] and table.concat(skip, ",") or nil
    return true
end

-- The step of the next purchase after a step, by default the last one done.
local function next_step(hero, after)
    local step, skip = (after or hero.variables.cp_ai_shop_step or 0) + 1, {}
    for index in tostring(hero.variables.cp_ai_shop_skip or ""):gmatch("%d+") do skip[tonumber(index)] = true end
    while skip[step] do step = step + 1 end
    return step
end

-- The item list with the stored if decisions. The list stops at the first
-- undecided if node. With decide (synced only), an undecided node that holds
-- the next purchase is decided from the current features and stored, so each
-- decision uses the game state at the time the hero reaches it.
function plan.items(hero, decide)
    local guide = plan.guide(hero)
    if not guide then return {} end
    local map, list, features, wanted = decisions(hero), {}, nil, next_step(hero)
    local function walk(steps)
        for _, step in ipairs(steps) do
            if type(step) == "string" then
                list[#list + 1] = step
            else
                local branch = map[step.node]
                if not branch then
                    if not decide or #list >= wanted then return false end
                    features = features or plan.features(hero.side)
                    branch = ai_state.test(guides.conditions, step.cond, features) and "yes" or "no"
                    map[step.node] = branch
                    hero.variables.cp_ai_choices = (hero.variables.cp_ai_choices or "") .. step.node .. "=" .. branch .. ";"
                    log(string.format("side %d %s step %d %s=%s: %s", hero.side, hero.type, step.node, step.cond,
                        branch == "yes" and "true" or "false", ai_state.describe(features)))
                end
                if walk(step[branch]) == false then return false end
            end
        end
    end
    walk(guide.items)
    return list
end

-- The next item on the list, or nil when the list is done or waits for a decision.
function plan.next_item(hero, decide)
    return plan.items(hero, decide)[next_step(hero)]
end

-- The slot to sell to make room for item_id: the cheapest held item that is not
-- one of its direct ingredients, not on the rest of the list or a component of a
-- recipe there, and not a finished item of the list. Without one, the hero skips the component and buys the recipe
-- later with credit for what it holds.
local function spare_slot(hero, item_id, list, step)
    local item, keep = shop.catalog.by_id[item_id], {}
    for _, ingredient in ipairs(item.recipe and item.recipe.ingredients or {}) do keep[ingredient.id] = true end
    local slots, best, best_price, held_ids = shop.inventory(hero), nil, nil, {}
    for i = 1, shop.capacity do
        if slots[i] then held_ids[slots[i]] = true end
    end
    for i, listed in ipairs(list) do
        local recipe = shop.catalog.by_id[listed].recipe
        if i > step or recipe then keep[listed] = true end
        if i > step and recipe and not held_ids[listed] then
            for _, ingredient in ipairs(recipe.ingredients) do keep[ingredient.id] = true end
        end
    end
    for i = 1, shop.capacity do
        local held = slots[i] and shop.catalog.by_id[slots[i]]
        if held and not keep[held.id] then
            local price = held.purchase_gold or held.recipe.total_gold
            if not best_price or price < best_price then best, best_price = i, price end
        end
    end
    return best, slots[best]
end

-- Gold for the next purchase that shop() would make, after credit for held
-- ingredients and a sale that frees a slot.
function plan.next_price(hero)
    local list, step = plan.items(hero), next_step(hero)
    while list[step] do
        local quote, reason = shop.quote(hero, list[step])
        if not quote then return end
        if reason ~= "inventory_full" then return quote.net_price end
        local slot, sold = spare_slot(hero, list[step], list, step)
        if slot then return math.max(0, quote.net_price - shop.sale_value(shop.catalog.by_id[sold])) end
        step = next_step(hero, step)
    end
end

-- Sell the spare item for item_id. Returns true if sold.
local function make_room(hero, item_id, list, step)
    local slot, sold = spare_slot(hero, item_id, list, step)
    if not slot then return false end
    local ok = shop.sell(hero.id, slot, sold)
    if ok then log(string.format("side %d %s sold %s for %s", hero.side, hero.type, sold, item_id)) end
    return ok
end

-- Buy list items in order while the hero stands at its fountain. Sell an
-- off-list item when no slot is free. Stop at the first item that the side
-- cannot afford.
function plan.shop(side)
    if not plan.active(side) then return end
    local hero = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
    if not hero or not hero.variables.cp_hero or not plan.choose_guide(side, hero) then return end
    local bought = false
    while true do
        local list = plan.items(hero, true)
        local step = next_step(hero)
        local id = list[step]
        if not id then break end
        local ok, reason = shop.apply(hero.id, id)
        if not ok and reason == "inventory_full" and make_room(hero, id, list, step) then
            ok, reason = shop.apply(hero.id, id)
        end
        if ok then bought = true end
        if not ok and reason ~= "inventory_full" and reason ~= "unknown_item" then break end
        hero.variables.cp_ai_shop_step = step
    end
    if bought then shop_effects.refresh(hero) end
end

-- Choose the earliest unbought pick in the guide's skill order. Fall back to the first option.
function plan.upgrade_index(unit, options)
    local guide = plan.active(unit.side) and (plan.guide(unit) or plan.choose_guide(unit.side, unit))
    if not guide then return 1 end
    local counts = {}
    for _, branch in ipairs(guide.skills) do
        counts[branch] = (counts[branch] or 0) + 1
        for i, option in ipairs(options) do
            if option.id == branch and option.rank == counts[branch] then return i end
        end
    end
    return 1
end

return plan
