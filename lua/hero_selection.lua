--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local dialog_cfg = "~add-ons/wesnoth_moba/gui/hero_selection.cfg"
local upgrade_dialog = wesnoth.dofile("~add-ons/wesnoth_moba/lua/hero_upgrade_dialog.lua")
local damage_types = {
    blade = _ "Blade", pierce = _ "Pierce", impact = _ "Impact",
    fire = _ "Fire", cold = _ "Cold", arcane = _ "Arcane",
}
local ranges = { melee = _ "Melee", ranged = _ "Ranged" }
local roles = { Tank = _ "Tank", Support = _ "Support", ADC = _ "Attack Damage (ADC)" }

return function(available, side, catalog)
    local choice = wesnoth.sync.evaluate_single(_ "Hero Selection", function()
        local cfg = wml.get_child(wml.load(dialog_cfg), "resolution")
        local index
        local function preshow(dialog)
            local color = wesnoth.sides[side].color
            local function sprite(id)
                local entry = catalog[id]
                local image = entry.sprites and entry.sprites[0] or wesnoth.unit_types[id].image
                return image .. "~RC(magenta>" .. color .. ")"
            end
            for _, id in ipairs(available) do
                local hero_type = wesnoth.unit_types[id]
                local row = dialog.heroes:add_item()
                row.sprite.label = sprite(id) .. "~SCALE(48,48)"
                row.hero_name.label = hero_type.name
            end
            local function update_preview()
                local id = available[dialog.heroes.selected_index]
                local entry = catalog[id]
                local hero_type = wesnoth.unit_types[id]
                local attack = hero_type.attacks[1]
                local lance = id == "CP_Hero_Rider" and entry.sprites[0]
                local bow = id == "CP_Hero_Archer" and entry.sprites[0]
                dialog.preview.label = sprite(id) .. "~XBRZ(2)"
                dialog.hero_title.label = hero_type.name
                dialog.hero_role.label = roles[entry.role] or entry.role
                dialog.unit_info.label = entry.sprites[0] and _ "Upgrade Branches" or _ "Unit Description"
                dialog.vitals.label = stringx.vformat(_ "<b>$hp HP</b>     <b>$moves moves</b>", {
                    hp = hero_type.max_hitpoints, moves = hero_type.max_moves,
                })
                dialog.weapon_icon.label = lance and "attacks/lance.png" or attack.icon
                dialog.weapon.label = stringx.vformat(_ "$weapon: $damage x $strikes", {
                    weapon = lance and _ "lance" or attack.description, damage = lance and 11 or (bow and 8 or attack.damage),
                    strikes = attack.number,
                })
                dialog.weapon_type.label = stringx.vformat(_ "$range | $type", {
                    range = ranges[attack.range], type = damage_types[lance and "pierce" or attack.type],
                })
            end
            dialog.heroes.on_modified = update_preview
            function dialog.unit_info.on_button_click()
                local id = available[dialog.heroes.selected_index]
                local entry = catalog[id]
                if entry.sprites[0] then
                    upgrade_dialog.preview(id, entry.branches)
                else
                    gui.show_help("unit_" .. id)
                end
            end
            dialog.heroes.selected_index = index or 1
            update_preview()
        end
        local result
        repeat
            result = gui.show_dialog(cfg, preshow, function(dialog) index = dialog.heroes.selected_index end)
        until result == -1
        return { index = index }
    end, side)
    return assert(available[choice.index], "Invalid hero selection")
end
