--! #textdomain wesnoth-crownstone-pass

local tags = wml.tag
local units = wesnoth.units
local traits = {}
local damage_types = { "blade", "pierce", "impact", "fire", "cold", "arcane" }
local forest = "*^F*,*^Qhhf,*^Qhuf"
traits.woodcraft_terrain = forest

function traits.rank(unit, id)
    return unit.variables["cp_upgrade_" .. id] or 0
end

local function effect(kind, cfg)
    cfg.apply_to = kind
    return tags.effect(cfg)
end

local function ability(kind, cfg)
    return effect("new_ability", { tags.abilities { tags[kind](cfg) } })
end

local function special(kind, cfg)
    return effect("attack", { tags.set_specials { mode = "append", tags[kind](cfg) } })
end

local function aim(rank)
    local bonus = rank * 10
    local description = bonus > 0
        and string.format("When attacking, adds +%d%% hit chance (minimum 50%%, maximum 90%%).", bonus)
        or "When attacking, hit chance never falls below 50%."
    return special("chance_to_hit", {
        id = "cp_steady_aim", name = "Steady Aim", active_on = "offense", cumulative = false,
        description = description,
        value = string.format("(max(50, min(90, base_value + %d)))", bonus),
    })
end

function traits.inherited_effects(type_id)
    if type_id == "CP_Hero_Archer" then
        -- Replaced by a derived effect after Aimed Shot ranks are bought.
        return { aim(0) }
    elseif type_id == "CP_Hero_Shieldbearer" then
        return { ability("resistance", {
            id = "cp_steadfast", name = "Steadfast", affect_self = true, active_on = "defense",
            description = "When defending, doubles positive resistances, up to 80%.",
            multiply = 2, max_value = 80, tags.filter_base_value { greater_than = 0, less_than = 80 },
        }) }
    elseif type_id == "CP_Hero_Duelist" then
        return { ability("skirmisher", { id = "cp_skirmisher", name = "Assassin", affect_self = true,
            description = "Ignores enemy zones of control." }) }
    elseif type_id == "CP_Hero_Javelineer" then
        return { special("firststrike", { id = "cp_set_javelin", name = "Set Javelin", active_on = "defense",
            description = "Strikes first when defending with a javelin. Does not grant melee retaliation." }) }
    end
    return {}
end

