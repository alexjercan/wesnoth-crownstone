-- Combat animation regression tests, run once from scenario_smoke.lua.
--
-- The animations are visual only. These checks keep the WML animation
-- variants, the Lua tables that select them and the fog rules in step.

local units, tag = wesnoth.units, wml.tag
local combat = wesnoth.require("~add-ons/wesnoth_moba/lua/hero_combat.lua")
local directions = { "n", "ne", "se", "s", "sw", "nw" }

local WEAPONS = {
    Vanguard = "spear", Archer = "bow", Pyromancer = "fireball", Shieldbearer = "mace", Duelist = "saber",
    Rider = "saber", Javelineer = "javelin", General = "sword", Frostcaller = "frost", Lightkeeper = "lightbeam",
}

local function type_cfg(id)
    local unit_type = wesnoth.unit_types[id]
    assert(unit_type, "Missing unit type " .. id)
    return unit_type.__cfg
end

-- Attack animations whose [filter_attack] matches the given keys.
local function attack_anims(cfg, key, value)
    local found = {}
    for anim in wml.child_range(cfg, "attack_anim") do
        local filter = wml.get_child(anim, "filter_attack")
        if filter and filter[key] == value then found[#found + 1] = anim end
    end
    return found
end

local function custom_anims(cfg, flag)
    local found = {}
    for anim in wml.child_range(cfg, "animation") do
        if anim.apply_to == flag then found[#found + 1] = anim end
    end
    return found
end

local function check_attack_animations()
    for name, weapon in pairs(WEAPONS) do
        local id = "CP_Hero_" .. name
        local probe = units.create { type = id, random_traits = false }
        assert(probe.attacks[1].name == weapon, "Weapon name changed for " .. name)
        assert(attack_anims(type_cfg(id), "name", weapon)[1], "No attack animation for the " .. name .. " " .. weapon)
    end
    for _, kind in ipairs { "SW", "NE" } do
        for level = 0, 2 do
            local cfg = type_cfg(string.format("CP_%s_Ranged_%d", kind, level))
            local anim = attack_anims(cfg, "range", "ranged")[1]
            assert(anim and wml.get_child(anim, "missile_frame"), "A ranged creep has no arrow")
        end
    end
    -- Mages need a projectile. Every ranged hero has a missile frame.
    for _, name in ipairs { "Archer", "Pyromancer", "Javelineer", "Frostcaller", "Lightkeeper" } do
        local missile = false
        for _, anim in ipairs(attack_anims(type_cfg("CP_Hero_" .. name), "name", WEAPONS[name])) do
            if wml.get_child(anim, "missile_frame") then missile = true end
            for branch in wml.child_range(anim, "if") do
                if wml.get_child(branch, "missile_frame") then missile = true end
            end
        end
        assert(missile, "No projectile for the " .. name)
    end
    assert(custom_anims(type_cfg("CP_Hero_Vanguard"), "cp_cleave_arc")[6], "The cleave arc needs all six facings")
    assert(custom_anims(type_cfg("CP_Hero_Javelineer"), "cp_fan_release")[1], "No Javelin Fan release")
end

-- Each upgrade mix selects exactly one bow animation for the current sprite.
local function check_bow_styles()
    local base = wesnoth.unit_types.CP_Hero_Archer
    local function check(variation, sprite)
        local archer = units.create { type = base.id, variation = variation, random_traits = false }
        archer.variables.cp_hero_rework = variation and true or nil
        local cfg = (variation and base.variations[variation] or base).__cfg
        for _, mix in ipairs { { 0, 0 }, { 2, 0 }, { 0, 1 }, { 4, 5 } } do
            archer.variables.cp_upgrade_aimed_shot = mix[1] > 0 and mix[1] or nil
            archer.variables.cp_upgrade_chain_arrow = mix[2] > 0 and mix[2] or nil
            local matched = 0
            for _, anim in ipairs(attack_anims(cfg, "name", "bow")) do
                if archer:matches(assert(wml.get_child(anim, "filter"))) then
                    matched = matched + 1
                    if sprite then
                        local frame = assert(wml.get_child(anim, "frame"), "Expected an elven bow frame")
                        assert(frame.image:find("units/elves-wood/" .. sprite .. "-bow.png", 1, true))
                    end
                end
            end
            assert(matched == 1, string.format("Bow style mismatch for Aimed Shot %d and Chain Arrow %d", mix[1], mix[2]))
        end
    end
    check()
    for rank, sprite in pairs { [0] = "archer", [10] = "marksman", [20] = "sharpshooter" } do
        check("cp_rework_" .. rank, sprite)
    end
end

local function check_fireball_frames()
    local base = wesnoth.unit_types.CP_Hero_Pyromancer
    local function check(variation, sprite, cast)
        local unit = units.create { type = base.id, variation = variation, random_traits = false }
        unit.variables.cp_hero_rework = variation and true or nil
        local cfg = (variation and base.variations[variation] or base).__cfg
        local matched = 0
        for _, anim in ipairs(attack_anims(cfg, "name", "fireball")) do
            if unit:matches(assert(wml.get_child(anim, "filter"))) then
                matched = matched + 1
                local frames = wml.child_array(anim, "frame")
                local path = "units/human-magi/"
                assert(cfg.image == path .. sprite .. ".png")
                assert(frames[1].image == cfg.image .. ":50" and frames[4].image == cfg.image .. ":75")
                assert(frames[2].image == path .. cast .. "1.png:100")
                assert(frames[3].image == path .. cast .. "[2,1].png:[150,75]" and frames[3].sound == "fire.wav")
                local hit = assert(wml.get_child(anim, "if"))
                local missile = assert(wml.get_child(hit, "missile_frame"))
                assert(tonumber(anim.start_time) == -575 and tonumber(anim.missile_start_time) == -350
                    and missile.directional_x == "11~0" and missile.y == "-20~0",
                    "Fireball timing or projectile offset changed")
            end
        end
        assert(matched == 1, "Expected one fireball animation for " .. (variation or "legacy"))
    end
    check(nil, "red-mage", "red-mage-attack-magic-")
    check("cp_rework_0", "mage", "mage-attack-magic")
    check("cp_rework_10", "red-mage", "red-mage-attack-magic-")
    check("cp_rework_20", "arch-mage", "arch-mage-attack-magic-")
end

-- Hex centers at zoom 1. Columns with an even 1-based x sit half a hex lower.
local function pixel(x, y)
    return 54 * x, 72 * y + (x % 2 == 0 and 36 or 0)
end

local function check_flights()
    local center = { x = 16, y = 24 }
    local seen = {}
    for value, path in ipairs(combat.FLIGHTS) do
        local hex = { x = center.x, y = center.y }
        for _, dir in ipairs(path) do
            local next_hex = wesnoth.map.get_direction(hex.x, hex.y, dir)
            hex = { x = next_hex.x, y = next_hex.y }
        end
        local key = hex.x .. "," .. hex.y
        assert(not seen[key], "Two flight values share an origin")
        seen[key] = true
        assert(combat.flight_value(center, hex) == value, "Flight lookup does not match its table")
        local dx, dy = combat.flight_offset(value)
        local ox, oy = pixel(hex.x, hex.y)
        local cx, cy = pixel(center.x, center.y)
        assert(ox - cx == dx and oy - cy == dy, "Flight " .. value .. " does not start at its origin")
    end
    local count = 0
    for _ in pairs(seen) do count = count + 1 end
    assert(count == 18, "The flights must cover every hex within two steps")
    assert(not combat.flight_value(center, { x = center.x, y = center.y - 3 }), "A flight reached three hexes")

    local function check_variants(cfg, flag, total, flight_ms)
        local values = {}
        for _, anim in ipairs(custom_anims(cfg, flag)) do
            local value = tonumber(anim.value)
            local missile = wml.get_child(anim, "missile_frame")
            local dx, dy = combat.flight_offset(value)
            assert(missile.x == dx .. "~0" and missile.y == dy .. "~0", flag .. " " .. value .. " has the wrong start")
            assert(missile.auto_hflip == false and missile.auto_vflip == false, flag .. " must not flip by facing")
            if flight_ms then
                assert(anim.missile_start_time == -flight_ms and missile.duration == flight_ms,
                    flag .. " must travel for the full lead-in to impact")
            end
            values[value] = true
        end
        for value = 1, total do assert(values[value], flag .. " is missing value " .. value) end
    end
    local cfg = type_cfg("CP_Hero_Javelineer")
    check_variants(cfg, "cp_fan_flight", 18)
    check_variants(cfg, "cp_chain_hop", 6, 360)
    -- The pulse animations are shared, so creeps can show hits too.
    check_variants(type_cfg("CP_SW_Creep_0"), "cp_fan_flight", 18)
end

local function check_images()
    local function size(path, w, h)
        local width, height = filesystem.image_size(path)
        assert(width and width > 0, "Cannot load " .. path)
        if w then assert(width == w and height == h, "Wrong size for " .. path) end
    end
    for _, dir in ipairs(directions) do
        for frame = 1, 5 do size(string.format("effects/cleave-arc-%s-%d.png", dir, frame), 144, 144) end
    end
    for frame = 1, 3 do size("effects/burn-flame-" .. frame .. ".png", 72, 72) end
    for _, angle in ipairs { 27, 90, 153, 207, 333, -90 } do size("projectiles/spear-n.png~ROTATE(" .. angle .. ")") end
end

-- A hidden origin must not reach the animation. Use a hex on the edge of
-- side 2's fog: the victim is in view and the origin is fogged.
local function check_fog()
    local side = 2
    local map = wesnoth.current.map
    local victim_hex, origin_hex
    for x = 2, map.playable_width - 1 do
        for y = 2, map.playable_height - 1 do
            if not origin_hex and not wesnoth.sides.is_fogged(side, x, y) and not units.get(x, y) then
                for _, dir in ipairs(directions) do
                    local n = wesnoth.map.get_direction(x, y, dir)
                    if wesnoth.sides.is_fogged(side, n.x, n.y) and not units.get(n.x, n.y) and map:on_board(n.x, n.y) then
                        victim_hex, origin_hex = { x = x, y = y }, { x = n.x, y = n.y }
                        break
                    end
                end
            end
        end
    end
    assert(origin_hex, "No fog edge for the fog test")
    local victim = units.create { type = "CP_Hero_Archer", side = side, random_traits = false }
    units.to_map(victim, victim_hex.x, victim_hex.y)
    local thrower = units.create { type = "CP_Hero_Javelineer", side = 1, random_traits = false }
    units.to_map(thrower, origin_hex.x, origin_hex.y)
    local hidden = wesnoth.sides.is_fogged(side, origin_hex.x, origin_hex.y)
    local visible, origin = combat.visual_origin(side, victim, origin_hex)
    assert(hidden and visible and origin == nil, "A fogged origin reached the animation")
    -- Full vision, such as an observer, sees the origin.
    local _, full = combat.visual_origin(nil, victim, origin_hex)
    assert(full == origin_hex)
    -- The emitter is in view once the fog lifts.
    wesnoth.sides.remove_fog(side, { origin_hex }, true)
    visible, origin = combat.visual_origin(side, victim, origin_hex)
    assert(visible and origin == origin_hex, "A visible origin lost its flight")
    wesnoth.sides.place_fog(side, { origin_hex }, true)
    thrower:erase()
    victim:erase()
end

local function check_burn_halo()
    local unit = units.create { type = "CP_Hero_Vanguard", side = 1, random_traits = false }
    unit.halo = "halo/fire-aura.png~SCALE(62,62)"
    unit.variables.cp_burn_previous_halo = ""
    unit.variables.cp_burn_turns = 1
    combat.clear_burn(unit)
    assert(unit.halo == "" or unit.halo == nil, "The legacy burn halo did not clear")
    assert(combat.BURN_HALO:find("effects/burn%-flame%-1%.png"), "Burning must use the low flame halo")
end

return function()
    check_attack_animations()
    check_bow_styles()
    check_fireball_frames()
    check_flights()
    check_images()
    check_fog()
    check_burn_halo()
end
