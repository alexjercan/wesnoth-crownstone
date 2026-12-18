--! #textdomain wesnoth-crownstone-pass

local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local dialog_cfg = "~add-ons/wesnoth_moba/gui/hero_selection.cfg"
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
            local function sprite(hero_type)
                return hero_type.image .. "~RC(magenta>" .. color .. ")"
            end
            for _, id in ipairs(available) do
                local hero_type = wesnoth.unit_types[id]
                local row = dialog.heroes:add_item()
                row.sprite.label = sprite(hero_type) .. "~SCALE(48,48)"
                row.hero_name.label = hero_type.name
            end
            local function selected()
                return wesnoth.unit_types[available[dialog.heroes.selected_index]]
            end
            local function update_preview()
                local hero_type = selected()
                local attack = hero_type.attacks[1]
                dialog.preview.label = sprite(hero_type) .. "~XBRZ(2)"
                dialog.hero_title.label = hero_type.name
                dialog.hero_role.label = roles[catalog[available[dialog.heroes.selected_index]].role]
                dialog.vitals.label = stringx.vformat(_ "<b>$hp HP</b>     <b>$moves moves</b>", {
                    hp = hero_type.max_hitpoints, moves = hero_type.max_moves,
                })
                dialog.weapon_icon.label = attack.icon
                dialog.weapon.label = stringx.vformat(_ "$weapon: $damage x $strikes", {
                    weapon = attack.description, damage = attack.damage, strikes = attack.number,
                })
                dialog.weapon_type.label = stringx.vformat(_ "$range | $type", {
                    range = ranges[attack.range], type = damage_types[attack.type],
                })
            end
            dialog.heroes.on_modified = update_preview
            function dialog.unit_info.on_button_click()
                gui.show_help("unit_" .. available[dialog.heroes.selected_index])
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
