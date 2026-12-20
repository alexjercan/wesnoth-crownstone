local root = "~add-ons/wesnoth-crownstone/"
local units, actions, t = wesnoth.units, wesnoth.wml_actions, wml.tag
local shop = wesnoth.dofile(root .. "lua/shop.lua")
local progression = wesnoth.dofile(root .. "lua/hero_progression.lua")

function actions.cp_test_public_setup_exclusion()
    assert(rawget(_G, "cp_can_open_developer_setup") == nil and actions.cp_open_developer_setup == nil)
    assert(rawget(_G, "cp_can_grant_test_xp") == nil and actions.cp_test_grant_xp == nil)
    wesnoth.log("warning", "Public scenario excludes Developer Setup.")
end

if not actions.cp_open_developer_setup then return end
local setup = wesnoth.require(root .. "dev/lua/developer_setup.lua")
local show_dialog = gui.show_dialog
-- Pick the first available hero through the normal hotseat draft.
gui.show_dialog = function(_, _, postshow)
    postshow { heroes = { selected_index = 1 } }
    return -1
end
local shield = "cp254-wooden-shield"
local shield_index
for i, item in ipairs(shop.catalog.items) do
    if item.id == shield then shield_index = i end
end

-- Use the real menu event and synced user choices, without opening SDL dialogs.
local function menu(hero, selections, values)
    local old_menu, old_dialog, old_prompt = gui.show_narration, gui.show_dialog, gui.show_prompt
    gui.show_prompt = function(_, reason) error(tostring(reason)) end
    gui.show_narration = function(_, entries)
        assert(not setup.apply(hero.x, hero.y, hero.id, { action = "gold", amount = 999 }),
            "A local choice callback must not change synced state")
        local choice = table.remove(selections, 1)
        assert(entries[choice], "Missing menu choice")
        return choice
    end
    gui.show_dialog = function(_, preshow, postshow)
        if not values then return -2 end
        local dialog = { value1 = { focus = function() end }, value2 = {} }
        preshow(dialog)
        for i, value in ipairs(values) do dialog["value" .. i].text = value end
        postshow(dialog)
        return -1
    end
    assert(unit_test.fire_wml_menu_item("cp_open_developer_setup", hero.x, hero.y))
    gui.show_narration, gui.show_dialog, gui.show_prompt = old_menu, old_dialog, old_prompt
end

