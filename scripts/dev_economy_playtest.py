"""Launch isolated Crownstone Pass playtest variants in a temporary local profile (todos #448, #449).

Variants:
    baseline  Control matching live Crownstone Pass (0g/turn, 4/8/16 creep kill XP, 100/0 hero bounty).
    main      Main trial: flat 4 creep kill XP across all tiers + 70/30 hero bounty split (remainder to killer).
    income1   Separate variant: +1 gold/hero turn starting Turn 2 against live baseline (no XP or bounty changes).
    utility   Isolated 3 general + 1 Utility slot playtest on baseline economy (todo #449).

All variants are staged from dev/ into a disposable TemporaryDirectory profile and never
modify public add-on data or appear in a normal Wesnoth profile.
"""

from __future__ import annotations

import argparse
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory

from dev_1v1 import ROOT, profile_options

VARIANTS = {
    "baseline": {
        "scenario_id": "Crownstone_Pass_Economy_Baseline",
        "cfg": Path("scenarios/Crownstone_Pass_Economy_Baseline.cfg"),
        "label": "Crownstone Pass (Economy Playtest: Baseline)",
    },
    "main": {
        "scenario_id": "Crownstone_Pass_Economy_Main",
        "cfg": Path("scenarios/Crownstone_Pass_Economy_Main.cfg"),
        "label": "Crownstone Pass (Economy Playtest: Main Trial)",
    },
    "income1": {
        "scenario_id": "Crownstone_Pass_Economy_Income1",
        "cfg": Path("scenarios/Crownstone_Pass_Economy_Income1.cfg"),
        "label": "Crownstone Pass (Economy Playtest: +1 Passive Income)",
    },
    "utility": {
        "scenario_id": "Crownstone_Pass_Utility_Slot",
        "cfg": Path("scenarios/Crownstone_Pass_Utility_Slot.cfg"),
        "label": "Crownstone Pass (Playtest: 3 + Utility Slot)",
    },
}

FORMAT_ACTIVE_SIDES = {
    "1v1": (1, 2),
    "2v2": (1, 2, 3, 4),
    "3v3": (1, 2, 3, 4, 5, 6),
}


