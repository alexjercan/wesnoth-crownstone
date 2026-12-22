-- Approved card order, prices and effects from clanker/game-design.html#items.
-- IDs use cp254- so that IDs from older saves cannot resolve to new items.
--
-- Effects are bonuses of one copy. Duplicate copies add only the effects that
-- `stacks` names. Different items always add, except that boots share the
-- highest movement_points and vampirism uses the highest value.
-- physical = blade, pierce and impact weapons; magical = fire, cold and arcane.
-- Resistance is in percentage points.
local function physical(pp) return { blade = pp, pierce = pp, impact = pp } end
local function magical(pp) return { fire = pp, cold = pp, arcane = pp } end
local function all(pp) return { blade = pp, pierce = pp, impact = pp, fire = pp, cold = pp, arcane = pp } end

local function item(id, name, category, price, effects, stacks)
    return { id = "cp254-" .. id, name = name, category = category, purchase_gold = price, effects = effects, stacks = stacks }
end

-- ingredients: { id, count } pairs. total is the full price of the finished item.
local function recipe(id, name, category, total, fee, ingredients, effects, stacks)
    local list = {}
    for i, entry in ipairs(ingredients) do list[i] = { id = "cp254-" .. entry[1], count = entry[2] or 1 } end
    return { id = "cp254-" .. id, name = name, category = category, effects = effects, stacks = stacks,
        recipe = { ingredients = list, fee_gold = fee, total_gold = total } }
end