function traits.effects(id, rank)
    if id == "vitality" then
        return { effect("hitpoints", { increase_total = 3 * rank }) }
    elseif id == "weapon_mastery" then
        return { effect("attack", { increase_damage = rank }) }
    elseif id == "conditioning" then
        local changes = {}
        for _, name in ipairs(damage_types) do changes[name] = -3 * rank end
        return { effect("resistance", { tags.resistance(changes) }) }
    elseif id == "mobility" then
        return { effect("movement", { increase = rank }) } -- Wesnoth also raises vision by default.
    elseif id == "brace" then
        local bonus = 5 * (rank + 1)
        return { ability("resistance", {
            id = "cp_brace", name = "Brace", affect_self = true, active_on = "defense",
            description = string.format("When defending, adds +%d%% to all six combat resistances.", bonus),
            add = bonus, max_value = 100,
        }) }
    elseif id == "hold_the_line" or id == "kindle" then
        local kindle = id == "kindle"
        local bonus = kindle and (rank + 1) or rank
        return { special("damage", { id = "cp_" .. id, name = kindle and "Kindle" or "Hold the Line",
            description = string.format("Adds +%d damage per strike when %s.", bonus, kindle and "attacking" or "retaliating"),
            add = bonus, active_on = kindle and "offense" or "defense" }) }
    elseif id == "flurry" or id == "javelin_quiver" then
        return { special("attacks", { id = "cp_" .. id, name = id == "flurry" and "Flurry" or "Javelin Quiver",
            description = string.format("Adds +%d %s when initiating combat.", rank, rank == 1 and "strike" or "strikes"),
            add = rank, active_on = "offense" }) }
    elseif id == "woodcraft" then
        local at_forest = tags.filter_self { tags.filter_location { terrain = forest } }
        local penalty = 5 * math.min(3, rank)
        local values = { special("chance_to_hit", { id = "cp_woodcraft", name = "Woodcraft",
            description = string.format("While in forest, lowers enemy hit chance against this unit by %d%%.", penalty),
            apply_to = "opponent", sub = penalty, at_forest }) }
        if rank == 4 then
            values[#values + 1] = ability("hides", { id = "cp_ambush", name = "Ambush", affect_self = true,
                description = "Hidden in forest unless an enemy unit is adjacent.",
                tags.filter { tags.filter_location { terrain = forest } } })
        end
        return values
    elseif id == "recon" and rank > 1 then
        return { effect("vision", { increase = rank - 1 }) }
    elseif id == "cross_country" then
        -- Mounted movement costs in Wesnoth 1.18; classes absent from the table remain impassable.
        local changes = rank == 4 and { forest = 1, sand = 1, shallow_water = 1, hills = 1, swamp_water = 1,
            reef = 1, cave = 1, frozen = 1, fungus = 1 } or { forest = 2 }
        if rank == 2 or rank == 3 then changes.sand = 1 end
        if rank == 3 then changes.shallow_water = 3 end
        return { effect("movement_costs", { replace = true, tags.movement_costs(changes) }) }
    elseif id == "shock" then
        -- hero_combat.lua keeps the streak in cp_shock_chain. The engine rereads it after each strike.
        return { special("damage", { id = "cp_shock", name = "Shock", active_on = "offense",
            description = string.format("Each consecutive hit in this combat adds +%d damage per previous hit. "
                .. "A miss or the end of combat resets the streak. The forecast shows the next strike only.", rank),
            add = string.format("(%d * if(wml_vars.cp_shock_chain, wml_vars.cp_shock_chain, 0))", rank) }) }
    elseif id == "critical_strike" and rank < 5 then
        -- Description only. hero_combat.lua rolls the extra damage after each offensive hit.
        return { special("cp_critical_strike", { id = "cp_critical_strike", name = "Critical Strike",
            active_on = "offense", description = string.format("Each offensive hit has a %d%% chance to deal its "
                .. "damage again. The forecast does not include this roll.", 10 * rank) }) }
    elseif id == "critical_strike" and rank == 5 then
        return {
            special("damage", { id = "cp_frenzy_damage", name = "Killing Frenzy", active_on = "offense",
                description = "Offensive hits deal double damage, and offensive combat repeats for up to 3 rounds or until one unit falls. Retaliation is unaffected.",
                multiply = 2 }),
            special("berserk", { id = "cp_frenzy_berserk", active_on = "offense", value = 3 }),
        }
    end
    return {}
end

