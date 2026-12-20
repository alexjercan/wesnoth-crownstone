--! #textdomain wesnoth-crownstone-pass

-- Hero and creep auras as persistent engine weapon specials and abilities.
--
-- The engine evaluates these WFL formulas for the attack forecast, the sidebar,
-- and every strike. Outside combat the formulas read live positions, so a
-- move-and-attack preview uses the attack-from hex. At pre attack, Lua stores
-- the effective aura values of both combatants (traits.auras is the reference).
-- During that combat the formulas read only that snapshot, even if a source
-- moves or dies. The attack end event clears it.
--
-- 1.18 WFL notes: use wml_vars for WML unit variables. Lambdas with two
-- arguments expose element members first, so all lambdas use named elements,
-- and outer values are bound with where. "and" does not short-circuit.
-- "not" has the lowest precedence, so always put it in parentheses.

local tags = wml.tag
local forest_terrain = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_traits.lua").woodcraft_terrain
local auras = {}
local OBJECT = "cp_combat_auras"
local FIELDS = { "leadership", "resistance", "fortune", "sanctuary", "frost_ward", "blind", "dread",
    "formation", "guard", "rime", "beacon", "defense_leadership", "defense_fortune", "defense_blind", "defense_dread", "intercept" }
local SNAPSHOT = "cp_combat_snapshot"
auras.OBJECT, auras.FIELDS = OBJECT, FIELDS

local function rank(source, id)
    return string.format("if(%s.wml_vars.cp_upgrade_%s, %s.wml_vars.cp_upgrade_%s, 0)", source, id, source, id)
end

-- Hero aura sources within Grand Rally's largest radius.
local function sources(who)
    return string.format("filter(filter(map(locations_in_radius(%s.loc, 5), 'cp_l', unit_at(cp_l)), 'cp_u', "
        .. "cp_u != null()), 'cp_s', distance_between(%s.loc, cp_s.loc) > 0 and (cp_s.type = 'CP_Hero_General' "
        .. "or cp_s.type = 'CP_Hero_Shieldbearer' or cp_s.type = 'CP_Hero_Frostcaller' "
        .. "or cp_s.type = 'CP_Hero_Lightkeeper' or cp_s.type = 'CP_Hero_Vanguard'))", who, who)
end

-- Live value of one field. Mirrors traits.auras(); `list` names the bound sources().
local function live(who, list, field)
    local d = string.format("distance_between(%s.loc, cp_s.loc)", who)
    local ally = string.format("(not enemy_of(%s.side_number, cp_s.side_number))", who)
    local enemy = string.format("enemy_of(%s.side_number, cp_s.side_number)", who)
    local revised = "cp_s.wml_vars.cp_hero_rework"
    local rally = rank("cp_s", "grand_rally")
    local old_general = string.format("cp_s.type = 'CP_Hero_General' and %s <= 3 and (%s = 1 or %s = 1) and (not %s)", d, d, rally, revised)
    local new_general = string.format("cp_s.type = 'CP_Hero_General' and %s <= max(1, %s) and %s", d, rally, revised)
    local cond, value
    if field == "leadership" or field == "fortune" then
        cond = string.format("%s and ((%s) or (%s))", ally, old_general, new_general)
        value = "5 * " .. rank("cp_s", field == "leadership" and "leadership" or "good_fortune")
        if field == "leadership" then value = value .. " + if(" .. revised .. ", 0, 5)" end
    elseif field == "defense_leadership" or field == "defense_fortune" or field == "formation" then
        cond = ally .. " and " .. new_general
        local skill = ({ defense_leadership = "leadership", defense_fortune = "good_fortune", formation = "formation" })[field]
        value = "5 * " .. rank("cp_s", skill)
    elseif field == "intercept" then
        cond = string.format("%s and %s and cp_s.type = 'CP_Hero_Vanguard' and %s = 1", ally, revised, d)
        value = "5 * " .. rank("cp_s", "intercept")
    elseif field == "guard" or field == "rime" or field == "beacon" then
        local source = ({ guard = "Shieldbearer", rime = "Frostcaller", beacon = "Lightkeeper" })[field]
        local skill = ({ guard = "guard_aura", rime = "rime_armor", beacon = "beacon" })[field]
        cond = string.format("%s and %s and cp_s.type = 'CP_Hero_%s' and %s = 1", ally, revised, source, d)
        if field == "beacon" then cond = cond .. " and " .. who .. ".wml_vars.cp_hero" end
        value = "5 * " .. rank("cp_s", skill)
    elseif field == "resistance" then
        cond = string.format("%s and ((%s) or (cp_s.type = 'CP_Hero_Shieldbearer' and %s = 1 and (not %s)))", ally, old_general, d, revised)
        value = string.format("5 * if(cp_s.type = 'CP_Hero_General', %s, %s)",
            rank("cp_s", "formation"), rank("cp_s", "guard_aura"))
    elseif field == "frost_ward" or field == "sanctuary" then
        local source = field == "frost_ward" and "CP_Hero_Frostcaller" or "CP_Hero_Lightkeeper"
        cond = string.format("%s and cp_s.type = '%s' and %s = 1", ally, source, d)
        value = "5 * " .. rank("cp_s", "sanctuary")
    else
        local light = field == "blind" or field == "defense_blind"
        local source = light and "CP_Hero_Lightkeeper" or "CP_Hero_Frostcaller"
        local r = rank("cp_s", light and "blinding_light" or "winter_dread")
        cond = string.format("%s and cp_s.type = '%s' and %s <= if(%s >= 5, 3, %s >= 3 and (not %s), 2, 1)", enemy, source, d, r, r, revised)
        if field == "defense_blind" or field == "defense_dread" then cond = cond .. " and " .. revised end
        value = string.format("if(%s = 5, 30, 5 * %s)", r, r)
    end
    return string.format("max([0] + map(filter(%s, 'cp_s', %s), 'cp_s', %s))", list, cond, value)