local items = {
    -- Components
    item("marching-boots", "Marching Boots", "Utility", 20, { movement_points = 1, vision_hexes = 1 }),
    item("wooden-shield", "Wooden Shield", "Defense", 20, { resistance_pp = physical(10), max_hp = 3 }, { max_hp = true }),
    item("blade", "Blade", "Attack", 24, { weapon_damage = { physical = 2 } }, { weapon_damage = true }),
    item("hunters-bow", "Hunter's Bow", "Attack", 20, { creep_damage = 2, vision_hexes = 1 }, { creep_damage = true }),
    item("oak-staff", "Oak Staff", "Attack", 24, { weapon_damage = { magical = 2 } }, { weapon_damage = true }),
    item("iron-rivet", "Iron Rivet", "Defense", 10, { max_hp = 3 }, { max_hp = true }),
    item("padded-vest", "Padded Vest", "Defense", 16, { resistance_pp = physical(6), max_hp = 2, hp_regen = 1 }, { max_hp = true }),
    item("cloak", "Cloak", "Defense", 16, { resistance_pp = magical(6), max_hp = 2, hp_regen = 1 }, { max_hp = true }),
    item("keen-fang", "Keen Fang", "Attack", 32, { crit = { any = 10 } }, { crit = true }),
    item("siphon-vial", "Siphon Vial", "Utility", 32, { vampirism = { any = 15 } }),
    item("field-dressing", "Field Dressing", "Utility", 10, { hp_regen = 1 }, { hp_regen = true }),
    item("iron-orb", "Iron Orb", "Defense", 10, { resistance_pp = physical(5) }),
    item("aether-orb", "Aether Orb", "Defense", 10, { resistance_pp = magical(5) }),
    item("scouts-lens", "Scout's Lens", "Utility", 10, { vision_hexes = 1 }),

    -- Boots, shields, cloaks and support
    recipe("aegis-orb", "Aegis Orb", "Defense", 26, 6, { { "iron-orb" }, { "aether-orb" } }, { resistance_pp = all(5) }),
    recipe("healing-charm", "Healing Charm", "Utility", 26, 6, { { "field-dressing", 2 } },
        { hp_regen = 1, ally_heal = { hp = 1 } }, { hp_regen = true, ally_heal = true }),
    recipe("wayfinder-boots", "Wayfinder Boots", "Utility", 50, 10, { { "marching-boots" }, { "field-dressing", 2 } },
        { movement_points = 1, vision_hexes = 1, hp_regen = 2 }),
    recipe("ironclad-greaves", "Ironclad Greaves", "Defense", 52, 12, { { "marching-boots" }, { "iron-rivet", 2 } },
        { movement_points = 1, vision_hexes = 1, max_hp = 10 }),
    recipe("fleetstep-boots", "Fleetstep Boots", "Utility", 56, 26, { { "marching-boots" }, { "scouts-lens" } },
        { movement_points = 2, vision_hexes = 2 }),
    recipe("wardwalker-boots", "Wardwalker Boots", "Defense", 62, 16, { { "marching-boots" }, { "aegis-orb" } },
        { movement_points = 1, vision_hexes = 1, resistance_pp = all(10) }),
    recipe("bulwark-shield", "Bulwark Shield", "Defense", 52, 12, { { "wooden-shield" }, { "iron-rivet" }, { "iron-orb" } },
        { resistance_pp = physical(15), max_hp = 7 }),
    recipe("spellguard-cloak", "Spellguard Cloak", "Defense", 52, 16, { { "cloak" }, { "iron-rivet" }, { "aether-orb" } },
        { resistance_pp = magical(15), max_hp = 7, hp_regen = 1 }),
    recipe("bastion-shield", "Bastion Shield", "Defense", 90, 12, { { "bulwark-shield" }, { "iron-orb" }, { "padded-vest" } },
        { resistance_pp = physical(20), max_hp = 7, hp_regen = 2 }),
    recipe("banner-buckler", "Banner Buckler", "Utility", 66, 10, { { "wooden-shield" }, { "healing-charm" }, { "iron-rivet" } },
        { resistance_pp = physical(10), max_hp = 4, hp_regen = 2, ally_heal = { hp = 2 } }),

    -- Swords
    recipe("breaker-blade", "Breaker Blade", "Attack", 68, 18, { { "blade" }, { "iron-rivet" }, { "padded-vest" } },
        { weapon_damage = { physical = 2 }, max_hp = 3, resistance_pp = physical(8), hp_regen = 1,
            control = { kind = "daze", weapon = "physical" } }),
    recipe("duelists-edge", "Duelist's Edge", "Attack", 86, 20, { { "blade" }, { "iron-rivet" }, { "keen-fang" } },
        { weapon_damage = { physical = 2 }, max_hp = 3, crit = { physical = 20 } }),
    recipe("crimson-blade", "Crimson Blade", "Attack", 86, 20, { { "blade" }, { "iron-rivet" }, { "siphon-vial" } },
        { weapon_damage = { physical = 2 }, max_hp = 3, vampirism = { physical = 25 } }),
    recipe("twinfang-blade", "Twinfang Blade", "Attack", 76, 18, { { "blade", 2 }, { "iron-rivet" } },
        { weapon_damage = { physical = 1 }, strikes = { physical = 1 }, max_hp = 3 }),
    recipe("crownbreaker", "Crownbreaker", "Attack", 170, 16, { { "breaker-blade" }, { "duelists-edge" } },
        { weapon_damage = { physical = 3 }, max_hp = 6, resistance_pp = physical(8), hp_regen = 1, crit = { physical = 25 },
            control = { kind = "daze", weapon = "physical" } }),
    recipe("bloodfang-blade", "Bloodfang Blade", "Attack", 188, 16, { { "duelists-edge" }, { "crimson-blade" } },
        { weapon_damage = { physical = 3 }, max_hp = 6, crit = { physical = 25 }, vampirism = { physical = 30 } }),
    recipe("stormfang-blade", "Stormfang Blade", "Attack", 178, 16, { { "twinfang-blade" }, { "duelists-edge" } },
        { weapon_damage = { physical = 3 }, strikes = { physical = 1 }, max_hp = 6, crit = { physical = 25 } }),
    recipe("crimson-reaver", "Crimson Reaver", "Attack", 178, 16, { { "twinfang-blade" }, { "crimson-blade" } },
        { weapon_damage = { physical = 3 }, strikes = { physical = 1 }, max_hp = 6, vampirism = { physical = 30 } }),

    -- Bows
    recipe("harvest-bow", "Harvest Bow", "Attack", 56, 16, { { "hunters-bow" }, { "iron-rivet", 2 } },
        { creep_damage = 2, vision_hexes = 1, max_hp = 6, harvest_cleave = 50 }),
    recipe("bounty-bow", "Bounty Bow", "Utility", 52, 12, { { "hunters-bow" }, { "iron-rivet" }, { "scouts-lens" } },
        { creep_damage = 2, vision_hexes = 2, max_hp = 3, creep_gold = 1 }),
    recipe("slayer-bow", "Slayer Bow", "Attack", 66, 12, { { "hunters-bow" }, { "iron-rivet" }, { "blade" } },
        { creep_damage = 5, vision_hexes = 1, max_hp = 3 }),

    -- Staves
    recipe("frostbite-staff", "Frostbite Staff", "Attack", 68, 18, { { "oak-staff" }, { "cloak" }, { "iron-rivet" } },
        { weapon_damage = { magical = 2 }, resistance_pp = magical(6), max_hp = 5, hp_regen = 1,
            control = { kind = "slow", weapon = "magical" } }),
    recipe("menders-staff", "Mender's Staff", "Utility", 80, 14, { { "oak-staff" }, { "cloak" }, { "healing-charm" } },
        { weapon_damage = { magical = 2 }, resistance_pp = magical(6), max_hp = 4, hp_regen = 2,
            ally_heal = { hp = 4, cleanse = true } }),
    recipe("soulleech-staff", "Soulleech Staff", "Attack", 86, 20, { { "oak-staff" }, { "iron-rivet" }, { "siphon-vial" } },
        { weapon_damage = { magical = 2 }, max_hp = 3, vampirism = { magical = 25 } }),
    recipe("starshard-staff", "Starshard Staff", "Attack", 86, 20, { { "oak-staff" }, { "iron-rivet" }, { "keen-fang" } },
        { weapon_damage = { magical = 2 }, max_hp = 3, crit = { magical = 20 } }),
    recipe("eclipse-staff", "Eclipse Staff", "Attack", 188, 16, { { "starshard-staff" }, { "soulleech-staff" } },
        { weapon_damage = { magical = 3 }, max_hp = 6, crit = { magical = 25 }, vampirism = { magical = 30 } }),
    recipe("snare-staff", "Snare Staff", "Attack", 68, 18, { { "oak-staff" }, { "cloak" }, { "aether-orb" } },
        { weapon_damage = { magical = 2 }, resistance_pp = magical(12), max_hp = 3, hp_regen = 1,
            control = { kind = "pin", weapon = "magical" } }),
}

