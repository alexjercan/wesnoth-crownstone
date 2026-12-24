--! #textdomain wesnoth-crownstone-pass

-- Hero skills, item bonuses and auras that change a strike, as persistent
-- engine weapon specials and abilities.
--
-- The engine evaluates these WFL formulas for the attack forecast, the sidebar,
-- and every strike. Outside combat the formulas read live positions, so a
-- move-and-attack preview uses the attack-from hex. At pre attack, Lua stores
-- the effective aura values of both combatants (traits.auras is the reference).
-- During that combat the formulas read only that snapshot, even if a source
-- moves or dies. The attack end event clears it.
--
-- Weapon damage uses one special, because the engine adds before it multiplies:
-- flat bonuses, then Shock, Woodland Marksman, Leadership, then Lance Charge
-- with Winter Dread. auras.weapon_damage is the Lua mirror for splash damage.
-- Against towers, cp_structure_damage replaces the offense special and applies
-- max(1, cp_full / 4) before time of day and Slow. A hero deals that only to a
-- guarded tower (auras.GUARDED_FORMULA) or a tower with Opening Guard. Against
-- any other tower, cp_tower_exposed applies cp_full.
--
-- 1.18 WFL notes: use wml_vars for WML unit variables. Lambdas with two
-- arguments expose element members first, so all lambdas use named elements,
-- and outer values are bound with where. "and" does not short-circuit.
-- "not" has the lowest precedence, so always put it in parentheses.
-- Resistance formulas get no attacker or defender. Only filters see the weapons.

local tags = wml.tag
local _ = wesnoth.textdomain "wesnoth-crownstone-pass"
local traits = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_traits.lua")
local preserve = wesnoth.require("~add-ons/wesnoth-crownstone/lua/unit_state.lua")
local towers = wesnoth.require("~add-ons/wesnoth-crownstone/lua/towers.lua")
local auras = {}
local OBJECT = "cp_combat_auras"
local FIELDS = { "leadership", "fortune", "blind", "dread", "formation", "guard", "rime", "beacon", "intercept" }
local SNAPSHOT = "cp_combat_snapshot"
local ACCURACY_CAP, ACCURACY_FLOOR = 90, 20
-- The fountain cannot take damage, so it is not in this list.
auras.STRUCTURE_TYPES = "CP_Outer_Tower,CP_Inner_Tower,CP_Barracks_Gate,CP_Base_Tower,CP_Barracks,CP_Crownstone"
auras.TOWER_TYPES = "CP_Outer_Tower,CP_Inner_Tower,CP_Barracks_Gate,CP_Base_Tower"
-- Weapons deal this part of their damage to towers. Barracks and the Crownstone take full damage.
auras.STRUCTURE_DAMAGE = 0.25
-- Hero weapons deal full damage to a tower without a defender in its aura radius.
auras.GUARD_RADIUS = towers.RADIUS
-- Unit filter formula for a tower: a hero or lane creep allied to it is on the
-- map within GUARD_RADIUS. Fallen heroes are off the map. Structures and camp
-- creeps do not count.
auras.GUARDED_FORMULA = string.format("(size(filter(filter(map(locations_in_radius(cp_tl, %d), 'cp_l', "
    .. "unit_at(cp_l)), 'cp_u', cp_u != null()), 'cp_d', (cp_d.wml_vars.cp_hero or (cp_d.wml_vars.cp_lane "
    .. "and (not cp_d.wml_vars.cp_camp))) and (not enemy_of(cp_ts, cp_d.side_number)))) > 0 "
    .. "where cp_tl = loc, cp_ts = side_number)", auras.GUARD_RADIUS)
auras.OBJECT, auras.FIELDS = OBJECT, FIELDS
-- The first tower of each lane has this ability until the turn OPENING_END.
-- Hero weapons deal it STRUCTURE_DAMAGE, guarded or not.
auras.OPENING_END = 8
local OPENING = "cp_opening_guard"

local function var(source, name)
    return string.format("if(%s.wml_vars.%s, %s.wml_vars.%s, 0)", source, name, source, name)
end

local function rank(source, id)
    return var(source, "cp_upgrade_" .. id)
end