function actions.cp_test_developer_setup()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if side ~= 1 and side ~= 2 then return end
    local hero = assert(units.find_on_map { side = side, canrecruit = true }[1])
    local player = wesnoth.sides[side]
    local gold = player.gold
    if turn == 1 then
        assert(not cp_can_open_developer_setup(hero.x, hero.y), "Setup visible during draft")
        assert(not setup.apply(hero.x, hero.y, hero.id, { action = "gold", amount = 999 }))
        actions.end_turn {}
        return
    end
    gui.show_dialog = show_dialog
    local rival = assert(units.find_on_map { side = 3 - side, canrecruit = true }[1])
    assert(cp_can_open_developer_setup(hero.x, hero.y), "Setup missing on local hero")
    assert(not cp_can_open_developer_setup(rival.x, rival.y), "Setup shown on enemy hero")

    local hx, hy = hero.x, hero.y
    local rx, ry = rival.x, rival.y
    local function apply(choice) return setup.apply(hx, hy, hero.id, choice) end
    assert(not setup.apply(hx, hy, "stale", { action = "gold", amount = 999 }))
    assert(not setup.apply(rx, ry, rival.id, { action = "gold", amount = 999 }))
    for _, choice in ipairs {
        { action = "unknown" }, { action = "gold", amount = -1 }, { action = "gold", amount = 2.5 },
        { action = "gold", amount = "5" }, { action = "gold", amount = math.huge },
        { action = "equip", slot = 1, item_id = "wooden-shield" },
        { action = "equip", slot = 2, item_id = "nonexistent" },
        { action = "equip", slot = 4, item_id = shield }, { action = "clear", slot = 0 },
        { action = "clear", slot = 1.5 }, { action = "xp", amount = 1001 },
        { action = "duel", hero_hp = 0, rival_hp = 1 },
        { action = "duel", hero_hp = 1, rival_hp = rival.max_hitpoints + 1 },
    } do
        assert(not apply(choice), "Accepted invalid " .. choice.action)
    end
    assert(player.gold == gold and shop.inventory(hero)[1] == nil and hero.x == hx and rival.x == rx)

    menu(hero, { 1 }) -- Cancel the numeric dialog.
    assert(player.gold == gold)
    menu(hero, { 1 }, { tostring(100 + side) })
    assert(player.gold == 100 + side)
    local hp, moves, attacks = hero.max_hitpoints, hero.moves, hero.attacks_left
    for slot = 1, 3 do
        menu(hero, { 2, slot, shield_index })
        assert(shop.inventory(hero)[slot] == shield and hero.max_hitpoints > hp)
        menu(hero, { 3, slot })
        assert(shop.inventory(hero)[slot] == nil and hero.max_hitpoints == hp)
    end
    assert(hero.moves == moves and hero.attacks_left == attacks and player.gold == 100 + side)
    menu(hero, { 2, 3, shield_index })

    local xp = hero.experience
    menu(hero, { 4 }, { "2" })
    assert(hero.experience == xp + 2)
    -- Exercise the same synced rank choice as combat XP.
    local old_dialog = gui.show_dialog
    gui.show_dialog = function(_, _, postshow)
        postshow { upgrades = { selected_index = 1 } }
        return -1
    end
    assert(apply { action = "xp", amount = 10 })
    assert(progression.hero_rank(hero) == 1 and hero.experience == xp + 2)
    wesnoth.game_events.fire("menu item cp_test_grant_xp", hx, hy)
    gui.show_dialog = old_dialog
    assert(progression.hero_rank(hero) == 2 and hero.experience == 0)

    -- Move the rivals off the arena before testing an unrelated occupant.
    hero:to_map(side == 1 and 10 or 15, 7, false)
    rival:to_map(side == 1 and 15 or 10, 7, false)
    hx, hy, rx, ry = hero.x, hero.y, rival.x, rival.y
    local blocker = units.create { type = "Peasant", side = 7 }
    blocker:to_map(12, 8, false)
    assert(not cp_can_open_developer_setup(12, 8))
    assert(not setup.apply(12, 8, blocker.id, { action = "gold", amount = 999 }))
    local duel = { action = "duel", hero_hp = 24, rival_hp = 23 }
    assert(not apply(duel) and hero.x == hx and rival.x == rx)
    units.erase(12, 8)
    units.extract(rival)
    assert(not apply(duel), "Accepted a duel without a live rival")
    rival:to_map(rx, ry, false)
    -- Stage from crossed positions as well as from outside the arena.
    if side == 2 then
        hero:to_map(12, 7, false)
        rival:to_map(12, 8, false)
    end
    local id, other_id = hero.id, rival.id
    hero.attacks_left = 0
    menu(hero, { 5 }, { "24", "23" })
    hero, rival = assert(units.get(id)), assert(units.get(other_id))
    assert(hero.x == 12 and hero.y == 6 + side and hero.hitpoints == 24 and hero.attacks_left == 1)
    assert(rival.x == 12 and rival.y == 9 - side and rival.hitpoints == 23)
    assert(shop.inventory(hero)[3] == shield and progression.hero_rank(hero) == 2)

    hero:add_modification("object", { t.effect { apply_to = "attack", set_attacks = 1, set_damage = 5,
        t.set_specials { mode = "append", t.chance_to_hit { id = "cp_test_hit", value = 100 } } } })
    wesnoth.sync.invoke_command("attack", { weapon = 0, defender_weapon = 0,
        t.source { x = hero.x, y = hero.y }, t.destination { x = rival.x, y = rival.y } })
    assert(rival.hitpoints < 23 and hero.attacks_left == 0, "Staged duel did not resolve a real strike")
    wesnoth.log("warning", string.format("Developer Setup side %d passed; post-combat HP %d/%d.",
        side, hero.hitpoints, rival.hitpoints))
    if side == 2 then unit_test.succeed() else actions.end_turn {} end
end
