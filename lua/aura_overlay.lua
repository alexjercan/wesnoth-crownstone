--! #textdomain wesnoth-crownstone-pass

-- Viewer-local selected-source coverage. This never tests a hex's occupant.
local _ = wesnoth.textdomain("wesnoth-crownstone-pass")
local interface, units, sides, map = wesnoth.interface, wesnoth.units, wesnoth.sides, wesnoth.map
local root = "~add-ons/wesnoth-crownstone/lua/"
local view = wesnoth.require(root .. "aura_view.lua")
local rank = wesnoth.require(root .. "hero_traits.lua").rank
local towers = wesnoth.require(root .. "towers.lua")
local overlay = {}
local name = "cp_selected_aura_coverage"
local friendly = "terrain/color-hex.png~BLEND(247,211,91,1)~O(0.30)~NO_TOD_SHIFT()"
local hostile = "terrain/color-hex.png~BLEND(195,150,255,1)~O(0.30)~NO_TOD_SHIFT()"
local combined = "terrain/color-hex.png~BLEND(112,219,255,1)~O(0.30)~NO_TOD_SHIFT()"
-- The pale hostile purple looks grey on grass, so a tower has a stronger violet.
local attack = "terrain/color-hex.png~BLEND(150,30,255,1)~O(0.42)~NO_TOD_SHIFT()"
local installed, geometry = {}, {}
local previous_side, previous_team, geometry_key

-- Ally and enemy radii of sustained combat effects. Keep in step with
-- traits.auras and the live combat formulas. Turn-start healing is not an aura.
-- A tower attacks its enemies at the start of its army's turn.
function overlay.radii(source)
    local revised = source.variables.cp_hero_rework
    local kind = source.type
    if towers.pulses[kind] then return 0, towers.RADIUS end
    if kind == "CP_Hero_General" then
        local rally = rank(source, "grand_rally")
        if not revised then return rally == 1 and 3 or 1, 0 end
        if rank(source, "leadership") + rank(source, "formation") + rank(source, "good_fortune") > 0 then
            return math.min(5, math.max(1, rally)), 0
        end
    elseif kind == "CP_Hero_Shieldbearer" then
        return rank(source, "guard_aura") > 0 and 1 or 0, 0
    elseif kind == "CP_Hero_Vanguard" then
        return revised and rank(source, "intercept") > 0 and 1 or 0, 0
    elseif kind == "CP_Hero_Frostcaller" or kind == "CP_Hero_Lightkeeper" then
        local light = kind == "CP_Hero_Lightkeeper"
        local support = revised and (light and "beacon" or "rime_armor") or "sanctuary"
        local penalty = rank(source, light and "blinding_light" or "winter_dread")
        local enemy_radius = penalty >= 5 and 3 or not revised and penalty >= 3 and 2 or penalty > 0 and 1 or 0
        return rank(source, support) > 0 and 1 or 0, enemy_radius
    end
    return 0, 0
end

local function footprint(viewer)
    local x, y = interface.get_selected_hex()
    local source = x and units.get(x, y)
    if not source or not view.visible(source, viewer) then return {} end
    -- Every player can read a tower's range in its ability text. Enemy hero skills stay private.
    local tower = towers.pulses[source.type] ~= nil
    if not tower and sides.is_enemy(viewer, source.side) then return {} end
    local ally, enemy = overlay.radii(source)
    local radius = math.max(ally, enemy)
    if radius == 0 then return {} end
    local key = table.concat({ x, y, ally, enemy, tostring(tower) }, ":")
    if geometry_key ~= key then
        geometry_key, geometry = key, {}
        for _, loc in ipairs(map.find { x = x, y = y, radius = radius }) do
            local d = map.distance_between(x, y, loc.x, loc.y)
            if d > 0 then
                local image = tower and attack or d <= ally and (d <= enemy and combined or friendly) or hostile
                geometry[loc.x .. "," .. loc.y] = { loc = loc, image = image, in_fog = tower }
            end
        end
    end
    local desired = {}
    for id, entry in pairs(geometry) do
        local x, y = entry.loc.x, entry.loc.y
        -- A tower attacks its whole area, so mark its fogged hexes too.
        if view.terrain_visible(viewer, x, y) or entry.in_fog and not sides.is_shrouded(viewer, x, y) then
            desired[id] = entry
        end
    end
    return desired, tower
end

function overlay.update(side, full)
    local viewer = side and sides[side]
    local team = viewer and viewer.team_name
    local desired, tower = {}, false
    if not full and team and team ~= "" then desired, tower = footprint(side) end
    local changed = false
    for id, entry in pairs(installed) do
        if side ~= previous_side or team ~= previous_team or not desired[id] or desired[id].image ~= entry.image
            or desired[id].in_fog ~= entry.in_fog then
            interface.remove_hex_overlay(entry.loc, name)
            installed[id], changed = nil, true
        end
    end
    for id, entry in pairs(desired) do
        if not installed[id] then
            interface.add_hex_overlay(entry.loc, { name = name, image = entry.image, team_name = team, visible_in_fog = entry.in_fog })
            installed[id], changed = entry, true
        end
    end
    previous_side, previous_team = side, team
    if changed then wesnoth.wml_actions.redraw { clear_shroud = false } end
    if not next(desired) then return nil end
    if tower then
        return wml.tag.element {
            image = "terrain/color-hex.png~BLEND(150,30,255,1)~SCALE(12,12)~NO_TOD_SHIFT()",
            tooltip = tostring(_ "Tower attack area") .. "\n"
                .. stringx.vformat(_ "Damages enemy heroes and creeps within $n hexes at the start of its army's turn.",
                    { n = towers.RADIUS }),
        }
    end
    return wml.tag.element {
        image = "terrain/color-hex.png~BLEND(247,211,91,1)~SCALE(12,12)~NO_TOD_SHIFT()",
        tooltip = tostring(_ "Selected aura coverage") .. "\n"
            .. tostring(_ "Gold: allied effects. Purple: hostile effects. Blue: both.") .. "\n"
            .. tostring(_ "Marks visible hexes in range, not affected units. Hover over a unit to check its aura modifiers."),
    }
end

return overlay