-- Hero aura sources within Grand Rally's largest radius.
local function sources(who)
    return string.format("filter(filter(map(locations_in_radius(%s.loc, 5), 'cp_l', unit_at(cp_l)), 'cp_u', "
        .. "cp_u != null()), 'cp_s', distance_between(%s.loc, cp_s.loc) > 0 and (cp_s.type = 'CP_Hero_General' "
        .. "or cp_s.type = 'CP_Hero_Shieldbearer' or cp_s.type = 'CP_Hero_Frostcaller' "
        .. "or cp_s.type = 'CP_Hero_Lightkeeper' or cp_s.type = 'CP_Hero_Vanguard'))", who, who)
end

local SKILLS = {
    leadership = { "General", "leadership" }, fortune = { "General", "good_fortune" },
    formation = { "General", "formation" }, guard = { "Shieldbearer", "guard_aura" },
    rime = { "Frostcaller", "rime_armor" }, beacon = { "Lightkeeper", "beacon" },
    intercept = { "Vanguard", "intercept" }, dread = { "Frostcaller", "winter_dread" },
    blind = { "Lightkeeper", "blinding_light" },
}

-- Live value of one field. Mirrors traits.auras(); `list` names the bound sources().
local function live(who, list, field)
    local hero, skill = table.unpack(SKILLS[field])
    local r = rank("cp_s", skill)
    local rally = rank("cp_s", "grand_rally")
    local radius, value, hostile = "1", "5 * " .. r, false
    if hero == "General" then
        radius = "min(5, 1 + " .. rally .. ")"
        value = string.format("(5 * %s * if(%s >= 5, 5, 4)) / 4", r, rally)
    elseif field == "intercept" then
        value = "10 * " .. r
    elseif field == "dread" or field == "blind" then
        radius, hostile = tostring(traits.SUPPRESSION_RADIUS), true
        value = string.format("if(%s >= 5, 30, 5 * %s)", r, r)
    end
    local enemy = string.format("enemy_of(%s.side_number, cp_s.side_number)", who)
    local condition = string.format("cp_s.type = 'CP_Hero_%s' and distance_between(%s.loc, cp_s.loc) <= %s and %s",
        hero, who, radius, hostile and enemy or "(not " .. enemy .. ")")
    return string.format("max([0] + map(filter(%s, 'cp_s', %s), 'cp_s', %s))", list, condition, value)
end

-- Snapshot value during combat, else the live value. Structures have no auras.
local function field(who, list, name)
    return string.format("if(%s.wml_vars.%s, %s.wml_vars.cp_snap_%s, %s.wml_vars.cp_hero or %s.wml_vars.cp_lane, %s, 0)",
        who, SNAPSHOT, who, name, who, who, live(who, list, name))
end

-- Bind the unit (and optionally its opponent), then their nearby sources.
-- Where-variables see only the outer scope, so the source lists need a second level.
local function bind(expr, opponent)
    local outer, inner = "cp_me = self", "cp_me_src = " .. sources("cp_me")
    if opponent then
        outer = outer .. ", cp_opp = " .. opponent
        inner = inner .. ", cp_opp_src = if(cp_opp, " .. sources("cp_opp") .. ", [])"
    end
    return string.format("(((%s) where %s) where %s)", expr, inner, outer)
end

-- Evaluate { name, value } stages in order, then the result.
local function staged(stages, result)
    for i = #stages, 1, -1 do
        result = string.format("((%s) where %s = %s)", result, stages[i][1], stages[i][2])
    end
    return result
end

-- A positive percentage adds at least 1.
local function percent(value, amount)
    return string.format("(%s + if(cp_n > 0, max(1, (%s * cp_n) / 100), 0) where cp_n = %s)", value, value, amount)
end

