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
local auras = {}
local OBJECT = "cp_combat_auras"
local FIELDS = { "leadership", "resistance", "fortune", "sanctuary", "frost_ward", "blind", "dread" }
local SNAPSHOT = "cp_combat_snapshot"
auras.OBJECT, auras.FIELDS = OBJECT, FIELDS

local function rank(source, id)
    return string.format("if(%s.wml_vars.cp_upgrade_%s, %s.wml_vars.cp_upgrade_%s, 0)", source, id, source, id)
end

-- Hero aura sources from 1 to 3 hexes from the unit bound to the name `who`.
local function sources(who)
    return string.format("filter(filter(map(locations_in_radius(%s.loc, 3), 'cp_l', unit_at(cp_l)), 'cp_u', "
        .. "cp_u != null()), 'cp_s', distance_between(%s.loc, cp_s.loc) > 0 and (cp_s.type = 'CP_Hero_General' "
        .. "or cp_s.type = 'CP_Hero_Shieldbearer' or cp_s.type = 'CP_Hero_Frostcaller' "
        .. "or cp_s.type = 'CP_Hero_Lightkeeper'))", who, who)
end

-- Live value of one field. Mirrors traits.auras(); `list` names the bound sources().
local function live(who, list, field)
    local d = string.format("distance_between(%s.loc, cp_s.loc)", who)
    local ally = string.format("(not enemy_of(%s.side_number, cp_s.side_number))", who)
    local enemy = string.format("enemy_of(%s.side_number, cp_s.side_number)", who)
    local general = string.format("cp_s.type = 'CP_Hero_General' and (%s = 1 or %s = 1)", d, rank("cp_s", "grand_rally"))
    local cond, value
    if field == "leadership" then
        cond, value = ally .. " and " .. general, "5 * (" .. rank("cp_s", "leadership") .. " + 1)"
    elseif field == "fortune" then
        cond, value = ally .. " and " .. general, "5 * " .. rank("cp_s", "good_fortune")
    elseif field == "resistance" then
        cond = string.format("%s and ((%s) or (cp_s.type = 'CP_Hero_Shieldbearer' and %s = 1))", ally, general, d)
        value = string.format("5 * if(cp_s.type = 'CP_Hero_General', %s, %s)",
            rank("cp_s", "formation"), rank("cp_s", "guard_aura"))
    elseif field == "frost_ward" or field == "sanctuary" then
        local source = field == "frost_ward" and "CP_Hero_Frostcaller" or "CP_Hero_Lightkeeper"
        cond = string.format("%s and cp_s.type = '%s' and %s = 1", ally, source, d)
        value = "5 * " .. rank("cp_s", "sanctuary")
    else
        local source = field == "blind" and "CP_Hero_Lightkeeper" or "CP_Hero_Frostcaller"
        local r = rank("cp_s", field == "blind" and "blinding_light" or "winter_dread")
        cond = string.format("%s and cp_s.type = '%s' and %s <= if(%s >= 5, 3, %s >= 3, 2, 1)", enemy, source, d, r, r)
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
    return bind(string.format("if(cp_opp, ((100 + %s) * (100 - max(%s, %s))) / 10000.0, 1.0)",
        field("cp_me", "cp_me_src", "leadership"), field("cp_me", "cp_me_src", "dread"),
        field("cp_opp", "cp_opp_src", "frost_ward")), "defender")
end

-- Add the difference between the aura-adjusted and the unadjusted hit chance.
-- Steady Aim (Archer) already sets the unadjusted value on offense.
local function offense_accuracy(result)
    local aimed = string.format("if(cp_me.type = 'CP_Hero_Archer', max(50, min(90, base_value + 10 * %s)), base_value)",
        rank("cp_me", "aimed_shot"))
    local adjusted = "(if(cp_opp, " .. result .. ", 0) "
        .. "where cp_y = if(cp_p > 0, max(20, cp_x - cp_p), cp_x) "
        .. "where cp_x = if(cp_f > 0, min(90, cp_v + cp_f), cp_v))"
    return bind(string.format("%s where cp_v = %s, cp_f = %s, cp_p = max(%s, %s)", adjusted, aimed,
        field("cp_me", "cp_me_src", "fortune"), field("cp_opp", "cp_opp_src", "sanctuary"),
        field("cp_me", "cp_me_src", "blind")), "defender")
end

function auras.offense_accuracy_formula()
    return offense_accuracy("cp_y - cp_v")
end

-- The engine sums the aura, Woodcraft and shop additions against the same
-- base_value. Compute the available room after the other two additions.
function auras.shop_accuracy_formula(bonus, ceiling, forest)
    local penalty = forest and "5 * min(3, " .. rank("cp_opp", "woodcraft") .. ")" or "0"
    return offense_accuracy(string.format("max(0, min(%d, %d - (cp_y - %s)))", bonus, ceiling, penalty))
end

function auras.defense_accuracy_formula()
    return bind(string.format("if(cp_opp, if(cp_p > 0, max(20, base_value - cp_p), base_value) - base_value, 0) "
        .. "where cp_p = %s", field("cp_opp", "cp_opp_src", "sanctuary")), "attacker")
end

-- One field for the unit that owns the ability. Tests compare it with traits.auras().
function auras.value_formula(name)
    return bind(field("cp_me", "cp_me_src", name))
end

function auras.resistance_formula()
    return auras.value_formula("resistance")
end

function auras.object(unit_type)
    return { id = OBJECT,
        tags.effect { apply_to = "attack", tags.set_specials { mode = "append",
            tags.damage { id = "cp_aura_damage", active_on = "offense", multiply = auras.damage_formula() },
            tags.chance_to_hit { id = "cp_aura_accuracy_offense", active_on = "offense",
                add = auras.offense_accuracy_formula() },
            tags.chance_to_hit { id = "cp_aura_accuracy_defense", active_on = "defense",
                add = auras.defense_accuracy_formula() },
        } },
        tags.effect { apply_to = "new_ability", tags.abilities { tags.resistance {
            id = "cp_aura_resistance", affect_self = true, add = auras.resistance_formula(),
            max_value = unit_type == "CP_Hero_Shieldbearer" and 80 or 100,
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
    if not auras.has_object(unit) then unit:add_modification("object", auras.object(unit.type)) end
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