end

-- Snapshot value during combat, else the live value. Non-mobile units have no auras.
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

-- Leadership raises and Winter Dread or Frost Ward lowers damage dealt when
-- initiating combat. Integer percentages keep the multiplier exact.
function auras.damage_formula()
    return bind(string.format("if(cp_opp, ((100 + %s) * (100 - max(%s, %s)) * (100 - %s)) / 1000000.0, 1.0)",
        field("cp_me", "cp_me_src", "leadership"), field("cp_me", "cp_me_src", "dread"),
        field("cp_opp", "cp_opp_src", "frost_ward"), field("cp_opp", "cp_opp_src", "intercept")), "defender")
end

local function guiding_bonus()
    return "if(cp_opp.wml_vars.cp_guiding_side, if(cp_me.wml_vars.cp_hero "
        .. "and cp_me.id != cp_opp.wml_vars.cp_guiding_source "
        .. "and (not enemy_of(cp_me.side_number, cp_opp.wml_vars.cp_guiding_side)), "
        .. "cp_opp.wml_vars.cp_guiding_bonus, 0), 0)"
end

-- Add the difference between the aura-adjusted and the unadjusted hit chance.
-- Aimed Shot already sets the unadjusted value on offense.
local function woodcraft_penalty(forest, revised)
    if not forest then return "0" end
    local mode = revised and "cp_opp.wml_vars.cp_hero_rework" or "(not cp_opp.wml_vars.cp_hero_rework)"
    return "if(cp_opp.type = 'CP_Hero_Archer' and " .. mode .. ", 5 * min(3, " .. rank("cp_opp", "woodcraft") .. "), 0)"
end

local function offense_accuracy(result, forest)
    local aimed = string.format("if(cp_me.type = 'CP_Hero_Archer', max(if(cp_me.wml_vars.cp_hero_rework, base_value, 50), min(90, base_value + 10 * %s)), base_value)",
        rank("cp_me", "aimed_shot"))
    local adjusted = "(if(cp_opp, " .. result .. ", 0) "
        .. "where cp_y = if(cp_p > 0, max(20, cp_x - cp_p - cp_w), cp_x - cp_w) "
        .. "where cp_x = if(cp_f > 0, max(cp_v, min(90, cp_v + cp_f)), cp_v))"
    local pinpoint = "if(cp_me.wml_vars.cp_pinpoint_ready, 5 * " .. rank("cp_me", "pinpoint_throw") .. ", 0)"
    return bind(string.format("%s where cp_v = %s, cp_w = %s, cp_f = %s + %s + %s, cp_p = max(%s, %s)",
        adjusted, aimed, woodcraft_penalty(forest, true),
        field("cp_me", "cp_me_src", "fortune"), pinpoint, guiding_bonus(), field("cp_opp", "cp_opp_src", "sanctuary"),
        field("cp_me", "cp_me_src", "blind")), "defender")
end

function auras.offense_accuracy_formula(forest)
    return offense_accuracy("cp_y - cp_v", forest)