function traits.rework_effects(id, rank)
    if id == "iron_constitution" then
        return { effect("hitpoints", { increase_total = 4 * rank }) }
    elseif id == "spellshield" then
        local add = -5 * rank
        return { effect("resistance", { tags.resistance { arcane = add, fire = add, cold = add } }) }
    elseif id == "anchor_stance" or id == "set_javelin" then
        local javelin = id == "set_javelin"
        local values = {}
        if javelin then
            values[#values + 1] = special("firststrike", { id = "cp_set_javelin", active_on = "defense",
                tags.filter_opponent { tags.filter_weapon { range = "ranged" } } })
        end
        local bonus = 5 * (javelin and rank - 1 or rank)
        if bonus > 0 then
            local resistance = { id = "cp_" .. id, affect_self = true,
                active_on = "defense", apply_to = "blade,pierce,impact",
                add = bonus, max_value = 100 }
            if javelin then resistance[1] = tags.filter_second_weapon { range = "ranged" } end
            values[#values + 1] = ability("resistance", resistance)
        end
        return values
    elseif id == "flurry" or id == "javelin_quiver" then
        local values = { effect("attack", { increase_damage = rank < 3 and 1 or 2 }) }
        if rank > 1 then values[#values + 1] = effect("attack", { increase_attacks = rank == 4 and 2 or 1 }) end
        return values
    elseif id == "aimed_shot" then
        return { special("chance_to_hit", { id = "cp_rework_aim", active_on = "offense",
            value = string.format("(max(base_value, min(90, base_value + %d)))", 10 * rank) }) }
    elseif id == "riposte" then
        return { special("damage", { id = "cp_rework_riposte",
            add = "(if(wml_vars.cp_riposte_damage, wml_vars.cp_riposte_damage, 0))" }) }
    elseif id == "steady_aim" then
        return { special("damage", { id = "cp_rework_steady_aim",
            add = string.format("(min(%d, if(wml_vars.cp_steady_hits, wml_vars.cp_steady_hits, 0)))", rank + 1) }) }
    elseif id == "shock" then
        return { special("damage", { id = "cp_rework_shock",
            add = string.format("(if(wml_vars.cp_shock_chain, %d, 0))", rank + 1) }) }
    elseif id == "quiet_draw" then
        return { special("damage", { id = "cp_quiet_draw", active_on = "defense", add = rank,
            tags.filter_self { tags.filter_location { terrain = forest .. ",*^V*" } } }) }
    elseif id == "woodcraft" then
        -- The other unit's combat aura object applies the accuracy penalty,
        -- even when the Archer has no weapon that can answer the attack.
        local values = traits.effects(id, rank)
        table.remove(values, 1)
        return values
    elseif id == "ghost_step" then
        local values = { effect("movement", { increase = math.min(rank, 2) }) }
        if rank >= 3 then
            values[#values + 1] = ability("skirmisher", { id = "cp_ghost_step", affect_self = true })
        end
        if rank == 4 then
            values[#values + 1] = ability("hides", { id = "cp_ghost_concealment", affect_self = true,
                tags.filter { formula = "not wml_vars.cp_ghost_revealed", tags.filter_location { terrain = forest .. ",*^V*" } } })
        end
        return values
    elseif id == "evasion" then
        local cap = ({ 50, 45, 40, 30 })[rank]
        local defense = { shallow_water = 80, reef = 70, swamp_water = 80, flat = 60, sand = 70,
            forest = 50, hills = 50, mountains = 40, village = 40, castle = 40, cave = 60, frozen = 80, fungus = 50 }
        for terrain, value in pairs(defense) do defense[terrain] = math.min(value, cap) end
        return { effect("defense", { replace = true, tags.defense(defense) }) }
    elseif id == "recon" and rank > 1 then
        return { effect("movement", { increase = rank - 1 }) }
    elseif id == "lance_charge" then
        return { special("damage", { id = "cp_lance_charge", active_on = "offense",
            apply_to = "both", multiply = 1 + .25 * rank }) }
    elseif id == "trailblazer" then
        local quick = rank == 1 and 2 or 1
        local rough = 5 - rank
        return { effect("movement_costs", { replace = true, tags.movement_costs {
            sand = 1, hills = 1, frozen = 1, forest = quick, reef = quick,
            shallow_water = rough, swamp_water = rough, cave = rough, fungus = rough,
        } }) }
    end
    return {}
end

function traits.update_night_vision(unit)
    local recon = unit.variables.cp_hero_rework and traits.rank(unit, "recon") > 0
    if wml.variables.cp_night and not recon then
        if unit.variables.cp_night_vision then return end
        unit:add_modification("object", { id = "cp_night_vision", effect("vision", { increase = -2 }) })
        unit.variables.cp_night_vision = true
    elseif unit.variables.cp_night_vision then
        local level, xp, max_xp = unit.level, unit.experience, unit.max_experience
        local hp, moves, attacks = unit.hitpoints, unit.moves, unit.attacks_left
        local upkeep, resting, halo = unit.upkeep, unit.resting, unit.halo
        unit:remove_modifications { id = "cp_night_vision" }
        unit.level, unit.experience, unit.max_experience = level, xp, max_xp
        unit.hitpoints, unit.moves, unit.attacks_left = hp, moves, attacks
        unit.upkeep, unit.resting, unit.halo = upkeep, resting, halo
        unit.variables.cp_night_vision = nil
    end
end

function traits.update_woodcraft_vision(unit)
    if not unit.variables.cp_hero_rework or unit.type ~= "CP_Hero_Archer" then return false end
    local bonus = math.min(3, traits.rank(unit, "woodcraft"))
    if bonus > 0 and not unit:matches { tags.filter_location { terrain = forest } } then bonus = 0 end
    if bonus == (unit.variables.cp_woodcraft_vision or 0) then return false end
    if unit.variables.cp_woodcraft_vision then
        local hp, moves, attacks = unit.hitpoints, unit.moves, unit.attacks_left
        local xp, cap, level = unit.experience, unit.max_experience, unit.level
        local upkeep, resting, halo = unit.upkeep, unit.resting, unit.halo
        unit:remove_modifications { id = "cp_woodcraft_vision" }
        unit.hitpoints, unit.moves, unit.attacks_left = hp, moves, attacks
        unit.experience, unit.max_experience, unit.level = xp, cap, level
        unit.upkeep, unit.resting, unit.halo = upkeep, resting, halo
    end
    if bonus > 0 then
        unit:add_modification("object", { id = "cp_woodcraft_vision", effect("vision", { increase = bonus }) })
    end
    unit.variables.cp_woodcraft_vision = bonus > 0 and bonus or nil
    return true
end

function traits.update(unit)
    if unit.type == "CP_Hero_Vanguard" then
        unit:remove_modifications({ id = "cp_strong_hp" })
        unit:add_modification("object", { id = "cp_strong_hp", effect("hitpoints", { increase_total = unit.variables.cp_hero_rank }) })
    elseif unit.type == "CP_Hero_Archer" then
        unit:remove_modifications({ id = "cp_inherited" }, "trait")
        unit:remove_modifications({ id = "cp_archer_aim" })
        unit:add_modification("object", { id = "cp_archer_aim", aim(traits.rank(unit, "aimed_shot")) })
    end
end

-- Total Mend healing at the start of this unit's turn, and { source, amount } for each healer.
function traits.restoration(unit)
    local heal, cleanse, healers = 0, false, {}
    if not (unit.variables.cp_hero or unit.variables.cp_lane) then return heal, cleanse, healers end
    for _, source in ipairs(units.find_on_map { type = "CP_Hero_Frostcaller,CP_Hero_Lightkeeper" }) do
        if source.hitpoints > 0 and source.id ~= unit.id and not wesnoth.sides.is_enemy(unit.side, source.side)
            and wesnoth.map.distance_between(unit.x, unit.y, source.x, source.y) == 1 then
            local amount
            if source.variables.cp_hero_rework then
                local skill = source.type == "CP_Hero_Frostcaller" and "frost_mend" or "radiant_mend"
                local rank = traits.rank(source, skill)
                amount = 2 * rank
                cleanse = cleanse or rank == 4
            else
                local rank = traits.rank(source, "restoration")
                amount = 2 * math.max(1, rank)
                cleanse = cleanse or rank >= 1
            end
            if amount > 0 then
                heal = heal + amount
                healers[#healers + 1] = { source = source, amount = amount }
            end
        end
    end
    -- A fixed order gives the same scoreboard credit on every client.
    table.sort(healers, function(a, b) return a.source.id < b.source.id end)
    return heal, cleanse, healers
end

-- A local UI may restrict the source set. Combat always uses all sources.
function traits.auras(unit, source_allowed)
    local result = { leadership = 0, resistance = 0, fortune = 0, sanctuary = 0, frost_ward = 0, blind = 0, dread = 0,
        formation = 0, guard = 0, rime = 0, beacon = 0, defense_leadership = 0, defense_fortune = 0,
        defense_blind = 0, defense_dread = 0, intercept = 0 }
    local sources, current_source = {}, nil
    local function raise(field, value)
        if value > result[field] then result[field], sources[field] = value, current_source end
    end
    if not (unit.variables.cp_hero or unit.variables.cp_lane) then return result end
    for _, source in ipairs(units.find_on_map { type = "CP_Hero_General,CP_Hero_Shieldbearer,CP_Hero_Frostcaller,CP_Hero_Lightkeeper,CP_Hero_Vanguard" }) do
        local distance = wesnoth.map.distance_between(unit.x, unit.y, source.x, source.y)
        if distance > 0 and distance <= 5 and (not source_allowed or source_allowed(source)) then
            current_source = source.id
            local enemy = wesnoth.sides.is_enemy(unit.side, source.side)
            if source.variables.cp_hero_rework then
                if not enemy then
                    if source.type == "CP_Hero_General" and distance <= math.max(1, traits.rank(source, "grand_rally")) then
                        raise("leadership", 5 * traits.rank(source, "leadership"))
                        raise("defense_leadership", 5 * traits.rank(source, "leadership"))
                        raise("fortune", 5 * traits.rank(source, "good_fortune"))
                        raise("defense_fortune", 5 * traits.rank(source, "good_fortune"))
                        raise("formation", 5 * traits.rank(source, "formation"))
                    elseif distance == 1 then
                        if source.type == "CP_Hero_Vanguard" then raise("intercept", 5 * traits.rank(source, "intercept")) end
                        if source.type == "CP_Hero_Shieldbearer" then raise("guard", 5 * traits.rank(source, "guard_aura")) end
                        if source.type == "CP_Hero_Frostcaller" then raise("rime", 5 * traits.rank(source, "rime_armor")) end
                        if source.type == "CP_Hero_Lightkeeper" and unit.variables.cp_hero then
                            raise("beacon", 5 * traits.rank(source, "beacon"))
                        end
                    end
                elseif source.type == "CP_Hero_Frostcaller" or source.type == "CP_Hero_Lightkeeper" then
                    local light = source.type == "CP_Hero_Lightkeeper"
                    local rank = traits.rank(source, light and "blinding_light" or "winter_dread")
                    if distance <= (rank == 5 and 3 or 1) then
                        local field = light and "blind" or "dread"
                        local value = rank == 5 and 30 or 5 * rank
                        raise(field, value)
                        raise("defense_" .. field, value)
                    end
                end
            elseif distance <= 3 and not enemy then
                if source.type == "CP_Hero_General" and (distance == 1 or traits.rank(source, "grand_rally") == 1) then
                    local leadership = traits.rank(source, "leadership")
                    raise("leadership", 5 * (leadership + 1))
                    raise("resistance", 5 * traits.rank(source, "formation"))
                    raise("fortune", 5 * traits.rank(source, "good_fortune"))
                elseif source.type == "CP_Hero_Shieldbearer" and distance == 1 then
                    raise("resistance", 5 * traits.rank(source, "guard_aura"))
                elseif distance == 1 and (source.type == "CP_Hero_Frostcaller" or source.type == "CP_Hero_Lightkeeper") then
                    local field = source.type == "CP_Hero_Frostcaller" and "frost_ward" or "sanctuary"
                    raise(field, 5 * traits.rank(source, "sanctuary"))
                end
            elseif distance <= 3 then
                local light = source.type == "CP_Hero_Lightkeeper"
                if light or source.type == "CP_Hero_Frostcaller" then
                    local rank = traits.rank(source, light and "blinding_light" or "winter_dread")
                    local radius = (rank >= 5 and 3) or (rank >= 3 and 2) or 1
                    if distance <= radius then
                        local field = light and "blind" or "dread"
                        raise(field, rank == 5 and 30 or 5 * rank)
                    end
                end
            end
        end
    end
    return result, sources
end

return traits
