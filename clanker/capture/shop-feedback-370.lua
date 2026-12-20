-- Only loaded in the private #370 capture profile.
local actions, units, tag = wesnoth.wml_actions, wesnoth.units, wml.tag
local ui = wesnoth.interface
local root = "~add-ons/wesnoth-crownstone/lua/"
local shop = wesnoth.dofile(root .. "shop.lua")
local effects = wesnoth.dofile(root .. "shop_effects.lua")
local progression = wesnoth.dofile(root .. "hero_progression.lua")
local auras = wesnoth.dofile(root .. "combat_auras.lua")
local combat = wesnoth.require(root .. "hero_combat.lua")
local hero, target, distant, full, mode
local function log(text) std_print("SHOP370 " .. text) end

local function hero_at(kind, side, x, y, leader)
    local unit = units.create { type = "CP_Hero_" .. kind, side = side, canrecruit = leader,
        random_traits = false, facing = side == 1 and "n" or "s" }
    unit.variables.cp_hero = true
    progression.initialize(unit, true)
    units.to_map(unit, x, y)
    return unit
end

local function creep_at(x, y)
    local unit = units.create { type = "CP_SW_Creep_1", side = 1, random_traits = false }
    unit.variables.cp_lane = "north"
    units.to_map(unit, x, y)
    auras.attach(unit)
    return unit
end

local function seed_burn(unit)
    local vars = unit.variables
    vars.cp_burn_previous_halo = unit.halo or ""
    vars.cp_burn_turns = 2
    vars.cp_burn_damage = 2
    unit.halo = combat.BURN_HALO
end

local function buy(unit, id)
    local ok, reason = shop.apply(unit.id, "cp254-" .. id)
    assert(ok, id .. ": " .. tostring(reason))
    effects.refresh(unit)
end

local function view(unit)
    ui.scroll_to_hex(16, 24, false, true)
    units.select(unit, false, false)
    actions.redraw { clear_shroud = false }
end

local function hp(label, unit, expected)
    assert(unit.hitpoints == expected, label .. ": expected " .. expected .. ", got " .. unit.hitpoints)
    log(label .. " " .. unit.hitpoints .. "/" .. unit.max_hitpoints .. " HP")
end

local function attack(unit, enemy)
    -- Isolate a guaranteed hit without altering damage, RNG for criticals, or animations.
    unit:add_modification("object", { id = "cp_capture_shop_hit",
        tag.effect { apply_to = "attack", set_attacks = 1,
            tag.set_specials { mode = "append", tag.chance_to_hit { add = 100 } },
        },
    })
    unit.attacks_left = 1
    wesnoth.sync.invoke_command("attack", { weapon = 0, defender_weapon = -1,
        tag.source { x = unit.x, y = unit.y }, tag.destination { x = enemy.x, y = enemy.y },
    })
end

function actions.cp_shop_feedback_capture_setup(cfg)
    mode = cfg.mode
    for _, unit in ipairs(units.find_on_map {}) do unit:erase() end
    -- Keep both combatants and all recovery recipients visible in the proof.
    for side = 1, 2 do
        wesnoth.sides[side].fog = false
        wesnoth.sides[side].shroud = false
    end
    local fountain = wesnoth.current.map.special_locations.sw_fountain
    hero = hero_at("Vanguard", 1, fountain[1], fountain[2], true)
    wesnoth.sides[1].gold = 500
    if mode == "heal" then
        buy(hero, "menders-staff")
    elseif mode == "status" then
        buy(hero, "snare-staff")
        buy(hero, "breaker-blade")
        buy(hero, "frostbite-bow")
    else
        assert(mode == "strike")
        buy(hero, "crimson-blade")
        buy(hero, "crownbreaker")
    end
    units.extract(hero)
    units.to_map(hero, 16, 24)
    if mode == "heal" then
        target, distant = creep_at(16, 23), creep_at(16, 21)
        hero.hitpoints = hero.max_hitpoints - 10
        -- The staff offers 4 HP to this recipient, which can accept only 2.
        target.hitpoints = target.max_hitpoints - 2
        distant.hitpoints = distant.max_hitpoints - 5
        local hex = wesnoth.map.get_direction(hero.x, hero.y, "se")
        full = creep_at(hex.x, hex.y)
        seed_burn(target)
        seed_burn(full)
        log("before recovery: both adjacent creeps have Burn")
        hp("before recovery: second adjacent", full, full.max_hitpoints)
        hp("before recovery: owner", hero, hero.max_hitpoints - 10)
        hp("before recovery: adjacent", target, target.max_hitpoints - 2)
        hp("before recovery: distant", distant, distant.max_hitpoints - 5)
    else
        if mode == "status" then
            target = hero_at("Frostcaller", 2, 16, 23, false)
        else
            -- No melee reply. Enough HP to survive the base strike and its critical bonus.
            target = units.create { type = "CP_SW_Ranged_2", side = 2, random_traits = false }
            target.variables.cp_lane = "north"
            units.to_map(target, 16, 23)
            hero.hitpoints = hero.max_hitpoints - 1
            hero.variables.cp_took_damage = true -- Prevent start-of-turn recovery before the strike.
        end
    end
    view(hero)
    log("READY")
    ui.delay(1900)
end

function actions.cp_shop_feedback_capture_refresh()
    if not hero or wesnoth.current.turn ~= 2 then return end
    if wesnoth.current.side == 1 then
        if mode == "heal" then
            hp("safe recovery: base 1 + item 2", hero, hero.max_hitpoints - 7)
            hp("adjacent healing: offered 4, effective 2", target, target.max_hitpoints)
            hp("outside adjacency: unchanged", distant, distant.max_hitpoints - 5)
            hp("second adjacent: cleansed at full HP", full, full.max_hitpoints)
            for _, unit in ipairs { target, full } do
                assert(not unit.variables.cp_burn_turns and unit.halo ~= combat.BURN_HALO)
            end
            log("both adjacent Burn flags and halos removed before the Burn tick")
        else
            local before, start_hp = target.hitpoints, hero.hitpoints
            log("attacker feedback visible=" .. tostring(combat.item_feedback_visible(hero)))
            local sound = actions.sound
            actions.sound = function(cfg)
                log("production sound request: " .. cfg.name)
                return sound(cfg)
            end
            attack(hero, target)
            actions.sound = sound
            assert(target.valid == "map" and target.hitpoints < before, "Expected a surviving, hit defender")
            log("target damage " .. (before - target.hitpoints))
            if mode == "strike" then
                assert(start_hp == hero.max_hitpoints - 1, "Expected one missing HP before drain")
                hp("native drain: effective +1", hero, hero.max_hitpoints)
            else
                local vars = target.variables
                assert(vars.cp_shop_pin_turn and vars.cp_shop_daze_turn and vars.cp_shop_slow_turn)
                assert(target.status.slowed)
                log("Pin, Daze, and native Slow applied")
                view(target)
                ui.delay(650)
                log("SIDEBAR")
                ui.delay(1900)
                log("INSPECT")
                wesnoth.dofile(root .. "inspect_unit.lua").show(target, shop)
            end
        end
        if mode ~= "status" then
            ui.delay(1200)
            log("PASS")
            ui.delay(8000)
        end
    elseif mode == "status" and wesnoth.current.side == 2 then
        assert(target.moves == 1 and target.attacks_left == 0 and target.status.slowed)
        log("PASS target turn: 1 move, 0 attacks, still slowed")
        ui.delay(8000)
    end
end
