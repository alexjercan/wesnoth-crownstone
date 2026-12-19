-- Approved card order and item IDs from clanker/game-design.html#items.
-- Effects are per-item base bonuses. Only entries with stack_duplicates
-- contribute their bonuses more than once for the same item ID.
-- resistance_pp applies to combat damage only, not tower aura damage.
-- safe_recovery_hp_per_turn applies only during normal out-of-combat recovery.
-- Initiated combat damage uses the matching target value instead of default.
-- Image paths are relative to the add-on's images/ directory.
local items = {
    {
        id = "wooden-shield",
        stack_duplicates = true,
        name = "Wooden Shield",
        category = "Defense",
        purchase_gold = 20,
        effects = { resistance_pp = { blade = 6, pierce = 6 } },
        effect_text = "+6 pp blade and pierce resistance.",
    },
    {
        id = "iron-rivet",
        stack_duplicates = true,
        name = "Iron Rivet",
        category = "Defense",
        purchase_gold = 10,
        effects = { max_hp = 3 },
        effect_text = "+3 maximum HP.",
    },
    {
        id = "ward-bead",
        stack_duplicates = true,
        name = "Ward Bead",
        category = "Defense",
        purchase_gold = 15,
        effects = { resistance_pp = { fire = 5, cold = 5 } },
        effect_text = "+5 pp fire and cold resistance.",
    },
    {
        id = "whetstone",
        name = "Whetstone",
        category = "Attack",
        purchase_gold = 20,
        effects = { initiated_combat_damage_per_strike = { default = 1 } },
        effect_text = "+1 weapon damage per strike when you initiate combat.",
    },
    {
        id = "hunters-cord",
        name = "Hunter's Cord",
        category = "Attack",
        purchase_gold = 15,
        effects = { initiated_combat_damage_per_strike = { default = 0, enemy_creep = 1 } },
        effect_text = "+1 weapon damage per strike when you initiate combat against an enemy creep.",
    },
    {
        id = "field-dressing",
        stack_duplicates = true,
        name = "Field Dressing",
        category = "Utility",
        purchase_gold = 15,
        effects = { safe_recovery_hp_per_turn = 1 },
        effect_text = "Recover +1 extra HP on turns you regenerate out of combat (outside the Fountain).",
    },
    {
        id = "scout-lens",
        name = "Scout Lens",
        category = "Utility",
        purchase_gold = 20,
        effects = { vision_hexes = 1 },
        effect_text = "+1 vision hex.",
    },
    {
        id = "reinforced-shield",
        name = "Reinforced Shield",
        category = "Defense",
        recipe = {
            ingredients = { { id = "wooden-shield", count = 1 }, { id = "iron-rivet", count = 1 } },
            fee_gold = 5,
            total_gold = 35,
        },
        effects = { resistance_pp = { blade = 10, pierce = 10 }, max_hp = 4 },
        effect_text = "+10 pp blade and pierce resistance; +4 maximum HP.",
    },
    {
        id = "spellguard-shield",
        name = "Spellguard Shield",
        category = "Defense",
        recipe = {
            ingredients = { { id = "wooden-shield", count = 1 }, { id = "ward-bead", count = 1 } },
            fee_gold = 10,
            total_gold = 45,
        },
        effects = { resistance_pp = { blade = 6, pierce = 6, fire = 12, cold = 12 } },
        effect_text = "+6 pp blade and pierce resistance; +12 pp fire and cold resistance.",
    },
    {
        id = "bastion-shield",
        name = "Bastion Shield",
        category = "Defense",
        recipe = {
            ingredients = { { id = "reinforced-shield", count = 1 }, { id = "ward-bead", count = 1 } },
            fee_gold = 15,
            total_gold = 65,
        },
        effects = { resistance_pp = { blade = 12, pierce = 12, fire = 6, cold = 6 }, max_hp = 6 },
        effect_text = "+12 pp blade and pierce resistance; +6 pp fire and cold resistance; +6 maximum HP.",
    },
    {
        id = "militia-edge",
        name = "Militia Edge",
        category = "Attack",
        recipe = {
            ingredients = { { id = "whetstone", count = 1 }, { id = "hunters-cord", count = 1 } },
            fee_gold = 10,
            total_gold = 45,
        },
        effects = { initiated_combat_damage_per_strike = { default = 2, enemy_creep = 3 } },
        effect_text = "When you initiate combat, gain +2 weapon damage per strike, or +3 against enemy creeps.",
    },
    {
        id = "dueling-edge",
        name = "Dueling Edge",
        category = "Attack",
        recipe = {
            ingredients = { { id = "whetstone", count = 1 }, { id = "scout-lens", count = 1 } },
            fee_gold = 10,
            total_gold = 50,
        },
        effects = {
            vision_hexes = 1,
            initiated_combat_damage_per_strike = { default = 1, enemy_hero = 3 },
        },
        effect_text = "+1 vision hex. When you initiate combat, gain +1 weapon damage per strike, or +3 against enemy heroes.",
    },
    {
        id = "field-satchel",
        name = "Field Satchel",
        category = "Utility",
        recipe = {
            ingredients = { { id = "field-dressing", count = 1 }, { id = "iron-rivet", count = 1 } },
            fee_gold = 10,
            total_gold = 35,
        },
        effects = { max_hp = 5, safe_recovery_hp_per_turn = 2 },
        effect_text = "+5 maximum HP. Recover +2 extra HP on turns you regenerate out of combat (outside the Fountain).",
    },
    {
        id = "scout-kit",
        name = "Scout Kit",
        category = "Utility",
        recipe = {
            ingredients = { { id = "scout-lens", count = 1 }, { id = "field-dressing", count = 1 } },
            fee_gold = 10,
            total_gold = 45,
        },
        effects = { vision_hexes = 2, safe_recovery_hp_per_turn = 1 },
        effect_text = "+2 vision hexes. Recover +1 extra HP on turns you regenerate out of combat (outside the Fountain).",
    },
    {
        id = "wayfinder-kit",
        name = "Wayfinder Kit",
        category = "Utility",
        recipe = {
            ingredients = { { id = "scout-kit", count = 1 }, { id = "iron-rivet", count = 1 } },
            fee_gold = 10,
            total_gold = 65,
        },
        effects = { vision_hexes = 2, movement_points = 1, max_hp = 5, safe_recovery_hp_per_turn = 1 },
        effect_text = "+2 vision hexes, +1 movement point, and +5 maximum HP. Recover +1 extra HP on turns you regenerate out of combat (outside the Fountain).",
    },
}

local by_id = {}
for _, item in ipairs(items) do
    item.image = "items/" .. item.id .. ".png"
    by_id[item.id] = item
end

return { items = items, by_id = by_id }
