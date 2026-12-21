-- Private GUI fixture. The CP_Equipment theme drives the production reports.
local units, sides, map = wesnoth.units, wesnoth.sides, wesnoth.map
local interface = wesnoth.interface
local root = "~add-ons/wesnoth-crownstone/lua/"
local progression = wesnoth.require(root .. "hero_progression.lua")
local auras = wesnoth.require(root .. "combat_auras.lua")
local overlay = wesnoth.require(root .. "aura_overlay.lua")
local tower, enemy_tower
local general, guard, frost, enemy, recipient, all
local installed, updates, writes, guards = {}, 0, 0, 0
local control = false
local last_viewer, last_full, last_tooltip, last_hp, last_legend
local matrix_source, matrix_ally, matrix_enemy, matrix_creep
local pending_guard, skips, planned_seen = false, 0, 0
local planned_destination = { x = 12, y = 10 }
local key = function(loc) return loc.x .. "," .. loc.y end

-- Pass through the real renderer and record which hexes it writes to the engine.
local add, remove = interface.add_hex_overlay, interface.remove_hex_overlay
function interface.add_hex_overlay(loc, data)
    if data.name == "cp_selected_aura_coverage" then
        local k = key(loc)
        assert(not installed[k] and type(data.visible_in_fog) == "boolean")
        installed[k] = { image = data.image, team = data.team_name, in_fog = data.visible_in_fog }
        writes = writes + 1
    end
    return add(loc, data)
end
function interface.remove_hex_overlay(loc, name)
    if name == "cp_selected_aura_coverage" then
        local k = key(loc)
        assert(installed[k])
        installed[k] = nil
        writes = writes + 1
    end
    return remove(loc, name)
end

local update = overlay.update
function overlay.update(side, full)
    updates, last_viewer, last_full = updates + 1, side, full
    -- Pixel baselines only: keep the rest of the sidebar and map unchanged.
    return update(side, full or control)
end

local function put(id, kind, side, x, y, flag)
    local unit = units.create { type = kind, id = id, side = side, random_traits = false, name = id,
        canrecruit = id == "General" or id == "Shieldbearer" or id == "Enemy General" }
    if flag then unit.variables[flag] = true end
    if flag == "cp_hero" then progression.initialize(unit, true) end
    units.to_map(unit, x, y)
    if flag then auras.attach(unit) end
    return unit
end

function wesnoth.wml_actions.cp_aura_fixture_start()
    local sidebar = interface.game_display
    local clock, guard_report, hp = sidebar.report_clock, sidebar.cp_aura_layout_guard, sidebar.unit_hp
    local effects = sidebar.unit_xp_effects
    function sidebar.report_clock(...)
        local before = updates
        local result = clock(...)
        if pending_guard then
            assert(before == updates, "Sorted layout called overlay update")
            pending_guard, skips = false, skips + 1
        else
            assert(before + 1 == updates, "Actual layout did not call overlay update")
        end
        last_legend = nil
        for _, tag in ipairs(result) do
            if tag[2].image:find("terrain/color-hex.png", 1, true) then last_legend = tostring(tag[2].tooltip) end
        end
        return result
    end
    -- unit_xp_effects shows the framed effect icons.
    function sidebar.unit_xp_effects(...)
        last_tooltip = nil
        local result = effects(...)
        for _, tag in ipairs(result) do
            if tostring(tag[2].image):find("attacks/blank-attack.png", 1, true) then
                last_tooltip = (last_tooltip and last_tooltip .. "\n" or "") .. tostring(tag[2].tooltip)
            end
        end
        return result
    end
    function sidebar.cp_aura_layout_guard(...)
        assert(not pending_guard, "Layout marker ran twice before report_clock")
        pending_guard, guards = true, guards + 1
        local future = units.get(planned_destination.x, planned_destination.y)
        if future and future.id == "General" then planned_seen = planned_seen + 1 end
        return guard_report(...)
    end
    function sidebar.unit_hp(...)
        local report = hp(...)
        last_hp = nil
        for element in wml.child_range(report, "element") do last_hp = tostring(element.tooltip) end
        return report
    end
    all = map.find {}
    general = put("General", "CP_Hero_General", 1, 11, 10, "cp_hero")
    guard = put("Shieldbearer", "CP_Hero_Shieldbearer", 3, 14, 10, "cp_hero")
    frost = put("Frostcaller", "CP_Hero_Frostcaller", 1, 10, 14, "cp_hero")
    enemy = put("Enemy General", "CP_Hero_General", 2, 19, 10, "cp_hero")
    general.variables.cp_upgrade_leadership = 1
    general.variables.cp_upgrade_grand_rally = 5
    guard.variables.cp_upgrade_guard_aura = 1
    frost.variables.cp_upgrade_rime_armor = 1
    frost.variables.cp_upgrade_winter_dread = 5
    enemy.variables.cp_upgrade_leadership = 4
    enemy.variables.cp_upgrade_grand_rally = 2
    recipient = put("Creep", "Spearman", 1, 14, 11, "cp_lane")
    put("Hero", "CP_Hero_Archer", 1, 16, 10, "cp_hero")
    tower = put("Structure", "CP_Outer_Tower", 1, 15, 11)
    enemy_tower = put("Enemy tower", "CP_Base_Tower", 2, 6, 10)
    put("Enemy creep", "Spearman", 2, 12, 9, "cp_lane")
    interface.scroll_to_hex(12, 10, false, true)
    std_print("AURA READY")
