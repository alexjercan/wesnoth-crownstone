-- Approved card order and effects from clanker/game-design.html#items.
-- All live IDs use cp254- so saved legacy IDs cannot resolve to new items.
-- Effects are per-item bonuses. Only entries with stack_duplicates can add
-- multiple copies of the same item. Vampirism uses the highest item value.
-- Resistance is in percentage points and applies only to combat damage.
-- Initiated combat damage adds to weapon_damage_per_strike. A matching
-- target value replaces only the default initiation bonus.
-- Boots share a +1 movement_points cap; distinct items still add their vision.
local items = {
    {
        id = "cp254-marching-boots",
        name = "Marching Boots",
        category = "Utility",
        purchase_gold = 20,
        effects = { movement_points = 1, vision_hexes = 1 },
        effect_text = "+1 max movement point and +1 vision hex. Max movement from Boots items does not stack.",
    },
    {
        id = "cp254-wooden-shield",
        name = "Wooden Shield",
        category = "Defense",
        purchase_gold = 20,
        effects = { resistance_pp = { blade = 10, pierce = 10, impact = 10 }, max_hp = 3 },
        effect_text = "+10% physical resistance; +3 maximum HP.",
    },
    {
        id = "cp254-blade",
        name = "Blade",
        category = "Attack",
        purchase_gold = 24,
        effects = { weapon_damage_per_strike = 2 },
        effect_text = "+2 weapon damage per strike.",
    },
    {
        id = "cp254-hunters-bow",
        name = "Hunter's Bow",
        category = "Attack",
        purchase_gold = 20,
        effects = {
            vision_hexes = 1,
            initiated_combat_damage_per_strike = { default = 0, enemy_creep = 2 },
        },
        effect_text = "+1 vision hex. When initiating combat, +2 weapon damage per strike against enemy creeps.",
    },
    {
        id = "cp254-oak-staff",
        name = "Oak Staff",
        category = "Utility",
        purchase_gold = 20,
        effects = {
            resistance_pp = { fire = 6, cold = 6, arcane = 6 },
            max_hp = 3,
            safe_recovery_hp_per_turn = 1,
        },
        effect_text = "+6% magical resistance; +3 maximum HP. Recover +1 HP each turn that safe recovery applies.",
    },
    {
        id = "cp254-iron-rivet",
        stack_duplicates = true,
        name = "Iron Rivet",
        category = "Defense",
        purchase_gold = 10,
        effects = { max_hp = 3 },
        effect_text = "+3 maximum HP.",
    },
    {
        id = "cp254-padded-vest",
        stack_duplicates = true,
        name = "Padded Vest",
        category = "Defense",
        purchase_gold = 16,
        effects = { resistance_pp = { blade = 8, pierce = 8, impact = 8 } },
        effect_text = "+8% physical resistance.",
    },
    {
        id = "cp254-ward-bead",
        stack_duplicates = true,
        name = "Ward Bead",
        category = "Defense",
        purchase_gold = 10,
        effects = { resistance_pp = { fire = 6, cold = 6, arcane = 6 } },
        effect_text = "+6% magical resistance.",
    },
    {
        id = "cp254-keen-fang",
        stack_duplicates = true,
        name = "Keen Fang",
        category = "Attack",
        purchase_gold = 22,
        effects = { critical_hit_chance_pp = 10 },
        effect_text = "+10% critical hit chance per strike.",
    },
    {
        id = "cp254-siphon-vial",
        name = "Siphon Vial",
        category = "Utility",
        purchase_gold = 22,
        effects = { vampirism_pct = 15 },
        effect_text = "15% vampirism per strike against heroes and creeps. Only the highest vampirism applies.",
    },
    {
        id = "cp254-field-dressing",
        stack_duplicates = true,
        name = "Field Dressing",
        category = "Utility",
        purchase_gold = 10,
        effects = { safe_recovery_hp_per_turn = 1 },
        effect_text = "Recover +1 HP each turn that safe recovery applies.",
    },
    {
        id = "cp254-wayfinder-boots",
        name = "Wayfinder Boots",
        category = "Utility",
        recipe = {
            ingredients = { { id = "cp254-marching-boots", count = 1 }, { id = "cp254-field-dressing", count = 1 } },
            fee_gold = 16,
            total_gold = 46,
        },
        effects = { movement_points = 1, vision_hexes = 2, safe_recovery_hp_per_turn = 2 },
        effect_text = "+1 max movement point and +2 vision hexes. Recover +2 HP each turn that safe recovery applies."
            .. " Max movement from Boots items does not stack.",
    },
    {
        id = "cp254-ironclad-greaves",
        name = "Ironclad Greaves",
        category = "Defense",
        recipe = {
            ingredients = { { id = "cp254-marching-boots", count = 1 }, { id = "cp254-padded-vest", count = 1 } },
            fee_gold = 16,
            total_gold = 52,
        },
        effects = {
            movement_points = 1,
            vision_hexes = 1,
            resistance_pp = { blade = 10, pierce = 10, impact = 10 },
        },
        effect_text = "+1 max movement point and +1 vision hex; +10% physical resistance."
            .. " Max movement from Boots items does not stack.",
    },
    {
        id = "cp254-bulwark-shield",
        name = "Bulwark Shield",
        category = "Defense",
        recipe = {
            ingredients = { { id = "cp254-wooden-shield", count = 1 }, { id = "cp254-iron-rivet", count = 1 } },
            fee_gold = 12,
            total_gold = 42,
        },
        effects = { resistance_pp = { blade = 12, pierce = 12, impact = 12 }, max_hp = 7 },
        effect_text = "+12% physical resistance; +7 maximum HP.",
    },
    {
        id = "cp254-spellguard-shield",
        name = "Spellguard Shield",
        category = "Defense",
        recipe = {
            ingredients = { { id = "cp254-wooden-shield", count = 1 }, { id = "cp254-ward-bead", count = 1 } },
            fee_gold = 18,
            total_gold = 48,
        },
        effects = {
            resistance_pp = { blade = 10, pierce = 10, impact = 10, fire = 14, cold = 14, arcane = 14 },
            max_hp = 3,
        },
        effect_text = "+10% physical resistance; +14% magical resistance; +3 maximum HP.",
    },
    {
        id = "cp254-bastion-shield",
        name = "Bastion Shield",
        category = "Defense",
        recipe = {
            ingredients = { { id = "cp254-wooden-shield", count = 1 }, { id = "cp254-padded-vest", count = 1 } },
            fee_gold = 20,
            total_gold = 56,
        },
        effects = {
            resistance_pp = { blade = 16, pierce = 16, impact = 16 },
            max_hp = 5,
            outside_fountain_hp_per_turn = 2,
        },
        effect_text = "+16% physical resistance; +5 maximum HP."
            .. " Recover +2 HP at the start of your turn when outside your fountain.",
    },
    {
        id = "cp254-banner-buckler",
        name = "Banner Buckler",
        category = "Utility",
        recipe = {
            ingredients = { { id = "cp254-wooden-shield", count = 1 }, { id = "cp254-field-dressing", count = 1 } },
            fee_gold = 20,
            total_gold = 50,
        },
        effects = {
            resistance_pp = { blade = 10, pierce = 10, impact = 10 },
            max_hp = 4,
            adjacent_ally_healing = { hp = 3 },
        },
        effect_text = "+10% physical resistance; +4 maximum HP."
            .. " At the start of your turn, adjacent allied heroes and creeps recover 3 HP.",
    },
    {
        id = "cp254-breaker-blade",
        name = "Breaker Blade",
        category = "Attack",
        recipe = {
            ingredients = { { id = "cp254-blade", count = 1 }, { id = "cp254-padded-vest", count = 1 } },
            fee_gold = 16,
            total_gold = 56,
        },
        effects = {
            weapon_damage_per_strike = 2,
            resistance_pp = { blade = 8, pierce = 8, impact = 8 },
            initiated_hit_control = "daze",
        },
        effect_text = "+2 weapon damage per strike; +8% physical resistance."
            .. " Daze: When initiating combat against heroes and creeps, a hit removes one attack action"
            .. " from the target's next turn. Daze does not stack.",
    },
    {
        id = "cp254-duelists-edge",
        name = "Duelist's Edge",
        category = "Attack",
        recipe = {
            ingredients = { { id = "cp254-blade", count = 1 }, { id = "cp254-keen-fang", count = 1 } },
            fee_gold = 20,
            total_gold = 66,
        },
        effects = {
            weapon_damage_per_strike = 2,
            initiated_combat_damage_per_strike = { default = 0, enemy_hero = 1 },
            critical_hit_chance_pp = 20,
        },
        effect_text = "+2 weapon damage per strike, or +3 when initiating against enemy heroes;"
            .. " +20% critical hit chance per strike.",
    },
    {
        id = "cp254-crimson-blade",
        name = "Crimson Blade",
        category = "Attack",
        recipe = {
            ingredients = { { id = "cp254-blade", count = 1 }, { id = "cp254-siphon-vial", count = 1 } },
            fee_gold = 20,
            total_gold = 66,
        },
        effects = { weapon_damage_per_strike = 2, vampirism_pct = 25 },
        effect_text = "+2 weapon damage per strike; 25% vampirism per strike against heroes and creeps."
            .. " Only the highest vampirism applies.",
    },
    {
        id = "cp254-twinfang-blade",
        name = "Twinfang Blade",
        category = "Attack",
        recipe = {
            ingredients = { { id = "cp254-blade", count = 1 }, { id = "cp254-iron-rivet", count = 1 } },
            fee_gold = 38,
            total_gold = 72,
        },
        effects = { weapon_damage_per_strike = 1, strikes_per_combat = 1, max_hp = 3 },
        effect_text = "+1 weapon damage per strike; +1 strike per combat; +3 maximum HP.",
    },
    {
        id = "cp254-crownbreaker",
        name = "Crownbreaker",
        category = "Attack",
        recipe = {
            ingredients = { { id = "cp254-duelists-edge", count = 1 }, { id = "cp254-blade", count = 1 } },
            fee_gold = 30,
            total_gold = 120,
        },
        effects = {
            weapon_damage_per_strike = 4,
            initiated_combat_damage_per_strike = { default = 0, enemy_hero = 1 },
            critical_hit_chance_pp = 35,
        },
        effect_text = "+4 weapon damage per strike, or +5 when initiating against enemy heroes;"
            .. " +35% critical hit chance per strike.",
    },
    {
        id = "cp254-siege-bow",
        name = "Siege Bow",
        category = "Attack",
        recipe = {
            ingredients = { { id = "cp254-hunters-bow", count = 1 }, { id = "cp254-iron-rivet", count = 1 } },
            fee_gold = 20,
            total_gold = 50,
        },
        effects = {
            vision_hexes = 1,
            max_hp = 4,
            weapon_damage_per_strike = 1,
            initiated_combat_damage_per_strike = { default = 0, enemy_creep = 2 },
        },
        effect_text = "+1 vision hex; +4 maximum HP; +1 weapon damage per strike, or +3 when initiating against enemy creeps.",
    },
    {
        id = "cp254-harrier-bow",
        name = "Harrier Bow",
        category = "Attack",
        recipe = {
            ingredients = { { id = "cp254-hunters-bow", count = 1 }, { id = "cp254-keen-fang", count = 1 } },
            fee_gold = 18,
            total_gold = 60,
        },
        effects = {
            vision_hexes = 1,
            critical_hit_chance_pp = 15,
            initiated_hit_chance = { bonus_pp = 5, ceiling_pct = 90 },
            post_combat_moves_on_kill = 4,
        },
        effect_text = "+1 vision hex; +15% critical hit chance per strike."
            .. " When initiating combat, add up to 5 percentage points to hit chance, up to 90%."
            .. " After a kill during your attack, set remaining moves to 4, subject to movement limits. Kite and Momentum take priority.",
    },
    {
        id = "cp254-frostbite-bow",
        name = "Frostbite Bow",
        category = "Utility",
        recipe = {
            ingredients = { { id = "cp254-hunters-bow", count = 1 }, { id = "cp254-ward-bead", count = 1 } },
            fee_gold = 28,
            total_gold = 58,
        },
        effects = {
            vision_hexes = 1,
            resistance_pp = { fire = 6, cold = 6, arcane = 6 },
            initiated_hit_control = "slow",
        },
        effect_text = "+1 vision hex; +6% magical resistance."
            .. " Slow: When initiating combat against heroes and creeps, hits halve movement and weapon damage"
            .. " through the target's next turn. When Slow ends, the target gains one turn of Slow immunity.",
    },
    {
        id = "cp254-menders-staff",
        name = "Mender's Staff",
        category = "Utility",
        recipe = {
            ingredients = { { id = "cp254-oak-staff", count = 1 }, { id = "cp254-field-dressing", count = 1 } },
            fee_gold = 20,
            total_gold = 50,
        },
        effects = {
            resistance_pp = { fire = 6, cold = 6, arcane = 6 },
            max_hp = 4,
            safe_recovery_hp_per_turn = 2,
            adjacent_ally_healing = { hp = 4, cleanse_burn = true },
        },
        effect_text = "+6% magical resistance; +4 maximum HP; +2 safe recovery HP/turn."
            .. " At the start of your turn, adjacent allied heroes and creeps recover 4 HP and lose Burn.",
    },
    {
        id = "cp254-soulleech-staff",
        name = "Soulleech Staff",
        category = "Utility",
        recipe = {
            ingredients = { { id = "cp254-oak-staff", count = 1 }, { id = "cp254-siphon-vial", count = 1 } },
            fee_gold = 22,
            total_gold = 64,
        },
        effects = {
            resistance_pp = { fire = 6, cold = 6, arcane = 6 },
            max_hp = 3,
            weapon_damage_per_strike = 1,
            vampirism_pct = 30,
        },
        effect_text = "+6% magical resistance; +3 maximum HP; +1 weapon damage per strike;"
            .. " 30% vampirism per strike against heroes and creeps. Only the highest vampirism applies.",
    },
    {
        id = "cp254-snare-staff",
        name = "Snare Staff",
        category = "Utility",
        recipe = {
            ingredients = { { id = "cp254-oak-staff", count = 1 }, { id = "cp254-ward-bead", count = 1 } },
            fee_gold = 24,
            total_gold = 54,
        },
        effects = {
            resistance_pp = { fire = 12, cold = 12, arcane = 12 },
            max_hp = 3,
            initiated_hit_control = "pin",
        },
        effect_text = "+12% magical resistance; +3 maximum HP."
            .. " Pin: When initiating combat against heroes and creeps, a hit limits the target to 1 movement point"
            .. " on its next turn. When Pin ends, the target gains one turn of Pin immunity.",
    },
}

local by_id = {}
for _, item in ipairs(items) do
    item.image = "items/" .. item.id .. ".png"
    by_id[item.id] = item
end

return { items = items, by_id = by_id }
