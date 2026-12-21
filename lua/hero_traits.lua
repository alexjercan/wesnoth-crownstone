--! #textdomain wesnoth-crownstone-pass

local tags = wml.tag
local units = wesnoth.units
local preserve = wesnoth.require("~add-ons/wesnoth-crownstone/lua/unit_state.lua")
local traits = {}
local PHYSICAL, MAGICAL = { "blade", "pierce", "impact" }, { "fire", "cold", "arcane" }
local PASSABLE = { "shallow_water", "reef", "swamp_water", "flat", "sand", "forest", "hills", "mountains",
    "village", "castle", "cave", "frozen", "fungus" }
local forest = "*^F*,*^Qhhf,*^Qhuf"
traits.woodcraft_terrain = forest
traits.SUPPRESSION_RADIUS = 2 -- Winter Dread and Blinding Light, at every rank.
traits.PHYSICAL, traits.MAGICAL = PHYSICAL, MAGICAL

function traits.damage_class(damage_type)
    for _, name in ipairs(PHYSICAL) do if name == damage_type then return "physical" end end
    return "magical"
end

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

local function resistance(types, bonus)
    local changes = {}
    for _, name in ipairs(types) do changes[name] = -bonus end
    return effect("resistance", { tags.resistance(changes) })
end

-- The remaining skills have no permanent effect: combat_auras.lua, hero_combat.lua,
-- hero_rework_support.lua, or a function below reads their rank.
function traits.effects(id, rank)
    if id == "blade_mastery" or id == "flame_mastery" or id == "javelin_mastery" then
        return { effect("attack", { increase_damage = rank }) }
    elseif id == "spellshield" then
        return { resistance(MAGICAL, 5 * rank) }
    elseif id == "anchor_stance" or id == "field_armor" or id == "guard_aura" then
        -- Guard Aura for the Shieldbearer itself. The aura covers allies.
        return { resistance(PHYSICAL, 5 * rank) }
    elseif id == "searing_heat" then
        -- The target's resistance ability looks for this marker on the weapon.
        return { effect("attack", { tags.set_specials { mode = "append",
            tags.dummy { id = "cp_searing_heat_" .. rank, active_on = "offense" } } }) }
    elseif id == "woodcraft" then
        local values = { effect("defense", { replace = true, tags.defense { forest = 60 - 10 * rank } }) }
        if rank == 4 then
            values[#values + 1] = ability("hides", { id = "cp_ambush", name = "Ambush", affect_self = true,
                description = "Hidden in forest unless an enemy unit is adjacent.",
                tags.filter { tags.filter_location { terrain = forest } } })
        end
        return values
    elseif id == "ghost_step" then
        local values = { effect("movement", { increase = math.min(rank, 3) }) } -- Also raises vision.
        if rank == 4 then
            values[#values + 1] = ability("skirmisher", { id = "cp_ghost_step", affect_self = true })
        end
        return values
    elseif id == "evasion" then
        -- The Duelist's native defense is never above 40%.
        local taken, defense = 70 - 10 * rank, {}
        for _, terrain in ipairs(PASSABLE) do defense[terrain] = taken end
        return { effect("defense", { replace = true, tags.defense(defense) }) }
    elseif id == "recon" and rank > 1 then
        return { effect("movement", { increase = rank - 1 }) }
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
    local recon = traits.rank(unit, "recon") > 0
    if wml.variables.cp_night and not recon then
        if unit.variables.cp_night_vision then return end
        unit:add_modification("object", { id = "cp_night_vision", effect("vision", { increase = -2 }) })
        unit.variables.cp_night_vision = true
    elseif unit.variables.cp_night_vision then
        preserve(unit, function() unit:remove_modifications { id = "cp_night_vision" } end)
        unit.variables.cp_night_vision = nil
    end
end

function traits.update_woodcraft_vision(unit)
    if unit.type ~= "CP_Hero_Archer" then return false end
    local bonus = math.min(3, traits.rank(unit, "woodcraft"))
    if bonus > 0 and (unit.valid ~= "map" or not unit:matches { tags.filter_location { terrain = forest } }) then bonus = 0 end
    if bonus == (unit.variables.cp_woodcraft_vision or 0) then return false end
    if unit.variables.cp_woodcraft_vision then
        preserve(unit, function() unit:remove_modifications { id = "cp_woodcraft_vision" } end)
    end
    if bonus > 0 then
        unit:add_modification("object", { id = "cp_woodcraft_vision", effect("vision", { increase = bonus }) })
    end
    unit.variables.cp_woodcraft_vision = bonus > 0 and bonus or nil
    return true
end

-- Sum of flat bonuses first, then the percentage. The object stores a number, so
-- call this after each change to maximum HP. It never heals.
function traits.update_percent_hp(unit)
    local pct = 10 * traits.rank(unit, "iron_constitution") + 8 * traits.rank(unit, "fortitude")
    local current = unit.variables.cp_percent_hp or 0
    if pct == 0 and current == 0 then return end
    local flat = unit.max_hitpoints - (unit.variables.cp_temporary_hp or 0) - current
    local bonus = pct > 0 and math.max(1, flat * pct // 100) or 0
    if bonus == current then return end
    preserve(unit, function()
        if current > 0 then unit:remove_modifications { id = "cp_percent_hp" } end
        if bonus > 0 then
            unit:add_modification("object", { id = "cp_percent_hp", effect("hitpoints", { increase_total = bonus }) })
        end
    end)
    unit.variables.cp_percent_hp = bonus > 0 and bonus or nil
end

-- Total Mend healing for this unit, and { source, amount, cleanse } for each healer.
-- Each healer heals at the start of its own turn. Give SIDE to count only the
-- healers of that side.
function traits.restoration(unit, side)
    local heal, cleanse, healers = 0, false, {}
    if not (unit.variables.cp_hero or unit.variables.cp_lane) then return heal, cleanse, healers end
    for _, source in ipairs(units.find_on_map { type = "CP_Hero_Frostcaller,CP_Hero_Lightkeeper", side = side }) do
        if source.hitpoints > 0 and source.id ~= unit.id and not wesnoth.sides.is_enemy(unit.side, source.side)
            and wesnoth.map.distance_between(unit.x, unit.y, source.x, source.y) == 1 then
            local rank = traits.rank(source, source.type == "CP_Hero_Frostcaller" and "frost_mend" or "radiant_mend")
            local amount = 2 * rank
            cleanse = cleanse or rank == 4
            if amount > 0 then
                heal = heal + amount
                healers[#healers + 1] = { source = source, amount = amount, cleanse = rank == 4 }
            end
        end
    end
    -- A fixed order gives the same scoreboard credit on every client.
    table.sort(healers, function(a, b) return a.source.id < b.source.id end)
    return heal, cleanse, healers
end

-- A local UI may restrict the source set. Combat always uses all sources.
-- Each field keeps its strongest source.
function traits.auras(unit, source_allowed)
    local result = { leadership = 0, fortune = 0, formation = 0, guard = 0, rime = 0, beacon = 0,
        intercept = 0, blind = 0, dread = 0 }
    local sources = {}
    if not (unit.variables.cp_hero or unit.variables.cp_lane) then return result, sources end
    for _, source in ipairs(units.find_on_map { type = "CP_Hero_General,CP_Hero_Shieldbearer,CP_Hero_Frostcaller,CP_Hero_Lightkeeper,CP_Hero_Vanguard" }) do
        local distance = wesnoth.map.distance_between(unit.x, unit.y, source.x, source.y)
        local enemy = wesnoth.sides.is_enemy(unit.side, source.side)
        local function raise(field, radius, value)
            if distance <= radius and value > result[field] then result[field], sources[field] = value, source.id end
        end
        local function rank(id) return traits.rank(source, id) end
        if distance == 0 or (source_allowed and not source_allowed(source)) then
            -- Auras do not affect their source.
        elseif enemy then
            local function penalty(id) return rank(id) == 5 and 30 or 5 * rank(id) end
            if source.type == "CP_Hero_Frostcaller" then
                raise("dread", traits.SUPPRESSION_RADIUS, penalty("winter_dread"))
            elseif source.type == "CP_Hero_Lightkeeper" then
                raise("blind", traits.SUPPRESSION_RADIUS, penalty("blinding_light"))
            end
        elseif source.type == "CP_Hero_General" then
            -- Grand Rally ranks 0-5 give radius 1, 2, 3, 4, 5, 5.
            local radius = math.min(5, 1 + rank("grand_rally"))
            -- Field Command multiplies by 1.25.
            local function command(id) return 5 * rank(id) * (rank("grand_rally") == 5 and 5 or 4) // 4 end
            raise("leadership", radius, command("leadership"))
            raise("fortune", radius, command("good_fortune"))
            raise("formation", radius, command("formation"))
        elseif source.type == "CP_Hero_Vanguard" then
            raise("intercept", 1, 10 * rank("intercept"))
        elseif source.type == "CP_Hero_Shieldbearer" then
            raise("guard", 1, 5 * rank("guard_aura"))
        elseif source.type == "CP_Hero_Frostcaller" then
            raise("rime", 1, 5 * rank("rime_armor"))
        elseif source.type == "CP_Hero_Lightkeeper" then
            raise("beacon", 1, 5 * rank("beacon"))
        end
    end
    return result, sources
end

return traits