def _replace_once(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    count = text.count(old)
    assert count == 1, f"Expected 1 occurrence in {path.name}, found {count}:\n{old}"
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


def _wire_main_trial_hooks(addon: Path) -> None:
    """Wire isolated economy_playtest.lua hooks into the temporary profile's lua copy.

    All hooks are gated on wml.variables.cp_economy_playtest_variant == "main",
    leaving baseline, income1, and public Crownstone_Pass untouched.
    """
    hero_combat = addon / "lua/hero_combat.lua"
    _replace_once(
        hero_combat,
        'local support = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_rework_support.lua")\n',
        'local support = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_rework_support.lua")\n'
        'local economy_playtest = wesnoth.require("~add-ons/wesnoth-crownstone/dev/lua/economy_playtest.lua")\n',
    )
    _replace_once(
        hero_combat,
        "        local amount = opponent and opponent.hitpoints <= 0 and progression.kill_xp(opponent.level) or rate * level\n",
        "        local amount = opponent and opponent.hitpoints <= 0\n"
        "            and economy_playtest.adjust_native_kill_xp(unit, opponent, progression.kill_xp)\n"
        "            or rate * level\n",
    )
    _replace_once(
        hero_combat,
        "            local amount = progression.kill_xp(unit.level)\n",
        "            local amount = economy_playtest.kill_xp(unit, progression.kill_xp)\n",
    )

    gameplay = addon / "lua/gameplay.lua"
    _replace_once(
        gameplay,
        'local announce_kill = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/kill_chat.lua")\n',
        'local announce_kill = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/kill_chat.lua")\n'
        'local economy_playtest = wesnoth.require("~add-ons/wesnoth-crownstone/dev/lua/economy_playtest.lua")\n',
    )
    _replace_once(
        gameplay,
        "    local killer = ctx.x2 and ctx.y2 and wesnoth.units.get(ctx.x2, ctx.y2)\n"
        "    local streak = scoreboard.death(victim, killer)\n"
        "    if killer and killer.variables.cp_hero and army_for(killer.side) ~= army_for(victim.side) then\n"
        "        local moves_before_kill = killer.moves\n"
        "        local momentum, used_momentum = hero_combat.momentum(killer, victim)\n"
        "        hero_combat.shop_kill(killer, victim, used_momentum)\n"
        "        hero_combat.cap_frozen_moves(killer)\n"
        "        shop_control.cap_pin_moves(killer, moves_before_kill)\n"
        "        local bounty = victim.variables.cp_hero and (20 + 2 * progression.hero_rank(victim)) or structure_gold[victim.type]\n"
        "        if victim.variables.cp_lane then bounty = creep_gold[victim.level] end\n"
        "        local caption, color\n"
        "        if bounty then\n"
        "            local player = wesnoth.sides[killer.side]\n"
        "            player.gold = player.gold + bounty\n"
        "            scoreboard.earn_gold(killer.side, bounty)\n"
        '            caption, color = string.format(tostring(_ "+%d gold"), bounty), "255,220,80"\n'
        "        end\n"
        "        if momentum then\n"
        "            local viewer, full = wesnoth.interface.get_viewing_side()\n"
        "            if full or visible_to(killer, viewer) then\n"
        '                local name = momentum == 5 and _ "Unbroken Charge" or _ "Momentum"\n'
        '                local label = stringx.vformat(_ "$skill: $moves MP, 1 attack", { skill = name, moves = killer.moves })\n'
        '                caption = caption and (tostring(label) .. "\\n" .. caption) or label\n'
        '                color = "135,215,255"\n'
        "            end\n"
        "        end\n"
        "        if caption then\n"
        "            actions.floating_text { x = killer.x, y = killer.y, text = caption, color = color }\n"
        "        end\n"
        "    end\n",
        "    local killer = ctx.x2 and ctx.y2 and wesnoth.units.get(ctx.x2, ctx.y2)\n"
        "    local assist_sides = economy_playtest.eligible_assists(victim, killer)\n"
        "    local streak = scoreboard.death(victim, killer)\n"
        "    if killer and killer.variables.cp_hero and army_for(killer.side) ~= army_for(victim.side) then\n"
        "        local moves_before_kill = killer.moves\n"
        "        local momentum, used_momentum = hero_combat.momentum(killer, victim)\n"
        "        hero_combat.shop_kill(killer, victim, used_momentum)\n"
        "        hero_combat.cap_frozen_moves(killer)\n"
        "        shop_control.cap_pin_moves(killer, moves_before_kill)\n"
        "        local bounty = victim.variables.cp_hero and (20 + 2 * progression.hero_rank(victim)) or structure_gold[victim.type]\n"
        "        if victim.variables.cp_lane then bounty = creep_gold[victim.level] end\n"
        "        local caption, color\n"
        "        local viewer, full = wesnoth.interface.get_viewing_side()\n"
        "        if bounty then\n"
        "            local killer_gold = bounty\n"
        "            if assist_sides then\n"
        "                killer_gold = economy_playtest.payout_hero_bounty(\n"
        "                    killer, victim, bounty, assist_sides, scoreboard, visible_to\n"
        "                )\n"
        "            else\n"
        "                local player = wesnoth.sides[killer.side]\n"
        "                player.gold = player.gold + bounty\n"
        "                scoreboard.earn_gold(killer.side, bounty)\n"
        "            end\n"
        "            if not economy_playtest.is_main()\n"
        "                or economy_playtest.can_show_feedback(killer, visible_to, viewer, full) then\n"
        '                caption, color = string.format(tostring(_ "+%d gold"), killer_gold), "255,220,80"\n'
        "            end\n"
        "        end\n"
        "        if momentum then\n"
        "            if full or visible_to(killer, viewer) then\n"
        '                local name = momentum == 5 and _ "Unbroken Charge" or _ "Momentum"\n'
        '                local label = stringx.vformat(_ "$skill: $moves MP, 1 attack", { skill = name, moves = killer.moves })\n'
        '                caption = caption and (tostring(label) .. "\\n" .. caption) or label\n'
        '                color = "135,215,255"\n'
        "            end\n"
        "        end\n"
        "        if caption then\n"
        "            actions.floating_text { x = killer.x, y = killer.y, text = caption, color = color }\n"
        "        end\n"
        "    end\n",
    )


def _wire_utility_slot_hooks(addon: Path) -> None:
    """Wire isolated utility_slot_playtest.lua hooks into the temporary profile's copies.

    All hooks are gated on wml.variables.cp_utility_slot_playtest == true,
    leaving baseline, main, income1, and public Crownstone_Pass untouched.
    """
    shop_catalog = addon / "lua/shop_catalog.lua"
    _replace_once(
        shop_catalog,
        "return { items = items, by_id = by_id }\n",
        'local utility_playtest = wesnoth.require("~add-ons/wesnoth-crownstone/dev/lua/utility_slot_playtest.lua")\n'
        "return utility_playtest.tag_catalog({ items = items, by_id = by_id })\n",
    )

    shop = addon / "lua/shop.lua"
    _replace_once(
        shop,
        "local CAPACITY = 3\n"
        "local FOUNTAIN_RADIUS = 2 -- Match the Fountain Shop menu in gameplay.lua.\n"
        "local shop = { catalog = catalog, capacity = CAPACITY }\n",
        'local utility_playtest = wesnoth.require("~add-ons/wesnoth-crownstone/dev/lua/utility_slot_playtest.lua")\n'
        "local function capacity()\n"
        "    return utility_playtest.capacity()\n"
        "end\n"
        "local FOUNTAIN_RADIUS = 2 -- Match the Fountain Shop menu in gameplay.lua.\n"
        "local shop = setmetatable({ catalog = catalog }, {\n"
        "    __index = function(_, key)\n"
        '        if key == "capacity" then return capacity() end\n'
        "    end,\n"
        "})\n",
    )
    _replace_once(
        shop,
        '    for i = 1, CAPACITY do slots[i] = stored["slot" .. i] end\n',
        '    for i = 1, capacity() do slots[i] = stored["slot" .. i] end\n',
    )
    _replace_once(
        shop,
        '    for i = 1, CAPACITY do stored["slot" .. i] = slots[i] end\n',
        '    for i = 1, capacity() do stored["slot" .. i] = slots[i] end\n',
    )
    _replace_once(
        shop,
        "local function plan(item, slots, gold)\n"
        "    local needed = {}\n",
        "local function plan(item, slots, gold)\n"
        "    if utility_playtest.is_enabled() then\n"
        "        return utility_playtest.plan(item, slots, gold, catalog, full_price)\n"
        "    end\n"
        "    local needed = {}\n",
    )
    _replace_once(
        shop,
        "    local result, consumed, first_empty, credit = {}, {}, nil, 0\n"
        "    for i = 1, CAPACITY do\n",
        "    local result, consumed, first_empty, credit = {}, {}, nil, 0\n"
        "    for i = 1, 3 do\n",
    )
    _replace_once(
        shop,
        "    for i = 1, CAPACITY do\n"
        "        local item = shop.item(slots[i])\n"
        "        if item then sale_values[i], slot_items[i] = sale_value(item), item end\n"
        "    end\n"
        "    for i, item in ipairs(catalog.items) do\n"
        "        local offer, result, reason = plan(item, slots, gold)\n"
        "        offer.available, offer.reason = result ~= nil, reason\n"
        "        offers[i] = offer\n"
        "    end\n"
        "    return { slots = slots, gold = gold, offers = offers, sale_values = sale_values, slot_items = slot_items }\n",
        "    local cap = capacity()\n"
        "    for i = 1, cap do\n"
        "        local item = shop.item(slots[i])\n"
        "        if item then sale_values[i], slot_items[i] = sale_value(item), item end\n"
        "    end\n"
        "    for i, item in ipairs(catalog.items) do\n"
        "        local offer, result, reason = plan(item, slots, gold)\n"
        "        offer.available, offer.reason = result ~= nil, reason\n"
        "        offers[i] = offer\n"
        "    end\n"
        "    return {\n"
        "        slots = slots, gold = gold, offers = offers, sale_values = sale_values,\n"
        "        slot_items = slot_items, capacity = cap, utility_slot_enabled = utility_playtest.is_enabled(),\n"
        "    }\n",
    )
    _replace_once(
        shop,
        "    if type(slot) ~= \"number\" or slot < 1 or slot > CAPACITY or slot % 1 ~= 0 then\n",
        "    if type(slot) ~= \"number\" or slot < 1 or slot > capacity() or slot % 1 ~= 0 then\n",
    )

    shop_effects = addon / "lua/shop_effects.lua"
    _replace_once(
        shop_effects,
        'local shop = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop.lua")\n',
        'local shop = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/shop.lua")\n'
        'local utility_playtest = wesnoth.require("~add-ons/wesnoth-crownstone/dev/lua/utility_slot_playtest.lua")\n',
    )
    _replace_once(
        shop_effects,
        "local function equipment_overlay(unit)\n"
        "    local slots = shop.inventory(unit)\n"
        '    local parts = { "misc/blank-hex.png" }\n'
        "    for slot = 1, shop.capacity do\n"
        "        local item = shop.item(slots[slot])\n"
        "        if item then\n"
        "            -- Stack filled slots along the right edge, clear of the unit bars.\n"
        "            local y = 19 + 12 * (#parts - 1)\n"
        '            parts[#parts + 1] = string.format("~BLIT(%s~SCALE(10,10),60,%d)", item.image, y)\n'
        "        end\n"
        "    end\n"
        "    if #parts > 1 then return table.concat(parts) end\n"
        "end\n",
        "local function equipment_overlay(unit)\n"
        "    local slots = shop.inventory(unit)\n"
        "    local equipped = {}\n"
        "    for slot = 1, shop.capacity do\n"
        "        local item = shop.item(slots[slot])\n"
        "        if item then equipped[#equipped + 1] = item end\n"
        "    end\n"
        "    if #equipped == 0 then return end\n"
        '    local parts = { "misc/blank-hex.png" }\n'
        "    for i, item in ipairs(equipped) do\n"
        "        -- Stack filled slots along the right edge, clear of the unit bars.\n"
        "        local y = utility_playtest.overlay_y(i, #equipped)\n"
        '        parts[#parts + 1] = string.format("~BLIT(%s~SCALE(10,10),60,%d)", item.image, y)\n'
        "    end\n"
        "    return table.concat(parts)\n"
        "end\n",
    )

    shop_ui = addon / "lua/shop_ui.lua"
    _replace_once(
        shop_ui,
        'local dialog_path = "~add-ons/wesnoth-crownstone/gui/fountain_shop.cfg"\n',
        'local dialog_path = "~add-ons/wesnoth-crownstone/gui/fountain_shop.cfg"\n'
        'local utility_dialog_path = "~add-ons/wesnoth-crownstone/dev/gui/fountain_shop_utility.cfg"\n'
        'local utility_playtest = wesnoth.require("~add-ons/wesnoth-crownstone/dev/lua/utility_slot_playtest.lua")\n',
    )
    _replace_once(
        shop_ui,
        "local reasons = {\n"
        '    insufficient_gold = _ "Not enough gold",\n'
        '    inventory_full = _ "Inventory full",\n'
        "}\n",
        "local reasons = {\n"
        '    insufficient_gold = _ "Not enough gold",\n'
        '    inventory_full = _ "Inventory full",\n'
        '    general_slots_full = _ "General slots full (Utility slot only)",\n'
        '    duplicate_item = _ "Already owned (does not stack)",\n'
        '    invalid_destination = _ "Cannot equip in Utility slot",\n'
        "}\n",
    )
    _replace_once(
        shop_ui,
        "local function details(offer, items, owned)\n"
        "    local item = offer.item\n"
        "    local lines = effect_lines(item.effect_text)\n"
        "    if not item.stack_duplicates then\n"
        '        lines[#lines + 1] = tint(_ "Bonuses from duplicate copies do not stack.", color.muted)\n'
        "    end\n"
        "    if item.recipe or offer.credit > 0 then\n"
        '        lines[#lines + 1] = ""\n'
        '        lines[#lines + 1] = tint(vformat(_ "Full price: $price", { price = gold(offer.full_price) }), color.muted)\n'
        '        lines[#lines + 1] = tint(vformat(_ "Ingredient credit: $price", { price = gold(offer.credit) }), color.mint)\n'
        "    end\n"
        "    if #offer.consumed > 0 then\n"
        "        lines[#lines + 1] = '<b>' .. escape(_ \"Ingredients to consume:\") .. '</b>'\n"
        "        for i = 1, #offer.consumed do\n"
        "            local entry = offer.consumed[i]\n"
        '            lines[#lines + 1] = escape(vformat(_ "Slot $slot: $item", {\n'
        "                slot = entry.slot, item = items[entry.id].name,\n"
        "            }))\n"
        "        end\n"
        "    end\n",
        "local function details(offer, items, owned, utility_mode)\n"
        "    local item = offer.item\n"
        "    local lines = effect_lines(item.effect_text)\n"
        "    if not item.stack_duplicates then\n"
        '        lines[#lines + 1] = tint(_ "Bonuses from duplicate copies do not stack.", color.muted)\n'
        "    end\n"
        "    if utility_mode and offer.destination then\n"
        '        local dest = utility_playtest.slot_label(offer.destination)\n'
        '        local shade = offer.destination == utility_playtest.UTILITY_SLOT and color.Utility or color.muted\n'
        '        lines[#lines + 1] = tint(vformat(_ "Destination: $slot", { slot = dest }), shade)\n'
        "    end\n"
        "    if item.recipe or offer.credit > 0 then\n"
        '        lines[#lines + 1] = ""\n'
        '        lines[#lines + 1] = tint(vformat(_ "Full price: $price", { price = gold(offer.full_price) }), color.muted)\n'
        '        lines[#lines + 1] = tint(vformat(_ "Ingredient credit: $price", { price = gold(offer.credit) }), color.mint)\n'
        "    end\n"
        "    if #offer.consumed > 0 then\n"
        "        lines[#lines + 1] = '<b>' .. escape(_ \"Ingredients to consume:\") .. '</b>'\n"
        "        for i = 1, #offer.consumed do\n"
        "            local entry = offer.consumed[i]\n"
        "            if utility_mode then\n"
        '                lines[#lines + 1] = escape(vformat(_ "$slot: $item", {\n'
        "                    slot = utility_playtest.slot_label(entry.slot), item = items[entry.id].name,\n"
        "                }))\n"
        "            else\n"
        '                lines[#lines + 1] = escape(vformat(_ "Slot $slot: $item", {\n'
        "                    slot = entry.slot, item = items[entry.id].name,\n"
        "                }))\n"
        "            end\n"
        "        end\n"
        "    end\n",
    )
    _replace_once(
        shop_ui,
        "    local cfg = wml.get_child(wml.load(dialog_path), \"resolution\")\n"
        "    local items, owned = {}, {}\n"
        "    for _, offer in ipairs(view.offers) do items[offer.item.id] = offer.item end\n"
        "\n"
        "    local selected\n"
        "    local function preshow(dialog)\n"
        "        dialog.gold.label = tint(gold(view.gold), color.gold)\n"
        "        for i = 1, 3 do\n"
        "            local id = view.slots[i]\n"
        "            local item = view.slot_items[i]\n"
        "            if item then\n"
        "                owned[id] = (owned[id] or 0) + 1\n"
        "            end\n"
        '            local prefix = "slot_" .. i\n'
        '            dialog[prefix .. "_icon"].label = (item and item.image or "misc/blank-hex.png") .. "~SCALE(36,36)"\n'
        '            dialog[prefix .. "_name"].label = item and item.name or (id and _ "Unknown item" or _ "Empty")\n'
        "            local payout = view.sale_values[i]\n"
        '            local sell = dialog[prefix .. "_sell"]\n'
        '            sell.label = payout and vformat(_ "Sell: $price", { price = gold(payout) }) or _ "Sell"\n'
        "            sell.enabled = payout ~= nil\n"
        '            sell.visible = payout and "visible" or "hidden"\n'
        "        end\n",
        "    local utility_mode = view.utility_slot_enabled == true\n"
        "    local cap = utility_mode and 4 or 3\n"
        '    local cfg = wml.get_child(wml.load(utility_mode and utility_dialog_path or dialog_path), "resolution")\n'
        "    local items, owned = {}, {}\n"
        "    for _, offer in ipairs(view.offers) do items[offer.item.id] = offer.item end\n"
        "\n"
        "    local selected\n"
        "    local function preshow(dialog)\n"
        "        dialog.gold.label = tint(gold(view.gold), color.gold)\n"
        "        local icon_size = utility_mode and 28 or 36\n"
        "        local utility_tip = _ \"Utility slot only. Accepts eligible utility items; not general inventory.\"\n"
        "        for i = 1, cap do\n"
        "            local id = view.slots[i]\n"
        "            local item = view.slot_items[i]\n"
        "            if item then\n"
        "                owned[id] = (owned[id] or 0) + 1\n"
        "            end\n"
        '            local prefix = "slot_" .. i\n'
        "            if utility_mode then\n"
        "                local title = dialog[prefix .. \"_title\"]\n"
        "                if i == 4 then\n"
        "                    title.label = '<span size=\"small\" color=\"' .. color.Utility .. '\" weight=\"bold\">' .. escape(_ \"Utility Slot\") .. '</span>'\n"
        "                    title.tooltip = utility_tip\n"
        "                    dialog[prefix .. \"_icon\"].tooltip = utility_tip\n"
        "                    dialog[prefix .. \"_name\"].tooltip = utility_tip\n"
        "                else\n"
        "                    title.label = '<span size=\"small\" color=\"' .. color.muted .. '\">' .. escape(vformat(_ \"General $slot\", { slot = i })) .. '</span>'\n"
        "                end\n"
        "            end\n"
        '            dialog[prefix .. "_icon"].label = (item and item.image or "misc/blank-hex.png") .. string.format("~SCALE(%d,%d)", icon_size, icon_size)\n'
        "            if utility_mode then\n"
        "                dialog[prefix .. \"_name\"].label = item and escape(item.name)\n"
        "                    or (id and escape(_ \"Unknown item\") or (i == 4 and tint(_ \"Utility only\", color.muted) or tint(_ \"Empty\", color.muted)))\n"
        "            else\n"
        '                dialog[prefix .. "_name"].label = item and item.name or (id and _ "Unknown item" or _ "Empty")\n'
        "            end\n"
        "            local payout = view.sale_values[i]\n"
        '            local sell = dialog[prefix .. "_sell"]\n'
        "            if utility_mode then\n"
        '                sell.label = payout and string.format(tostring(_ "Sell: %dg"), payout) or _ "Sell"\n'
        "            else\n"
        '                sell.label = payout and vformat(_ "Sell: $price", { price = gold(payout) }) or _ "Sell"\n'
        "            end\n"
        "            sell.enabled = payout ~= nil\n"
        '            sell.visible = payout and "visible" or "hidden"\n'
        "        end\n",
    )
    _replace_once(
        shop_ui,
        "            dialog.preview_name.label = '<span size=\"large\" weight=\"bold\">' .. escape(item.name) .. '</span>\\n'\n"
        "                .. tint(category_names[item.category], color[item.category])\n"
        "            dialog.preview_cost.label = price(offer, view.gold)\n"
        "            dialog.availability.label = offer.available and \"\"\n"
        "                or tint(reasons[offer.reason] or _ \"Unavailable\", color.blocked)\n"
        "            dialog.details.label = details(offer, items, owned)\n",
        "            local slot_badge = \"\"\n"
        "            if utility_mode then\n"
        "                slot_badge = '  ' .. (item.utility_slot\n"
        "                    and tint(_ \"[Utility slot eligible]\", color.Utility)\n"
        "                    or tint(_ \"[General slots only]\", color.muted))\n"
        "            end\n"
        "            dialog.preview_name.label = '<span size=\"large\" weight=\"bold\">' .. escape(item.name) .. '</span>\\n'\n"
        "                .. tint(category_names[item.category], color[item.category]) .. slot_badge\n"
        "            dialog.preview_cost.label = price(offer, view.gold)\n"
        "            dialog.availability.label = offer.available and \"\"\n"
        "                or tint(reasons[offer.reason] or _ \"Unavailable\", color.blocked)\n"
        "            dialog.details.label = details(offer, items, owned, utility_mode)\n",
    )
    _replace_once(
        shop_ui,
        "    if slot >= 1 and slot <= 3 and view.sale_values[slot] then\n",
        "    if slot >= 1 and slot <= cap and view.sale_values[slot] then\n",
    )

    inspect_unit = addon / "lua/inspect_unit.lua"
    _replace_once(
        inspect_unit,
        'local progression = wesnoth.require(root .. "hero_progression.lua")\n',
        'local progression = wesnoth.require(root .. "hero_progression.lua")\n'
        'local utility_playtest = wesnoth.require("~add-ons/wesnoth-crownstone/dev/lua/utility_slot_playtest.lua")\n',
    )
    _replace_once(
        inspect_unit,
        "local function inventory(unit, shop)\n"
        "    local slots, cells = shop.inventory(unit), {}\n"
        "    for i = 1, shop.capacity do\n"
        "        local item = shop.item(slots[i])\n"
        '        local description = item and item.effect_text:gsub(" pp", "%%") or nil\n'
        '        local tip = description or _ "Empty slot"\n'
        '        if item and not item.stack_duplicates then tip = tip .. "\\n" .. tostring(_ "Bonuses from duplicate copies do not stack.") end\n'
        '        cells[i] = card(item and item.image or "misc/blank-hex.png", item and bold(item.name) or tint("--", "#999999"),\n'
        '            description, tip, "inventory_slot", 28, 99)\n'
        "    end\n"
        '    return card_section(_ "Inventory", cells)\n'
        "end\n",
        "local function inventory(unit, shop)\n"
        "    local slots, cells = shop.inventory(unit), {}\n"
        "    local utility_mode = utility_playtest.is_enabled()\n"
        "    for i = 1, shop.capacity do\n"
        "        local item = shop.item(slots[i])\n"
        '        local description = item and item.effect_text:gsub(" pp", "%%") or nil\n'
        "        local tip = description or (utility_mode and i == 4\n"
        '            and _ "Empty Utility slot (utility items only; not general inventory)."\n'
        '            or _ "Empty slot")\n'
        '        if item and not item.stack_duplicates then tip = tip .. "\\n" .. tostring(_ "Bonuses from duplicate copies do not stack.") end\n'
        "        if utility_mode and item and i == 4 then\n"
        '            tip = tip .. "\\n" .. tostring(_ "Equipped in Utility slot (not general inventory).")\n'
        "        end\n"
        "        local title\n"
        "        if utility_mode then\n"
        "            local tag = i == 4\n"
        "                and ('<span size=\"small\" color=\"#9ce7c9\" weight=\"bold\">' .. escape(_ \"Utility Slot\") .. '</span>\\n')\n"
        "                or ('<span size=\"small\" color=\"#aab9b5\">' .. escape(vformat(_ \"General $n\", { n = i })) .. '</span>\\n')\n"
        '            title = tag .. (item and bold(item.name) or tint(i == 4 and _ "Utility only" or "--", "#999999"))\n'
        "        else\n"
        '            title = item and bold(item.name) or tint("--", "#999999")\n'
        "        end\n"
        '        cells[i] = card(item and item.image or "misc/blank-hex.png", title,\n'
        '            description, tip, "inventory_slot", utility_mode and 20 or 28, utility_mode and 80 or 99)\n'
        "    end\n"
        '    return card_section(utility_mode and _ "Inventory (3 General + Utility)" or _ "Inventory", cells)\n'
        "end\n",
    )

    gameplay = addon / "lua/gameplay.lua"
    _replace_once(
        gameplay,
        'local economy_playtest = wesnoth.require("~add-ons/wesnoth-crownstone/dev/lua/economy_playtest.lua")\n',
        'local economy_playtest = wesnoth.require("~add-ons/wesnoth-crownstone/dev/lua/economy_playtest.lua")\n'
        'local utility_playtest = wesnoth.require("~add-ons/wesnoth-crownstone/dev/lua/utility_slot_playtest.lua")\n',
    )
    _replace_once(
        gameplay,
        '            local tooltip = item.name .. "\\n" .. item.effect_text:gsub(" pp", "%%")\n'
        "            if not item.stack_duplicates then\n"
        '                tooltip = tooltip .. "\\n" .. _ "Bonuses from duplicate copies do not stack."\n'
        "            end\n",
        '            local prefix = utility_playtest.is_utility_slot(slot) and tostring(_ "[Utility slot] ") or ""\n'
        '            local tooltip = prefix .. item.name .. "\\n" .. item.effect_text:gsub(" pp", "%%")\n'
        "            if not item.stack_duplicates then\n"
        '                tooltip = tooltip .. "\\n" .. _ "Bonuses from duplicate copies do not stack."\n'
        "            end\n"
        "            if utility_playtest.is_utility_slot(slot) then\n"
        '                tooltip = tooltip .. "\\n" .. tostring(_ "Equipped in Utility slot (not general inventory).")\n'
        "            end\n",
    )

    theme = addon / "gui/equipment_theme.cfg"
    _replace_once(
        theme,
        "            [report_clock]\n"
        "                id=cp-equipment\n"
        "                ref=unit-traits\n"
        '                rect="=,+0,+72,+12"\n',
        "            [report_clock]\n"
        "                id=cp-equipment\n"
        "                ref=unit-traits\n"
        '                rect="=,+0,+96,+12"\n',
    )


def stage_economy_playtest(profile: Path) -> Path:
    """Stage an isolated Wesnoth profile with all isolated Pass playtest variants."""
    addon = profile / "userdata/data/add-ons/wesnoth-crownstone"
    (addon / "scenarios").mkdir(parents=True)
    for name in ("_main.cfg", "eras", "images", "maps", "units", "dev"):
        (addon / name).symlink_to(ROOT / name)
    for scenario in (ROOT / "scenarios").glob("*.cfg"):
        (addon / "scenarios" / scenario.name).symlink_to(scenario)
    for info in VARIANTS.values():
        cfg = info["cfg"]
        (addon / cfg).write_bytes((ROOT / "dev" / cfg).read_bytes())
    shutil.copytree(ROOT / "gui", addon / "gui")
    shutil.copytree(ROOT / "lua", addon / "lua")
    _wire_main_trial_hooks(addon)
    _wire_utility_slot_hooks(addon)
    return addon


def parse_ai_sides(raw: str | None) -> set[int]:
    if not raw:
        return set()
    sides: set[int] = set()
    for part in raw.split(","):
        part = part.strip()
        if not part:
            continue
        side = int(part)
        if side < 1 or side > 6:
            raise argparse.ArgumentTypeError(f"AI side must be in 1..6, got {side}")
        sides.add(side)
    return sides


def build_launch_command(
    profile: Path,
    variant: str,
    match_format: str,
    ai_sides: set[int],
    lobby: bool = False,
) -> list[str]:
    cmd = ["wesnoth", *profile_options(profile)]
    if lobby:
        return cmd
    scenario_id = VARIANTS[variant]["scenario_id"]
    active = set(FORMAT_ACTIVE_SIDES[match_format])
    unknown_ai = ai_sides - active
    if unknown_ai:
        raise ValueError(
            f"--ai-sides {sorted(unknown_ai)} are inactive in --format {match_format} "
            f"(active sides: {sorted(active)})"
        )
    cmd.extend(["--multiplayer", "--scenario", scenario_id, "--era", "Crownstone_Pass_Era"])
    for side in range(1, 7):
        if side not in active:
            controller = "null"
        elif side in ai_sides:
            controller = "ai"
        else:
            controller = "human"
        cmd.extend(["--controller", f"{side}:{controller}"])
    return cmd


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--variant",
        choices=tuple(VARIANTS.keys()),
        default="main",
        help="playtest variant to launch (default: main)",
    )
    parser.add_argument(
        "--format",
        dest="match_format",
        choices=tuple(FORMAT_ACTIVE_SIDES.keys()),
        default="1v1",
        help="active hero slots: 1v1 (sides 1-2), 2v2 (1-4), or 3v3 (1-6) (default: 1v1)",
    )
    parser.add_argument(
        "--ai-sides",
        default="",
        help="comma-separated active hero sides to set to AI (e.g. 2 or 2,4,6)",
    )
    parser.add_argument(
        "--lobby",
        action="store_true",
        help="open Wesnoth main menu in the isolated profile to pick variants and slots in the UI",
    )
    parser.add_argument(
        "--print-command",
        action="store_true",
        help="print the Wesnoth launch command and exit without starting the GUI",
    )
    args = parser.parse_args()
    ai_sides = parse_ai_sides(args.ai_sides)

    with TemporaryDirectory(prefix="crownstone-econ-playtest-") as temp_dir:
        profile = Path(temp_dir)
        stage_economy_playtest(profile)
        cmd = build_launch_command(profile, args.variant, args.match_format, ai_sides, lobby=args.lobby)
        if args.print_command:
            print(" ".join(cmd))
            return 0
        print(f"Launching {VARIANTS[args.variant]['label']} ({args.match_format}) in isolated profile...")
        return subprocess.call(cmd)


if __name__ == "__main__":
    raise SystemExit(main())