function auras.damage_formula(unit_type, role, forest, tower)
    local offense = role == "offense"
    local flat = "base_value + if(cp_opp.wml_vars.cp_lane, " .. var("cp_me", "cp_creep_damage") .. ", 0)"
    if unit_type == "CP_Hero_Archer" and offense then
        flat = flat .. " + " .. rank("cp_me", "steady_aim") .. " * " .. var("cp_me", "cp_steady_hits")
    end
    local stages, value = { { "cp_va", flat } }, "cp_va"
    local function add(amount)
        local name = "cp_v" .. string.char(97 + #stages) -- WFL names cannot contain digits.
        stages[#stages + 1] = { name, percent(value, amount) }
        value = name
    end
    if unit_type == "CP_Hero_Shieldbearer" then add("5 * " .. rank("cp_me", "shock")) end
    if forest and offense then add("5 * " .. rank("cp_me", "woodland_marksman")) end
    add(field("cp_me", "cp_me_src", "leadership"))
    local charge = rank(offense and "cp_me" or "cp_opp", "lance_charge")
    stages[#stages + 1] = { "cp_full", string.format("max(1, (%s * (4 + %s) * (100 - %s)) / 400)",
        value, charge, field("cp_me", "cp_me_src", "dread")) }
    local result = tower and "max(1, cp_full / 4)" or "cp_full"
    if not tower and offense and unit_type:match("^CP_Hero_") then
        -- hero_combat.lua stores the exact weapon damage that leaves the ally's
        -- share, plus one. Before combat, use the closest whole percentage.
        result = "if(cp_me.wml_vars.cp_intercept_base, cp_me.wml_vars.cp_intercept_base - 1, "
            .. "cp_opp.wml_vars.cp_hero, (cp_full - if(cp_i > 0, max(1, (cp_full * cp_i) / 100), 0) where cp_i = "
            .. field("cp_opp", "cp_opp_src", "intercept") .. "), cp_full)"
    end
    -- A weapon list without an opponent must not reveal hidden aura sources.
    return bind("if(cp_opp, " .. staged(stages, "(" .. result .. ") - base_value") .. ", 0)",
        offense and "defender" or "attacker")
end

local function guiding_bonus()
    return "if(cp_opp.wml_vars.cp_guiding_side, if(cp_me.wml_vars.cp_hero "
        .. "and cp_me.id != cp_opp.wml_vars.cp_guiding_source "
        .. "and (not enemy_of(cp_me.side_number, cp_opp.wml_vars.cp_guiding_side)), "
        .. "cp_opp.wml_vars.cp_guiding_bonus, 0), 0)"
end

-- Aimed Shot, then the other bonuses up to the cap, then Blinding Light down
-- to the floor. Neither limit moves a hit chance that is already beyond it.
function auras.accuracy_formula(unit_type, role)
    local offense = role == "offense"
    local bonus = field("cp_me", "cp_me_src", "fortune") .. " + " .. guiding_bonus()
    if unit_type == "CP_Hero_Javelineer" then bonus = bonus .. " + 5 * " .. rank("cp_me", "pinpoint_throw") end
    local aimed = "base_value"
    if offense and unit_type == "CP_Hero_Archer" then
        aimed = string.format("max(base_value, min(%d, base_value + 10 * %s))", ACCURACY_CAP, rank("cp_me", "aimed_shot"))
    end
    return bind("if(cp_opp, " .. staged({
        { "cp_a", aimed },
        { "cp_b", string.format("max(cp_a, min(%d, cp_a + %s))", ACCURACY_CAP, bonus) },
        { "cp_c", string.format("min(cp_b, max(%d, cp_b - %s))", ACCURACY_FLOOR, field("cp_me", "cp_me_src", "blind")) },
    }, "cp_c - base_value") .. ", 0)", offense and "defender" or "attacker")
end

-- One field for the unit that owns the ability. Tests compare it with traits.auras().
function auras.value_formula(name)
    return bind(field("cp_me", "cp_me_src", name))
end

local HEAT = var("cp_me", "cp_searing_heat")

local function resistances()
    local function sum(...)
        local parts = {}
        for i, name in ipairs { ... } do parts[i] = field("cp_me", "cp_me_src", name) end
        return table.concat(parts, " + ")
    end
    local list = {
        tags.resistance { id = "cp_rework_physical", affect_self = true, apply_to = "blade,pierce,impact",
            add = bind(sum("formation", "guard", "rime")), max_value = 100 },
        tags.resistance { id = "cp_rework_magical", affect_self = true, apply_to = "arcane,fire,cold",
            add = bind(sum("formation", "beacon") .. " - " .. HEAT), max_value = 100 },
    }
    return list
end

function auras.object(unit_type)
    local specials = { mode = "append" }
    local hero = unit_type:match("^CP_Hero_") ~= nil
    local not_tower = tags.filter_opponent { tags["not"] { type = auras.TOWER_TYPES } }
    local is_tower = tags.filter_opponent { type = auras.TOWER_TYPES }
    local guarded = tags.filter_opponent { type = auras.TOWER_TYPES, formula = auras.GUARDED_FORMULA,
        tags["or"] { ability = OPENING } }
    local exposed = tags.filter_opponent { type = auras.TOWER_TYPES, tags["not"] { formula = auras.GUARDED_FORMULA },
        tags["not"] { ability = OPENING } }
    for _, role in ipairs { "offense", "defense" } do
        local function add_damage(id, tower, opponent)
            opponent = opponent or (tower and is_tower or (role == "offense" and not_tower or nil))
            if role == "offense" and unit_type == "CP_Hero_Archer" then
                for _, forest in ipairs { true, false } do
                    local location = tags.filter_location { terrain = traits.woodcraft_terrain }
                    specials[#specials + 1] = tags.damage { id = id, active_on = role,
                        add = auras.damage_formula(unit_type, role, forest, tower),
                        tags.filter_self { forest and location or tags["not"] { location } },
                        opponent }
                end
            else
                specials[#specials + 1] = tags.damage { id = id, active_on = role,
                    add = auras.damage_formula(unit_type, role, false, tower),
                    opponent }
            end
        end
        add_damage("cp_aura_damage_" .. role, false)
        -- No names, so the specials stay hidden. Creeps deal the quarter to every
        -- tower. Heroes deal it only to a guarded tower or one with Opening Guard.
        if role == "offense" and hero then
            add_damage("cp_structure_damage", true, guarded)
            add_damage("cp_tower_exposed", false, exposed)
        elseif role == "offense" then
            add_damage("cp_structure_damage", true)
        end
        specials[#specials + 1] = tags.chance_to_hit { id = "cp_aura_accuracy_" .. role, active_on = role,
            add = auras.accuracy_formula(unit_type, role) }
    end
    return { id = OBJECT,
        tags.effect { apply_to = "attack", tags.set_specials(specials) },
        tags.effect { apply_to = "new_ability", tags.abilities(resistances()) },
    }
end

function auras.has_object(unit)
    for object in wml.child_range(wml.get_child(unit.__cfg, "modifications") or {}, "object") do
        if object.id == OBJECT then return true end
    end
    return false
end

-- Call before the unit is on the map, or keep its runtime state yourself.
function auras.attach(unit)
    if not auras.has_object(unit) then unit:add_modification("object", auras.object(unit.type)) end
end

function auras.add_opening_guard(tower)
    tower:add_modification("object", { id = OPENING, tags.effect { apply_to = "new_ability", tags.abilities {
        tags.dummy { id = OPENING, name = _ "Opening Guard",
            description = _ "Takes 25% damage per strike from heroes through turn 7, even with no defender nearby. Does not stack with Siege Guard. At least 1 damage per strike." },
    } } })
end

function auras.has_opening_guard(unit)
    return unit:matches { ability = OPENING }
end

function auras.end_opening_guard()
    for _, tower in ipairs(wesnoth.units.find_on_map { ability = OPENING }) do
        preserve(tower, function() tower:remove_modifications({ id = OPENING }, "object") end)
    end
end

function auras.snapshot(unit, values)
    for _, name in ipairs(FIELDS) do unit.variables["cp_snap_" .. name] = values[name] or 0 end
    unit.variables[SNAPSHOT] = 1
end

function auras.clear_snapshot(unit)
    unit.variables.cp_intercept_base = nil
    if unit.variables[SNAPSHOT] == nil then return end
    unit.variables[SNAPSHOT] = nil
    for _, name in ipairs(FIELDS) do unit.variables["cp_snap_" .. name] = nil end
end

local function boosted(value, amount)
    return amount > 0 and value + math.max(1, value * amount // 100) or value
end

-- Lua mirror of damage_formula during combat, without Intercept. `creep` selects
-- the profile with creep-only bonuses, whatever the real opponent is.
function auras.weapon_damage(unit, opponent, base, initiating, creep)
    local vars = unit.variables
    local value = base + (creep and vars.cp_creep_damage or 0)
    if unit.type == "CP_Hero_Archer" and initiating then
        value = value + traits.rank(unit, "steady_aim") * (vars.cp_steady_hits or 0)
    end
    value = boosted(value, 5 * traits.rank(unit, "shock"))
    if initiating and unit:matches { tags.filter_location { terrain = traits.woodcraft_terrain } } then
        value = boosted(value, 5 * traits.rank(unit, "woodland_marksman"))
    end
    value = boosted(value, vars.cp_snap_leadership or 0)
    local rider = initiating and unit or opponent
    local charge = rider and traits.rank(rider, "lance_charge") or 0
    return math.max(1, value * (4 + charge) * (100 - (vars.cp_snap_dread or 0)) // 400)
end

return auras