local CONTROL = {
    daze = "Daze: When you initiate combat with a $weapon weapon, each hit prevents the target from initiating combat"
        .. " on its next turn. Works only against heroes and creeps. Does not stack.",
    slow = "Slow: When you initiate combat with a $weapon weapon, each hit halves the target's movement and weapon damage"
        .. " until the end of its next turn. The target is then immune to Slow for one turn. Works only against heroes and creeps. Does not stack.",
    pin = "Pin: When you initiate combat with a $weapon weapon, each hit limits the target to 1 movement point"
        .. " on its next turn. The target is then immune to Pin for one turn. Works only against heroes and creeps. Does not stack.",
}

-- One source for effects and their text. The shop list splits these sentences.
local function describe(entry)
    local e, bonuses, rules = entry.effects, {}, {}
    local function bonus(text) bonuses[#bonuses + 1] = text end
    local function typed(values, format)
        for _, kind in ipairs { "physical", "magical", "any" } do
            local value = values and values[kind]
            if value then bonus(format:format(value) .. (kind == "any" and "" or " with " .. kind .. " weapons")) end
        end
    end
    typed(e.weapon_damage, "+%d damage per strike")
    typed(e.strikes, "+%d strike per combat")
    if e.creep_damage then bonus(("+%d damage per strike only against creeps"):format(e.creep_damage)) end
    typed(e.crit, "+%d%% critical hit chance per strike")
    typed(e.vampirism, "%d%% vampirism per strike")
    if e.resistance_pp then
        local a, b = e.resistance_pp.blade, e.resistance_pp.fire
        bonus(("+%d%% %sresistance"):format(a or b, a and b and "" or a and "physical " or "magical "))
    end
    if e.max_hp then bonus(("+%d maximum HP"):format(e.max_hp)) end
    if e.movement_points then bonus(("+%d max movement point%s"):format(e.movement_points, e.movement_points > 1 and "s" or "")) end
    if e.vision_hexes then bonus(("+%d vision hex%s"):format(e.vision_hexes, e.vision_hexes > 1 and "es" or "")) end
    if e.creep_gold then bonus(("+%d gold for each creep you kill"):format(e.creep_gold)) end
    if e.hp_regen then bonus(("Recover +%d HP at the start of your turn"):format(e.hp_regen)) end
    if e.ally_heal then
        rules[#rules + 1] = ("Adjacent allied heroes and creeps recover %d HP%s at the start of your turn."):format(
            e.ally_heal.hp, e.ally_heal.cleanse and " and lose all negative effects" or "")
    end
    if e.harvest_cleave then
        rules[#rules + 1] = ("Harvest Cleave: When you attack a creep, each hit also deals %d%% damage to creeps"):format(e.harvest_cleave)
            .. " in the two hexes next to both you and the target."
    end
    if e.control then rules[#rules + 1] = (CONTROL[e.control.kind]:gsub("$weapon", e.control.weapon)) end
    if e.crit then rules[#rules + 1] = "Critical hits work only against heroes and creeps." end
    if e.vampirism then rules[#rules + 1] = "Vampirism works only against heroes and creeps. Only the highest vampirism applies." end
    if e.movement_points then rules[#rules + 1] = "Only the highest movement bonus from boots applies." end
    return table.concat(bonuses, "; ") .. "." .. (rules[1] and " " .. table.concat(rules, " ") or "")
end

local NAMES = { "resistance_pp", "resistance", "vision_hexes", "vision", "hp_regen", "recovery" }

-- Duplicate copies: nil when every effect adds, else the restriction.
local function duplicate_note(entry)
    if not entry.stacks then return "Bonuses from duplicate copies do not stack." end
    local fixed = {}
    for i = 1, #NAMES, 2 do
        if entry.effects[NAMES[i]] and not entry.stacks[NAMES[i]] then fixed[#fixed + 1] = NAMES[i + 1] end
    end
    if #fixed == 0 then return nil end
    local text = table.concat(fixed, " and ")
    return text:sub(1, 1):upper() .. text:sub(2) .. " from duplicate copies " .. (#fixed > 1 and "do" or "does") .. " not stack."
end

local by_id = {}
for _, entry in ipairs(items) do
    entry.image = "items/" .. entry.id .. ".png"
    entry.effect_text = describe(entry)
    entry.duplicate_note = duplicate_note(entry)
    by_id[entry.id] = entry
end

-- Items from older saves become the item that replaced them.
local replaced = {
    ["cp254-ward-bead"] = "cp254-cloak", ["cp254-spellguard-shield"] = "cp254-spellguard-cloak",
    ["cp254-siege-bow"] = "cp254-harvest-bow", ["cp254-harrier-bow"] = "cp254-bounty-bow",
    ["cp254-frostbite-bow"] = "cp254-frostbite-staff",
    ["wooden-shield"] = "cp254-wooden-shield", ["iron-rivet"] = "cp254-iron-rivet", ["ward-bead"] = "cp254-cloak",
    ["whetstone"] = "cp254-blade", ["hunters-cord"] = "cp254-hunters-bow", ["field-dressing"] = "cp254-field-dressing",
    ["scout-lens"] = "cp254-scouts-lens", ["reinforced-shield"] = "cp254-bulwark-shield",
    ["spellguard-shield"] = "cp254-spellguard-cloak", ["bastion-shield"] = "cp254-bastion-shield",
    ["militia-edge"] = "cp254-breaker-blade", ["dueling-edge"] = "cp254-duelists-edge",
    ["field-satchel"] = "cp254-healing-charm", ["scout-kit"] = "cp254-marching-boots",
    ["wayfinder-kit"] = "cp254-wayfinder-boots",
}

return { items = items, by_id = by_id, replaced = replaced }