end

local function view_except(fog, shroud)
    sides[1].fog, sides[1].shroud = true, true
    sides.place_fog(1, all, true)
    sides.remove_fog(1, all)
    sides.remove_shroud(1, all)
    if fog then sides.place_fog(1, { fog }) end
    if shroud then sides.place_shroud(1, { shroud }) end
end

function aura_case(case, serial)
    if case == "guard" or case == "enemy" or case == "frost" or case == "recipient" or case == "general" then
        local unit = ({ guard = guard, enemy = enemy, frost = frost, recipient = recipient, general = general })[case]
        units.select(unit, false, false)
        local x, y = interface.get_selected_hex()
        assert(x == unit.x and y == unit.y, "Fixture could not select " .. case)
    elseif case == "radius-two" then
        general.variables.cp_upgrade_grand_rally = 2
    elseif case == "no-passive" then
        general.variables.cp_upgrade_leadership = 0
    elseif case == "legacy" then
        general.variables.cp_hero_rework = false
        general.variables.cp_upgrade_grand_rally = 1
    elseif case == "restore-general" then
        general.variables.cp_hero_rework = true
        general.variables.cp_upgrade_leadership = 1
        general.variables.cp_upgrade_grand_rally = 5
    elseif case == "relocate" then
        units.extract(general)
        units.to_map(general, planned_destination.x, planned_destination.y)
    elseif case == "frost-low" then
        frost.variables.cp_upgrade_winter_dread = 4
    elseif case == "clip" then
        view_except({ 14, 11 }, { 14, 9 })
        assert(sides.is_fogged(1, 14, 11) and sides.is_shrouded(1, 14, 9))
    elseif case == "fogged" then
        view_except(guard.loc)
        assert(sides.is_fogged(1, guard.x, guard.y) and not sides.is_fogged(1, 14, 11))
    elseif case == "shrouded" then
        view_except(nil, guard.loc)
        assert(sides.is_shrouded(1, guard.x, guard.y) and not sides.is_shrouded(1, 14, 11))
    elseif case == "revealed" then
        view_except()
    elseif case == "tower-allied" then
        units.select(tower, false, false)
    elseif case == "tower-fog-edge" then
        view_except({ 7, 12 })
        assert(sides.is_fogged(1, 7, 12))
    elseif case == "tower-shroud-edge" then
        view_except(nil, { 7, 12 })
        assert(sides.is_shrouded(1, 7, 12))
    elseif case == "tower-fogged" then
        view_except(enemy_tower.loc)
    elseif case == "hide-sources" or case == "show-sources" then
        general.hidden, guard.hidden = case == "hide-sources", case == "hide-sources"
        -- Only report_clock refreshes without a game change.
        interface.deselect_hex()
        units.select(recipient, false, false)
    elseif case == "hide-recipient" or case == "show-recipient" then
        recipient.hidden = case == "hide-recipient"
        interface.deselect_hex()
        units.select(recipient, false, false)
    elseif case == "hidden" then
        guard.hidden = true
    elseif case == "unhidden" then
        guard.hidden = false
    elseif case == "remove" then
        units.extract(guard)
    elseif case == "reappear" then
        units.to_map(guard, 14, 10)
    elseif case == "control" then
        control = true
    elseif case == "resume" then
        control = false
    elseif case == "light" or case == "rime" or case == "vanguard" or case == "legacy-light" or case == "legacy-frost" then
        local light = case == "light" or case == "legacy-light"
        local legacy = case == "legacy-light" or case == "legacy-frost"
        local kind = light and "Lightkeeper" or case == "vanguard" and "Vanguard" or "Frostcaller"
        for _, unit in ipairs({ matrix_source, matrix_ally, matrix_enemy, matrix_creep }) do unit:erase() end
        matrix_source = put("Matrix source", "CP_Hero_" .. kind, 1, 17, 14, "cp_hero")
        matrix_ally = put("Matrix ally", "CP_Hero_Archer", 1, 17, 15, "cp_hero")
        matrix_creep = put("Matrix creep", "Spearman", 1, 17, 13, "cp_lane")
        matrix_enemy = put("Matrix enemy", "Spearman", 2, 16, 14, "cp_lane")
        matrix_source.variables.cp_hero_rework = not legacy
        if case == "vanguard" then
            matrix_source.variables.cp_upgrade_intercept = 4
        else
            matrix_source.variables[legacy and "cp_upgrade_sanctuary"
                or light and "cp_upgrade_beacon" or "cp_upgrade_rime_armor"] = 4
            matrix_source.variables[light and "cp_upgrade_blinding_light" or "cp_upgrade_winter_dread"] = legacy and 4 or 5
        end
        units.select(matrix_source, false, false)
    elseif case == "matrix-ally" or case == "matrix-enemy" or case == "matrix-creep" then
        units.select(({ ["matrix-ally"] = matrix_ally, ["matrix-enemy"] = matrix_enemy,
            ["matrix-creep"] = matrix_creep })[case], false, false)
    elseif case == "general-fields" then
        general.variables.cp_upgrade_formation = 2
        general.variables.cp_upgrade_good_fortune = 3
        units.select(recipient, false, false)
    elseif case == "deselect" then
        interface.deselect_hex()
    else
        error(case)
    end
    wesnoth.wml_actions.redraw { clear_shroud = false }
    std_print("AURA CASE " .. case .. " " .. serial)