end

-- Legacy Woodcraft is a separate weapon special. Revised Woodcraft is
-- included in cp_y so it cannot lower hit chance past Daybreak's floor.
function auras.shop_accuracy_formula(bonus, ceiling, forest)
    local legacy = woodcraft_penalty(forest, false)
    return offense_accuracy(string.format("max(0, min(%d, %d - (cp_y - %s)))", bonus, ceiling, legacy), forest)
end

function auras.defense_accuracy_formula(forest)
    return bind(string.format("if(cp_opp, if(cp_p > 0, max(20, cp_v - cp_p), cp_v) - base_value, 0) "
        .. "where cp_v = max(base_value, min(90, base_value + %s + %s)) - %s, cp_p = max(%s, %s)",
        field("cp_me", "cp_me_src", "defense_fortune"), guiding_bonus(), woodcraft_penalty(forest, true),
        field("cp_opp", "cp_opp_src", "sanctuary"), field("cp_me", "cp_me_src", "defense_blind")), "attacker")
end

local function accuracy_special(role, formula, forest)
    local location = tags.filter_location { terrain = forest_terrain }
    local filter = forest and location or tags["not"] { location }
    return tags.chance_to_hit { id = "cp_aura_accuracy_" .. role, active_on = role,
        add = formula(forest), tags.filter_opponent { filter } }
end

-- One field for the unit that owns the ability. Tests compare it with traits.auras().
function auras.value_formula(name)
    return bind(field("cp_me", "cp_me_src", name))
end

function auras.resistance_formula()
    return auras.value_formula("resistance")
end

function auras.object(unit_type, revised)
    local cap = unit_type == "CP_Hero_Shieldbearer" and not revised and 80 or 100
    return { id = OBJECT,
        tags.effect { apply_to = "attack", tags.set_specials { mode = "append",
            tags.damage { id = "cp_aura_damage", active_on = "offense", multiply = auras.damage_formula() },
            tags.damage { id = "cp_rework_aura_damage_defense", active_on = "defense",
                multiply = bind(string.format("((100 + %s) * (100 - %s)) / 10000.0",
                    field("cp_me", "cp_me_src", "defense_leadership"), field("cp_me", "cp_me_src", "defense_dread"))) },
            accuracy_special("offense", auras.offense_accuracy_formula, false),
            accuracy_special("offense", auras.offense_accuracy_formula, true),
            accuracy_special("defense", auras.defense_accuracy_formula, false),
            accuracy_special("defense", auras.defense_accuracy_formula, true),
        } },
        tags.effect { apply_to = "attack", type = "blade,pierce,impact", tags.set_specials { mode = "append",
            tags.damage { id = "cp_heavy_footing_reduction", active_on = "offense",
                multiply = "(if(defender.wml_vars.cp_hero_rework and (not defender.wml_vars.cp_heavy_footing_used), "
                    .. "(100 - 5 * " .. rank("defender", "heavy_footing") .. ") / 100.0, 1.0))" },
        } },
        tags.effect { apply_to = "new_ability", tags.abilities { tags.resistance {
            id = "cp_aura_resistance", affect_self = true, add = auras.resistance_formula(),
            max_value = cap,
        }, tags.resistance { id = "cp_rework_physical", affect_self = true, apply_to = "blade,pierce,impact",
            add = bind(string.format("%s + %s", field("cp_me", "cp_me_src", "guard"), field("cp_me", "cp_me_src", "rime"))),
            max_value = cap,
        }, tags.resistance { id = "cp_rework_formation", affect_self = true, active_on = "defense", max_value = cap,
            add = auras.value_formula("formation"),
        }, tags.resistance { id = "cp_rework_beacon", affect_self = true, active_on = "defense", max_value = cap,
            apply_to = "arcane,fire,cold", add = auras.value_formula("beacon"),
        } } },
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
    if not auras.has_object(unit) then unit:add_modification("object", auras.object(unit.type, unit.variables.cp_hero_rework)) end
end

function auras.snapshot(unit, values)
    for _, name in ipairs(FIELDS) do unit.variables["cp_snap_" .. name] = values[name] or 0 end
    unit.variables[SNAPSHOT] = 1
end

function auras.clear_snapshot(unit)
    if unit.variables[SNAPSHOT] == nil then return end
    unit.variables[SNAPSHOT] = nil
    for _, name in ipairs(FIELDS) do unit.variables["cp_snap_" .. name] = nil end
end

return auras
