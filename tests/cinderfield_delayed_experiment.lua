-- Isolated Cinderfield delayed-eruption experiment fixture for todo #447.
-- Loaded only by scripts/run_cinderfield_delayed_experiment.py in a disposable
-- TemporaryDirectory Wesnoth profile; never referenced by public scenarios.

local units, tag, actions = wesnoth.units, wml.tag, wesnoth.wml_actions
local progression = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/hero_progression.lua")
local auras = wesnoth.dofile("~add-ons/wesnoth-crownstone/lua/combat_auras.lua")
local combat = wesnoth.require("~add-ons/wesnoth-crownstone/lua/hero_combat.lua")
local stage_pick = wesnoth.require("~add-ons/wesnoth-crownstone/tests/stage_hero_pick.lua")

local FIELD_KEY = "cp_cinderfields"
local MARKER_NAME = "cp_cinderfield_marker"

local mode, variant = "core", "cinderfield_delayed"
local placed, map_backup = {}, {}
local centers = {}

local function emit(section, key, fields)
    local parts = { "CP_CF", variant, section, key }
    for _, item in ipairs(fields) do
        parts[#parts + 1] = tostring(item[1]) .. "=" .. tostring(item[2])
    end
    wesnoth.log("warn", table.concat(parts, "|"))
end

local function marker_info(x, y)
    local count, fog_safe, no_halo, image = 0, true, true, ""
    for _, item in ipairs(wesnoth.interface.get_items(x, y)) do
        if item.name == MARKER_NAME then
            count = count + 1
            if item.visible_in_fog ~= false then fog_safe = false end
            if item.halo then no_halo = false end
            image = tostring(item.image or "")
        end
    end
    return count, fog_safe, no_halo, image
end

local function field_count_at(x, y)
    local count = 0
    for _, field in ipairs(wml.array_access.get(FIELD_KEY)) do
        if field.x == x and field.y == y then count = count + 1 end
    end
    return count
end

local function clear_all_fields()
    local fields = wml.array_access.get(FIELD_KEY)
    wml.array_access.set(FIELD_KEY, {})
    for _, field in ipairs(fields) do
        wesnoth.interface.remove_item(field.x, field.y, MARKER_NAME)
    end
end

local function set_terrain(hex, terrain)
    local map = wesnoth.current.map
    local key = hex.x .. ":" .. hex.y
    if not map_backup[key] then map_backup[key] = { hex = hex, terrain = map[hex] } end
    map[hex] = terrain
end

local function restore_terrain()
    local map = wesnoth.current.map
    for _, entry in pairs(map_backup) do map[entry.hex] = entry.terrain end
    map_backup = {}
end

local function find_free_centers(needed, radius)
    local map = wesnoth.current.map
    local found = {}
    for x = radius + 2, map.playable_width - radius - 2 do
        for y = radius + 2, map.playable_height - radius - 2 do
            if not units.find_on_map { tag.filter_location { x = x, y = y, radius = radius } }[1] then
                local far_enough = true
                for _, other in ipairs(found) do
                    if wesnoth.map.distance_between(x, y, other.x, other.y) < 2 * radius + 2 then
                        far_enough = false
                        break
                    end
                end
                if far_enough then
                    found[#found + 1] = { x = x, y = y }
                    if #found >= needed then return found end
                end
            end
        end
    end
    error("Could not find " .. needed .. " free areas for Cinderfield experiment")
end

local function offset(origin, ...)
    local hex = { x = origin.x, y = origin.y }
    for _, dir in ipairs { ... } do
        local next_hex = wesnoth.map.get_direction(hex.x, hex.y, dir)
        hex = { x = next_hex.x, y = next_hex.y }
    end
    return hex
end

local function spawn(name, side, hex, kind, id)
    assert(not units.get(hex.x, hex.y), "Occupied experiment hex " .. hex.x .. "," .. hex.y)
    local unit = units.create {
        type = name:match("^CP_") and name or ("CP_Hero_" .. name),
        id = id,
        side = side,
        random_traits = false,
    }
    if kind == "creep" then
        unit.variables.cp_lane = "north"
        auras.attach(unit)
    elseif kind == "structure" then
        auras.attach(unit)
    elseif kind ~= "neutral" then
        unit.variables.cp_hero = true
        progression.initialize(unit, true)
    end
    units.to_map(unit, hex.x, hex.y)
    set_terrain(hex, "Gg")
    placed[#placed + 1] = unit
    return unit
end

local function clear_placed()
    for _, unit in ipairs(placed) do
        if unit.valid then unit:erase() end
    end
    placed = {}
    clear_all_fields()
    restore_terrain()
end

local function buy(unit, id, ranks)
    unit.experience = 900
    for _ = 1, ranks do
        stage_pick(progression, unit, id)
        assert(progression.purchase(unit, id), "Cannot purchase " .. id .. " on " .. unit.type)
    end
    unit.experience = 0
end

local function force(unit, hit)
    unit:remove_modifications { id = "cp_cf_force" }
    local change = { id = "cp_cf_force" }
    change[hit and "add" or "sub"] = 100
    unit:add_modification("object", {
        id = "cp_cf_force",
        tag.effect { apply_to = "attack", tag.set_specials { mode = "append", tag.chance_to_hit(change) } },
    })
end

local function do_attack(a, d, defender_weapon)
    a.attacks_left = 1
    local def_w = defender_weapon
    if def_w == nil then
        if d.attacks[1] and a.attacks[1] and d.attacks[1].range == a.attacks[1].range then
            def_w = 0
        else
            def_w = -1
        end
    end
    wesnoth.sync.invoke_command("attack", {
        weapon = 0,
        defender_weapon = def_w,
        tag.source { x = a.x, y = a.y },
        tag.destination { x = d.x, y = d.y },
    })
end

local function do_move(unit, dest)
    unit.moves = math.max(unit.moves, 4)
    wesnoth.sync.invoke_command("move", {
        x = unit.x .. "," .. dest.x,
        y = unit.y .. "," .. dest.y,
    })
end

local function freeze_all_units()
    for _, u in ipairs(units.find_on_map {}) do
        u.moves = 0
        u.attacks_left = 0
    end
end

local function rounded(v) return math.floor(v + 0.5) end

-- ============================================================================
-- MODE 1: CORE (ranks 1..4, fire resistance, miss/retal, cap, entry removal)
-- ============================================================================
local function run_core_checks()
    local c = centers[1]

    -- 1A) Damage ranks 1..4 (2/4/6/8) across fire resistance profiles
    local profiles = {
        { label = "frostcaller_m25", hero = "Frostcaller" },
        { label = "archer_0", hero = "Archer" },
        { label = "pyromancer_p25", hero = "Pyromancer" },
        { label = "pyromancer_ss4_p45", hero = "Pyromancer", spellshield = 4 },
    }
    for _, prof in ipairs(profiles) do
        local pyro = spawn("Pyromancer", 1, c)
        local target = spawn(prof.hero, 2, offset(c, "s"))
        if prof.spellshield then buy(target, "spellshield", prof.spellshield) end
        force(pyro, true)
        force(target, false)
        local fire_res = target:resistance_against("fire", false)
        for rank = 1, 4 do
            buy(pyro, "cinderfield", 1)
            clear_all_fields()
            pyro.variables.cp_cinder_turn = nil
            pyro.hitpoints, target.hitpoints = 400, 400
            do_attack(pyro, target)
            local tx, ty = target.x, target.y
            local mcount, fog_safe, no_halo, img = marker_info(tx, ty)
            local fields = wml.array_access.get(FIELD_KEY)
            assert(#fields == 1 and fields[1].damage == 2 * rank,
                "Expected 1 armed Cinderfield with damage " .. (2 * rank))
            assert(mcount == 1 and fog_safe and no_halo, "Cinderfield marker missing or not fog-safe")
            local hp_before = target.hitpoints
            local expected = rounded(2 * rank * (100 - fire_res) / 100)
            if variant == "cinderfield_delayed" then
                assert(fields[1].erupt_side == 2 and fields[1].erupt_turn == wesnoth.current.turn,
                    "Unexpected delayed eruption schedule")
                combat.end_rework_control(2)
            else
                wesnoth.game_events.fire("enter hex", tx, ty)
            end
            local dmg = hp_before - target.hitpoints
            local post_m, _, _, _ = marker_info(tx, ty)
            assert(dmg == expected, string.format("Rank %d vs %s: got %d, expected %d", rank, prof.label, dmg, expected))
            assert(post_m == 0 and #wml.array_access.get(FIELD_KEY) == 0, "Cinderfield did not clean up after trigger")
            emit("ranks", prof.label .. "_r" .. rank, {
                { "fire_res", fire_res },
                { "raw_dmg", 2 * rank },
                { "actual_dmg", dmg },
                { "expected_dmg", expected },
                { "fog_safe", fog_safe and 1 or 0 },
                { "marker_image", img },
                { "cleaned_up", (post_m == 0 and #wml.array_access.get(FIELD_KEY) == 0) and 1 or 0 },
            })
        end
        clear_placed()
    end

    -- 1B) No landed hit (forced all-miss) and retaliation hit do NOT arm
    local pyro = spawn("Pyromancer", 1, c)
    local target = spawn("Archer", 2, offset(c, "s"))
    buy(pyro, "cinderfield", 4)
    force(pyro, false)
    force(target, false)
    pyro.hitpoints, target.hitpoints = 400, 400
    do_attack(pyro, target)
    local miss_fields = #wml.array_access.get(FIELD_KEY)
    local miss_markers = marker_info(target.x, target.y)
    assert(miss_fields == 0 and miss_markers == 0, "All-miss initiating attack armed Cinderfield")
    emit("arming", "no_landed_hit", {
        { "fields", miss_fields },
        { "markers", miss_markers },
    })

    -- Retaliation: enemy initiates against Pyromancer, Pyromancer lands retaliation hits -> must NOT arm
    force(pyro, true)
    force(target, true)
    pyro.hitpoints, target.hitpoints = 400, 400
    do_attack(target, pyro)
    local retal_fields = #wml.array_access.get(FIELD_KEY)
    local retal_markers = marker_info(target.x, target.y)
    assert(retal_fields == 0 and retal_markers == 0, "Retaliation hit armed Cinderfield")
    emit("arming", "retaliation_no_arm", {
        { "fields", retal_fields },
        { "markers", retal_markers },
    })

    -- 1C) Once-per-caster-turn cap (second initiating attack on same turn does NOT arm a second hex)
    local other = spawn("Vanguard", 2, offset(c, "se"))
    force(other, false)
    pyro.hitpoints, target.hitpoints, other.hitpoints = 400, 400, 400
    do_attack(pyro, target)
    do_attack(pyro, other)
    local cap_fields = wml.array_access.get(FIELD_KEY)
    local m1 = marker_info(target.x, target.y)
    local m2 = marker_info(other.x, other.y)
    assert(#cap_fields == 1 and cap_fields[1].x == target.x and cap_fields[1].y == target.y,
        "Once-per-turn cap failed: armed second hex")
    assert(m1 == 1 and m2 == 0, "Marker count mismatch on once-per-turn cap")
    emit("arming", "once_per_turn_cap", {
        { "fields", #cap_fields },
        { "first_hex_marker", m1 },
        { "second_hex_marker", m2 },
    })

    -- 1D) Entry trigger comparison: another enemy steps onto the marked hex
    target:erase()
    local walker = spawn("Vanguard", 2, offset(c, "s"))
    walker.hitpoints = 400
    local walk_before = walker.hitpoints
    wesnoth.game_events.fire("enter hex", walker.x, walker.y)
    local walk_dmg = walk_before - walker.hitpoints
    local post_walk_fields = #wml.array_access.get(FIELD_KEY)
    local post_walk_markers = marker_info(walker.x, walker.y)
    if variant == "cinderfield_delayed" then
        assert(walk_dmg == 0 and post_walk_fields == 1 and post_walk_markers == 1,
            "Delayed Cinderfield still triggered on enter hex")
    else
        assert(walk_dmg == 8 and post_walk_fields == 0 and post_walk_markers == 0,
            "Baseline Cinderfield did not trigger on enter hex")
    end
    emit("entry_trigger", "enemy_enter_hex", {
        { "entry_dmg", walk_dmg },
        { "fields_after", post_walk_fields },
        { "markers_after", post_walk_markers },
    })
    clear_placed()
end

-- ============================================================================
-- MODE 2: LIFECYCLE (real Wesnoth turn refresh & side turn end across T2..T5)
-- Sides active: 1, 2, 3, 7, 8
-- ============================================================================
local lc = {}

local function setup_lifecycle_t2_s1()
    -- Fixture A: Stay & no double hit (S1 Pyro -> S2 Archer, erupt T2 S2 end)
    local cA = centers[1]
    lc.stay_p = spawn("Pyromancer", 1, cA, nil, "cf_stay_p")
    lc.stay_t = spawn("Archer", 2, offset(cA, "s"), nil, "cf_stay_t")
    buy(lc.stay_p, "cinderfield", 4)
    force(lc.stay_p, true)
    force(lc.stay_t, false)
    lc.stay_p.hitpoints, lc.stay_t.hitpoints = 400, 400
    do_attack(lc.stay_p, lc.stay_t)
    lc.stay_hex = { x = lc.stay_t.x, y = lc.stay_t.y }
    lc.stay_hp_after_attack = lc.stay_t.hitpoints
    lc.stay_t.variables.cp_took_damage = nil

    -- Fixture B: Vacate via real synced move (S1 Pyro -> S2 Archer, erupt T2 S2 end)
    local cB = centers[2]
    lc.vac_p = spawn("Pyromancer", 1, cB, nil, "cf_vac_p")
    lc.vac_t = spawn("Archer", 2, offset(cB, "s"), nil, "cf_vac_t")
    lc.vac_dest = offset(cB, "s", "s")
    set_terrain(lc.vac_dest, "Gg")
    buy(lc.vac_p, "cinderfield", 4)
    force(lc.vac_p, true)
    force(lc.vac_t, false)
    lc.vac_p.hitpoints, lc.vac_t.hitpoints = 400, 400
    do_attack(lc.vac_p, lc.vac_t)
    lc.vac_hex = { x = lc.vac_t.x, y = lc.vac_t.y }
    lc.vac_hp_after_attack = lc.vac_t.hitpoints

    -- Fixture C: Enemy replacement (S1 Pyro -> S2 Archer A; A vacates, S2 Frostcaller B steps in)
    local cC = centers[3]
    lc.rep_p = spawn("Pyromancer", 1, cC, nil, "cf_rep_p")
    lc.rep_a = spawn("Archer", 2, offset(cC, "s"), nil, "cf_rep_a")
    lc.rep_b = spawn("Frostcaller", 2, offset(cC, "s", "se"), nil, "cf_rep_b")
    lc.rep_a_dest = offset(cC, "s", "sw")
    set_terrain(lc.rep_a_dest, "Gg")
    buy(lc.rep_p, "cinderfield", 4)
    force(lc.rep_p, true)
    force(lc.rep_a, false)
    lc.rep_p.hitpoints, lc.rep_a.hitpoints, lc.rep_b.hitpoints = 400, 400, 400
    do_attack(lc.rep_p, lc.rep_a)
    lc.rep_hex = { x = lc.rep_a.x, y = lc.rep_a.y }
    lc.rep_a_hp = lc.rep_a.hitpoints
    lc.rep_b_hp = lc.rep_b.hitpoints

    -- Fixture D: Friendly occupant (S1 Pyro -> S2 Archer; Archer vacates, S1 ally occupies hex)
    local cD = centers[4]
    lc.ally_p = spawn("Pyromancer", 1, cD, nil, "cf_ally_p")
    lc.ally_e = spawn("Archer", 2, offset(cD, "s"), nil, "cf_ally_e")
    lc.ally_dest = offset(cD, "s", "sw")
    set_terrain(lc.ally_dest, "Gg")
    buy(lc.ally_p, "cinderfield", 4)
    force(lc.ally_p, true)
    force(lc.ally_e, false)
    lc.ally_p.hitpoints, lc.ally_e.hitpoints = 400, 400
    do_attack(lc.ally_p, lc.ally_e)
    lc.ally_hex = { x = lc.ally_e.x, y = lc.ally_e.y }
    lc.ally_e_hp = lc.ally_e.hitpoints

    -- Fixture E: Structure occupant (S1 Pyro -> S8 Outer Tower, erupt T2 S8 end)
    local cE = centers[5]
    lc.str_p = spawn("Pyromancer", 1, cE, nil, "cf_str_p")
    lc.str_t = spawn("CP_Outer_Tower", 8, offset(cE, "s"), "structure", "cf_str_t")
    buy(lc.str_p, "cinderfield", 4)
    force(lc.str_p, true)
    force(lc.str_t, false)
    lc.str_p.hitpoints, lc.str_t.hitpoints = 400, 400
    do_attack(lc.str_p, lc.str_t)
    lc.str_hex = { x = lc.str_t.x, y = lc.str_t.y }
    lc.str_hp_after_attack = lc.str_t.hitpoints
end

local function setup_lifecycle_t2_s2()
    -- Fixture F: Round wrap (S2 Pyro -> S1 Archer on T2 S2; S1 already acted on T2, so erupt T3 S1 end)
    local cF = centers[6]
    lc.wrap_p = spawn("Pyromancer", 2, cF, nil, "cf_wrap_p")
    lc.wrap_t = spawn("Archer", 1, offset(cF, "s"), nil, "cf_wrap_t")
    buy(lc.wrap_p, "cinderfield", 4)
    force(lc.wrap_p, true)
    force(lc.wrap_t, false)
    lc.wrap_p.hitpoints, lc.wrap_t.hitpoints = 400, 400
    do_attack(lc.wrap_p, lc.wrap_t)
    lc.wrap_hex = { x = lc.wrap_t.x, y = lc.wrap_t.y }
    lc.wrap_hp = lc.wrap_t.hitpoints

    -- Fixture G: Same-round creep (S2 Pyro -> S7 SW Creep on T2 S2; 7 > 2 so erupt T2 S7 end)
    local cG = centers[7]
    lc.creep_p = spawn("Pyromancer", 2, cG, nil, "cf_creep_p")
    lc.creep_t = spawn("CP_SW_Creep_0", 7, offset(cG, "s"), "creep", "cf_creep_t")
    buy(lc.creep_p, "cinderfield", 4)
    force(lc.creep_p, true)
    force(lc.creep_t, false)
    lc.creep_p.hitpoints, lc.creep_t.hitpoints = 400, 400
    do_attack(lc.creep_p, lc.creep_t)
    lc.creep_hex = { x = lc.creep_t.x, y = lc.creep_t.y }
    lc.creep_hp = lc.creep_t.hitpoints
end

local function setup_lifecycle_t2_s3()
    -- Fixture H: 2v2 wrap (S3 Pyro -> S2 Archer on T2 S3; 2 < 3 so erupt T3 S2 end)
    local cH = centers[8]
    lc.wrap3_p = spawn("Pyromancer", 3, cH, nil, "cf_wrap3_p")
    lc.wrap3_t = spawn("Archer", 2, offset(cH, "s"), nil, "cf_wrap3_t")
    buy(lc.wrap3_p, "cinderfield", 4)
    force(lc.wrap3_p, true)
    force(lc.wrap3_t, false)
    lc.wrap3_p.hitpoints, lc.wrap3_t.hitpoints = 400, 400
    do_attack(lc.wrap3_p, lc.wrap3_t)
    lc.wrap3_hex = { x = lc.wrap3_t.x, y = lc.wrap3_t.y }
    lc.wrap3_hp = lc.wrap3_t.hitpoints
end

local function lifecycle_refresh(side, turn)
    if turn == 2 and side == 1 then
        setup_lifecycle_t2_s1()
        freeze_all_units()
    elseif turn == 2 and side == 2 then
        -- Verify stay fixture is still armed at start of S2's actionable turn
        local m_stay = marker_info(lc.stay_hex.x, lc.stay_hex.y)
        assert(m_stay == 1 and lc.stay_t.hitpoints == lc.stay_hp_after_attack,
            "Stay Cinderfield triggered before S2's actionable turn")

        -- Fixture B: Vacate via real synced move
        do_move(lc.vac_t, lc.vac_dest)
        assert(lc.vac_t.x == lc.vac_dest.x and lc.vac_t.y == lc.vac_dest.y, "Vacate move failed")

        -- Fixture C: Enemy replacement (A leaves, B enters marked hex)
        do_move(lc.rep_a, lc.rep_a_dest)
        do_move(lc.rep_b, lc.rep_hex)
        assert(lc.rep_b.x == lc.rep_hex.x and lc.rep_b.y == lc.rep_hex.y, "Replacement move failed")
        lc.rep_b_entry_dmg = lc.rep_b_hp - lc.rep_b.hitpoints

        -- Fixture D: Enemy vacates and S1 ally occupies hex before S2 turn end
        do_move(lc.ally_e, lc.ally_dest)
        lc.ally_u = spawn("Vanguard", 1, lc.ally_hex, nil, "cf_ally_u")
        lc.ally_u.hitpoints = 400
        lc.ally_u_hp = lc.ally_u.hitpoints

        -- Setup F (round wrap) and G (same-round creep) on S2's turn
        setup_lifecycle_t2_s2()
        freeze_all_units()
    elseif turn == 2 and side == 3 then
        -- Fixture F (S2->S1) must still be armed on T2 S3
        assert(marker_info(lc.wrap_hex.x, lc.wrap_hex.y) == 1, "Wrap field expired early on T2 S3")
        setup_lifecycle_t2_s3()
        freeze_all_units()
    elseif turn == 3 and side == 1 then
        -- Fixture F (S2->S1) must still be armed at start of T3 S1 (S1's actionable turn!)
        local m_wrap = marker_info(lc.wrap_hex.x, lc.wrap_hex.y)
        assert(m_wrap == 1 and lc.wrap_t.hitpoints == lc.wrap_hp,
            "Round-wrap Cinderfield did not wait for T3 S1 actionable turn")
        -- Also verify repeat arming on next turn (T3 S1): stay_p can arm a new hex on T3
        local next_target = spawn("Archer", 2, offset(centers[1], "ne"), nil, "cf_repeat_t")
        force(next_target, false)
        lc.stay_p.hitpoints, next_target.hitpoints = 400, 400
        do_attack(lc.stay_p, next_target)
        local m_rep = marker_info(next_target.x, next_target.y)
        assert(m_rep == 1, "Pyromancer could not arm a fresh Cinderfield on next turn (T3)")
        emit("arming", "next_turn_rearm", {
            { "turn", turn },
            { "marker_present", m_rep },
            { "fields_on_hex", field_count_at(next_target.x, next_target.y) },
        })
        lc.repeat_t = next_target
        lc.repeat_hp = next_target.hitpoints
        lc.repeat_hex = { x = next_target.x, y = next_target.y }
        freeze_all_units()
    elseif turn == 3 and side == 2 then
        -- Fixture H (S3->S2) must still be armed at start of T3 S2 (S2's actionable turn!)
        local m_wrap3 = marker_info(lc.wrap3_hex.x, lc.wrap3_hex.y)
        assert(m_wrap3 == 1 and lc.wrap3_t.hitpoints == lc.wrap3_hp,
            "2v2 wrap Cinderfield (S3->S2) did not wait for T3 S2 actionable turn")
        freeze_all_units()
    else
        freeze_all_units()
    end
end

local function lifecycle_end_turn(side, turn)
    if turn == 2 and side == 2 then
        -- Check A (Stay)
        local stay_dmg = lc.stay_hp_after_attack - lc.stay_t.hitpoints
        local stay_m = marker_info(lc.stay_hex.x, lc.stay_hex.y)
        local stay_took = lc.stay_t.variables.cp_took_damage and 1 or 0
        if variant == "cinderfield_delayed" then
            assert(stay_dmg == 8 and stay_m == 0 and stay_took == 1,
                string.format("Stay failed: dmg=%d m=%d took=%d", stay_dmg, stay_m, stay_took))
        else
            assert(stay_dmg == 0 and stay_m == 1, "Baseline stay unexpectedly damaged stationary target")
        end
        emit("lifecycle", "stay_t2_s2", {
            { "erupt_dmg", stay_dmg },
            { "marker_after", stay_m },
            { "took_damage_flag", stay_took },
        })
        lc.stay_hp_post_t2 = lc.stay_t.hitpoints

        -- Check B (Vacate)
        local vac_dmg = lc.vac_hp_after_attack - lc.vac_t.hitpoints
        local vac_m = marker_info(lc.vac_hex.x, lc.vac_hex.y)
        if variant == "cinderfield_delayed" then
            assert(vac_dmg == 0 and vac_m == 0, "Vacate failed: dmg=" .. vac_dmg .. " m=" .. vac_m)
        end
        emit("lifecycle", "vacate_t2_s2", {
            { "erupt_dmg", vac_dmg },
            { "marker_after", vac_m },
        })

        -- Check C (Enemy replacement: Frostcaller -25% fire -> 10 dmg)
        local rep_a_dmg = lc.rep_a_hp - lc.rep_a.hitpoints
        local rep_b_total = lc.rep_b_hp - lc.rep_b.hitpoints
        local rep_b_erupt = rep_b_total - (lc.rep_b_entry_dmg or 0)
        local rep_m = marker_info(lc.rep_hex.x, lc.rep_hex.y)
        if variant == "cinderfield_delayed" then
            assert(rep_a_dmg == 0 and lc.rep_b_entry_dmg == 0 and rep_b_erupt == 10 and rep_m == 0,
                string.format("Replacement failed: a=%d entry=%d erupt=%d m=%d",
                    rep_a_dmg, lc.rep_b_entry_dmg, rep_b_erupt, rep_m))
        else
            assert(rep_a_dmg == 0 and lc.rep_b_entry_dmg == 10 and rep_b_erupt == 0 and rep_m == 0,
                "Baseline replacement did not trigger on entry")
        end
        emit("lifecycle", "replacement_t2_s2", {
            { "orig_a_dmg", rep_a_dmg },
            { "rep_b_entry_dmg", lc.rep_b_entry_dmg },
            { "rep_b_erupt_dmg", rep_b_erupt },
            { "marker_after", rep_m },
        })

        -- Check D (Friendly occupant)
        local ally_dmg = lc.ally_u_hp - lc.ally_u.hitpoints
        local ally_e_dmg = lc.ally_e_hp - lc.ally_e.hitpoints
        local ally_m = marker_info(lc.ally_hex.x, lc.ally_hex.y)
        if variant == "cinderfield_delayed" then
            assert(ally_dmg == 0 and ally_e_dmg == 0 and ally_m == 0,
                string.format("Friendly occupant failed: ally=%d enemy=%d m=%d", ally_dmg, ally_e_dmg, ally_m))
        end
        emit("lifecycle", "friendly_occupant_t2_s2", {
            { "ally_dmg", ally_dmg },
            { "vacated_enemy_dmg", ally_e_dmg },
            { "marker_after", ally_m },
        })

        -- Check F (Round wrap S2->S1) must NOT erupt on T2 S2 end
        assert(lc.wrap_t.hitpoints == lc.wrap_hp and marker_info(lc.wrap_hex.x, lc.wrap_hex.y) == 1,
            "Round-wrap field erupted prematurely on caster's own turn end")
    elseif turn == 2 and side == 7 then
        -- Check G (Same-round creep: S2 Pyro -> S7 SW Creep, 0% fire res -> 8 dmg)
        local creep_dmg = lc.creep_hp - lc.creep_t.hitpoints
        local creep_m = marker_info(lc.creep_hex.x, lc.creep_hex.y)
        if variant == "cinderfield_delayed" then
            assert(creep_dmg == 8 and creep_m == 0,
                string.format("Same-round creep failed: dmg=%d m=%d", creep_dmg, creep_m))
        end
        emit("lifecycle", "turn_order_s2_to_s7_creep", {
            { "erupt_turn", turn },
            { "erupt_side", side },
            { "erupt_dmg", creep_dmg },
            { "marker_after", creep_m },
        })
    elseif turn == 2 and side == 8 then
        -- Check E (Structure occupant: S1 Pyro -> S8 Outer Tower)
        local str_dmg = lc.str_hp_after_attack - lc.str_t.hitpoints
        local str_m = marker_info(lc.str_hex.x, lc.str_hex.y)
        if variant == "cinderfield_delayed" then
            assert(str_dmg == 0 and str_m == 0,
                string.format("Structure occupant failed: dmg=%d m=%d", str_dmg, str_m))
        end
        emit("lifecycle", "structure_occupant_t2_s8", {
            { "structure_dmg", str_dmg },
            { "marker_after", str_m },
        })
    elseif turn == 3 and side == 1 then
        -- Check F (Round wrap: S2 Pyro -> S1 Archer erupts at T3 S1 end)
        local wrap_dmg = lc.wrap_hp - lc.wrap_t.hitpoints
        local wrap_m = marker_info(lc.wrap_hex.x, lc.wrap_hex.y)
        if variant == "cinderfield_delayed" then
            assert(wrap_dmg == 8 and wrap_m == 0,
                string.format("Round wrap S2->S1 failed: dmg=%d m=%d", wrap_dmg, wrap_m))
        end
        emit("lifecycle", "turn_order_wrap_s2_to_s1", {
            { "erupt_turn", turn },
            { "erupt_side", side },
            { "erupt_dmg", wrap_dmg },
            { "marker_after", wrap_m },
        })
        lc.wrap_hp_post_t3 = lc.wrap_t.hitpoints
    elseif turn == 3 and side == 2 then
        -- Check A (No double hit on T3 S2 end)
        local extra_dmg = lc.stay_hp_post_t2 - lc.stay_t.hitpoints
        assert(extra_dmg == 0, "Double hit detected on stay fixture at T3 S2 end: " .. extra_dmg)
        emit("lifecycle", "no_double_hit_t3_s2", {
            { "extra_dmg", extra_dmg },
        })

        -- Check H (2v2 wrap: S3 Pyro -> S2 Archer erupts at T3 S2 end)
        local wrap3_dmg = lc.wrap3_hp - lc.wrap3_t.hitpoints
        local wrap3_m = marker_info(lc.wrap3_hex.x, lc.wrap3_hex.y)
        if variant == "cinderfield_delayed" then
            assert(wrap3_dmg == 8 and wrap3_m == 0,
                string.format("2v2 wrap S3->S2 failed: dmg=%d m=%d", wrap3_dmg, wrap3_m))
        end
        emit("lifecycle", "turn_order_wrap_s3_to_s2", {
            { "erupt_turn", turn },
            { "erupt_side", side },
            { "erupt_dmg", wrap3_dmg },
            { "marker_after", wrap3_m },
        })

        -- Check T3 repeat-arm target also erupted cleanly
        local rep_dmg = lc.repeat_hp - lc.repeat_t.hitpoints
        local rep_m = marker_info(lc.repeat_hex.x, lc.repeat_hex.y)
        if variant == "cinderfield_delayed" then
            assert(rep_dmg == 8 and rep_m == 0, "T3 re-armed Cinderfield did not erupt cleanly")
        end
        emit("lifecycle", "rearm_erupt_t3_s2", {
            { "erupt_dmg", rep_dmg },
            { "marker_after", rep_m },
        })
    elseif turn == 4 and side == 1 then
        -- Verify no double hit on round-wrap fixture
        local wrap_extra = lc.wrap_hp_post_t3 - lc.wrap_t.hitpoints
        assert(wrap_extra == 0, "Double hit detected on round-wrap fixture at T4 S1 end")
        emit("lifecycle", "no_double_hit_wrap_t4_s1", {
            { "extra_dmg", wrap_extra },
        })
    end
end

-- ============================================================================
-- MODE 3: ATTRIBUTION (caster death, scoreboard, XP/gold, respawn statue)
-- ============================================================================
local at_state = {}

local function enroll_slot(side, hero)
    local key = "cp_scoreboard.slot_" .. side
    wml.variables[key .. ".hero_id"] = hero.id
    wml.variables[key .. ".hero_type"] = hero.type
end

local function attribution_refresh(side, turn)
    if turn == 2 and side == 1 then
        -- 3A) Caster-death regression + non-lethal eruption while caster is dead
        local c1 = centers[1]
        local pyro = spawn("Pyromancer", 1, c1, nil, "cf_attr_p1")
        local target = spawn("Frostcaller", 2, offset(c1, "s"), nil, "cf_attr_t2")
        buy(pyro, "cinderfield", 4)
        enroll_slot(1, pyro)
        enroll_slot(2, target)
        force(pyro, true)
        force(target, true)
        pyro.hitpoints = 1
        target.hitpoints = 400
        local x, y = target.x, target.y
        do_attack(pyro, target)
        assert(not pyro.valid, "Caster-death fixture did not kill Pyromancer on retaliation")
        local fields = wml.array_access.get(FIELD_KEY)
        local mcount, fog_safe, no_halo = marker_info(x, y)
        assert(#fields == 1 and fields[1].x == x and fields[1].y == y and fields[1].damage == 8,
            "Cinderfield did not arm after caster died in combat")
        assert(mcount == 1 and fog_safe and no_halo, "Caster-death marker not fog-safe")
        at_state.dead_target = target
        at_state.dead_hex = { x = x, y = y }
        at_state.dead_hp_before = target.hitpoints
        at_state.s1_dmg_before = wml.variables["cp_scoreboard.slot_1.hero_damage_dealt"] or 0
        target.variables.cp_took_damage = nil
        emit("attribution", "caster_death_arm", {
            { "caster_alive", 0 },
            { "fields_armed", #fields },
            { "erupt_side", fields[1].erupt_side or 0 },
            { "erupt_turn", fields[1].erupt_turn or 0 },
            { "fog_safe", fog_safe and 1 or 0 },
        })
        freeze_all_units()
    elseif turn == 3 and side == 1 then
        -- 3B) Lethal eruption while caster is ALIVE (XP, bounty gold, kill, respawn statue)
        clear_all_fields()
        local c2 = centers[2]
        local pyro = spawn("Pyromancer", 1, c2, nil, "cf_attr_alive_p1")
        local target = spawn("Archer", 2, offset(c2, "s"), nil, "cf_attr_alive_t2")
        buy(pyro, "cinderfield", 4)
        enroll_slot(1, pyro)
        enroll_slot(2, target)
        force(pyro, true)
        force(target, false)
        pyro.hitpoints = 400
        target.hitpoints = 400
        do_attack(pyro, target)
        -- Set target to 5 HP so Rank-4 Cinderfield (8 fire dmg vs 0% res) is lethal on T3 S2 end
        target.hitpoints = 5
        at_state.alive_p = pyro
        at_state.alive_t = target
        at_state.alive_hex = { x = target.x, y = target.y }
        at_state.alive_xp_before = pyro.experience
        at_state.alive_expected_xp = progression.kill_xp(target.level)
        at_state.alive_gold_before = wesnoth.sides[1].gold
        at_state.alive_kills_before = wml.variables["cp_scoreboard.slot_1.kills"] or 0
        at_state.alive_deaths_before = wml.variables["cp_scoreboard.slot_2.deaths"] or 0
        at_state.alive_dmg_before = wml.variables["cp_scoreboard.slot_1.hero_damage_dealt"] or 0
        freeze_all_units()
    elseif turn == 4 and side == 2 then
        -- Verify victim killed on T3 S2 end actually respawned on T4 S2 refresh!
        local respawned = units.get("cf_attr_alive_t2")
        local statue_cleared = (wml.variables["cp_respawn_2.turn"] == nil) and 1 or 0
        assert(respawned and respawned.valid and respawned.hitpoints == respawned.max_hitpoints,
            "Hero killed by Cinderfield did not respawn on scheduled turn")
        emit("attribution", "alive_kill_respawn_t4_s2", {
            { "respawned", 1 },
            { "hp", respawned.hitpoints },
            { "statue_cleared", statue_cleared },
        })
        freeze_all_units()
    elseif turn == 4 and side == 3 then
        -- 3C) Lethal eruption while caster is DEAD (S3 Pyro dies in combat; S2 victim dies at T5 S2 end)
        clear_all_fields()
        local c3 = centers[3]
        local pyro = spawn("Pyromancer", 3, c3, nil, "cf_attr_deadkill_p3")
        local target = spawn("Frostcaller", 2, offset(c3, "s"), nil, "cf_attr_deadkill_t2")
        buy(pyro, "cinderfield", 4)
        enroll_slot(3, pyro)
        enroll_slot(2, target)
        force(pyro, true)
        force(target, true)
        pyro.hitpoints = 1
        target.hitpoints = 400
        do_attack(pyro, target)
        assert(not pyro.valid, "Dead-kill fixture did not kill S3 Pyromancer")
        target.hitpoints = 5
        at_state.dk_target = target
        at_state.dk_hex = { x = target.x, y = target.y }
        at_state.dk_gold_before = wesnoth.sides[3].gold
        at_state.dk_kills_before = wml.variables["cp_scoreboard.slot_3.kills"] or 0
        at_state.dk_dmg_before = wml.variables["cp_scoreboard.slot_3.hero_damage_dealt"] or 0
        at_state.dk_deaths_before = wml.variables["cp_scoreboard.slot_2.deaths"] or 0
        freeze_all_units()
    else
        freeze_all_units()
    end
end

local function attribution_end_turn(side, turn)
    if turn == 2 and side == 2 then
        -- Check 3A: Non-lethal eruption while caster is dead
        local dmg = at_state.dead_hp_before - at_state.dead_target.hitpoints
        local m = marker_info(at_state.dead_hex.x, at_state.dead_hex.y)
        local took = at_state.dead_target.variables.cp_took_damage and 1 or 0
        local sb_delta = (wml.variables["cp_scoreboard.slot_1.hero_damage_dealt"] or 0) - at_state.s1_dmg_before
        assert(dmg == 10 and m == 0 and took == 1 and sb_delta == 10,
            string.format("Dead-caster non-lethal failed: dmg=%d m=%d took=%d sb=%d", dmg, m, took, sb_delta))
        emit("attribution", "dead_caster_nonlethal_t2_s2", {
            { "erupt_dmg", dmg },
            { "scoreboard_dmg_delta", sb_delta },
            { "took_damage_flag", took },
            { "marker_after", m },
        })
    elseif turn == 3 and side == 2 then
        -- Check 3B: Lethal eruption while caster is alive
        local target_dead = (not at_state.alive_t.valid) and 1 or 0
        local xp_delta = at_state.alive_p.experience - at_state.alive_xp_before
        local gold_delta = wesnoth.sides[1].gold - at_state.alive_gold_before
        local kills_delta = (wml.variables["cp_scoreboard.slot_1.kills"] or 0) - at_state.alive_kills_before
        local deaths_delta = (wml.variables["cp_scoreboard.slot_2.deaths"] or 0) - at_state.alive_deaths_before
        local dmg_delta = (wml.variables["cp_scoreboard.slot_1.hero_damage_dealt"] or 0) - at_state.alive_dmg_before
        local respawn_turn = wml.variables["cp_respawn_2.turn"] or 0
        local m = marker_info(at_state.alive_hex.x, at_state.alive_hex.y)
        assert(target_dead == 1 and xp_delta == at_state.alive_expected_xp and gold_delta == 20 and kills_delta == 1
            and deaths_delta == 1 and dmg_delta == 5 and respawn_turn == 4 and m == 0,
            string.format("Alive-caster lethal failed: dead=%d xp=%d (exp %d) gold=%d k=%d d=%d dmg=%d resp=%d m=%d",
                target_dead, xp_delta, at_state.alive_expected_xp, gold_delta, kills_delta, deaths_delta, dmg_delta, respawn_turn, m))
        emit("attribution", "alive_caster_lethal_t3_s2", {
            { "target_dead", target_dead },
            { "xp_delta", xp_delta },
            { "gold_delta", gold_delta },
            { "kills_delta", kills_delta },
            { "deaths_delta", deaths_delta },
            { "scoreboard_dmg_delta", dmg_delta },
            { "respawn_turn", respawn_turn },
            { "marker_after", m },
        })
    elseif turn == 5 and side == 2 then
        -- Check 3C: Lethal eruption while caster is dead
        local target_dead = (not at_state.dk_target.valid) and 1 or 0
        local gold_delta = wesnoth.sides[3].gold - at_state.dk_gold_before
        local kills_delta = (wml.variables["cp_scoreboard.slot_3.kills"] or 0) - at_state.dk_kills_before
        local dmg_delta = (wml.variables["cp_scoreboard.slot_3.hero_damage_dealt"] or 0) - at_state.dk_dmg_before
        local deaths_delta = (wml.variables["cp_scoreboard.slot_2.deaths"] or 0) - at_state.dk_deaths_before
        local respawn_turn = wml.variables["cp_respawn_2.turn"] or 0
        local m = marker_info(at_state.dk_hex.x, at_state.dk_hex.y)
        assert(target_dead == 1 and gold_delta == 0 and kills_delta == 0 and dmg_delta == 5
            and deaths_delta == 1 and respawn_turn == 6 and m == 0,
            string.format("Dead-caster lethal failed: dead=%d gold=%d k=%d dmg=%d d=%d resp=%d m=%d",
                target_dead, gold_delta, kills_delta, dmg_delta, deaths_delta, respawn_turn, m))
        emit("attribution", "dead_caster_lethal_t5_s2", {
            { "target_dead", target_dead },
            { "gold_delta", gold_delta },
            { "kills_delta", kills_delta },
            { "scoreboard_dmg_delta", dmg_delta },
            { "deaths_delta", deaths_delta },
            { "respawn_turn", respawn_turn },
            { "marker_after", m },
        })
    end
end

-- ============================================================================
-- DISPATCH HOOKS
-- ============================================================================
local core_done = false

function actions.cp_cf_refresh()
    mode = wml.variables.cp_cf_mode or "core"
    variant = wml.variables.cp_cf_variant or "cinderfield_delayed"
    local side, turn = wesnoth.current.side, wesnoth.current.turn

    if not centers[1] then
        centers = find_free_centers(8, 2)
    end

    if turn == 1 then
        freeze_all_units()
        return
    end

    if mode == "core" then
        if not core_done and turn == 2 and side == 1 then
            core_done = true
            run_core_checks()
            wesnoth.log("warn", "CP_CF_DONE|" .. variant .. "|" .. mode)
        end
        freeze_all_units()
        return
    end

    if mode == "lifecycle" then
        lifecycle_refresh(side, turn)
    elseif mode == "attribution" then
        attribution_refresh(side, turn)
    end
end

function actions.cp_cf_end_turn()
    local side, turn = wesnoth.current.side, wesnoth.current.turn
    if turn < 2 then return end
    if mode == "lifecycle" then
        lifecycle_end_turn(side, turn)
        if turn == 4 and side == 1 then
            wesnoth.log("warn", "CP_CF_DONE|" .. variant .. "|" .. mode)
        end
    elseif mode == "attribution" then
        attribution_end_turn(side, turn)
        if turn == 5 and side == 2 then
            wesnoth.log("warn", "CP_CF_DONE|" .. variant .. "|" .. mode)
        end
    end
end