end

local last_writes
function aura_check(label, expected, viewer, colors, tooltip)
    assert(interface.get_viewing_side() == viewer and last_viewer == viewer and not last_full, "Wrong viewer")
    assert(updates > 0 and guards > 0, "Production theme did not call both hooks")
    local count, kinds = 0, { ["247,211,91"] = 0, ["195,150,255"] = 0, ["112,219,255"] = 0, ["150,30,255"] = 0 }
    local x, y = interface.get_selected_hex()
    for loc, entry in pairs(installed) do
        count = count + 1
        assert(loc ~= x .. "," .. y and entry.team == sides[viewer].team_name)
        local kind = entry.image:match("BLEND%((%d+,%d+,%d+),1%)")
        kinds[kind] = kinds[kind] + 1
        assert((kind == "150,30,255") == entry.in_fog, "Only a tower uses the attack color")
        assert(entry.in_fog == (label:find("tower", 1, true) == 1), "Only a tower marks fogged hexes")
        if label == "clip" then assert(loc ~= "14,11" and loc ~= "14,9") end
        if label == "moved" then
            local lx, ly = loc:match("^(%d+),(%d+)$")
            assert(map.distance_between(x, y, tonumber(lx), tonumber(ly)) <= 5)
        end
    end
    assert(count == expected, ("%s: expected %d, got %d; selected=%s,%s; planned=%d"):format(
        label, expected, count, tostring(x), tostring(y), planned_seen))
    local actual = ("%d/%d/%d"):format(kinds["247,211,91"], kinds["195,150,255"], kinds["112,219,255"])
    assert(not colors or actual == colors, label .. ": colors " .. actual)
    assert((last_legend ~= nil) == (expected > 0), "Coverage legend must follow visible marks")
    if label:find("tower", 1, true) == 1 and expected > 0 then
        assert(last_legend:find("Tower attack area", 1, true), "Wrong tower legend")
    end
    if tooltip == "absent" then
        assert(not last_tooltip, "Unexpected effect: " .. tostring(last_tooltip))
    elseif tooltip then
        for field in tooltip:gmatch("[^|]+") do
            assert(last_tooltip and last_tooltip:find(field, 1, true), "Wrong sidebar: " .. tostring(last_tooltip))
        end
    end
    assert(skips == guards and not pending_guard, "A layout marker did not skip report_clock")
    if label == "idle" or label == "planned-idle" then assert(last_writes == writes, "Unexpected engine writes") end
    if label == "sidebar" then
        assert(last_hp and last_hp:find("resistances from visible sources", 1, true), "Wrong HP tooltip")
    end
    if label == "planned" or label == "planned-original" then
        local actual = units.get(11, 10)
        assert(actual and actual.id == "General" and planned_seen > 0,
            "No future-map move observed; observations=" .. planned_seen)
        if label == "planned-original" then assert(x == 11 and y == 10) end
    elseif label == "moved" then
        assert(x == planned_destination.x and y == planned_destination.y)
    end
    last_writes = writes
    std_print(("AURA PASS %s side=%d count=%d colors=%s selected=%s,%s updates=%d guards=%d skips=%d planned=%d writes=%d"):format(
        label, viewer, count, actual, tostring(x), tostring(y), updates, guards, skips, planned_seen, writes))
end
