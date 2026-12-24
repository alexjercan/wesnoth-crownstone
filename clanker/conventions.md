# Project conventions

- Target Wesnoth 1.18 and use stock game assets unless a change needs a new one. Keep original sprite source beside its in-game PNG under `images/`.
- Keep scenario and side settings in `scenarios/`, era definitions in `eras/`, and unit stats in `units/`. Keep match rules in `lua/gameplay.lua` and creep movement and combat in `lua/lane_ai.lua`.
- Indent WML, Lua, and Python with four spaces. Keep existing unit and scenario IDs stable. Prefix new custom types and actions with `CP_` and `cp_`, respectively.
- Keep multiplayer state changes in synced scenario events or engine AI actions. Store state that must survive a save or reload in WML variables. AI evaluation must not change game state.
- Keep both teams equivalent when editing map placements, wave stats, or structures. For map changes, edit the generator and regenerate the `.map` file. See [map notes](map.md).
- Keep project guides and design pages under `clanker/`, including [Art Proposals](art-proposals.html). The [player website](website.md) in `web/` is the source of truth for the mechanics. Do not create a `docs/` directory. Keep the root README short: a one-line description and the quick start.

## Verification

Run the engine smoke test after scenario, era, or gameplay changes:

```fish
nix develop --command python3 scripts/smoke_test.py
```

The test uses a temporary Wesnoth profile. It checks 1v1 with empty slots, alternate heroes, sprites, fog, wave movement and composition, gold, recovery, tower aura timing and tiers, fountain art and boundary, respawn statues, progression through the base guards, optional barracks upgrades, and match completion. It also runs the [combat forecast tests](combat.md#tests). It does not replace a multiplayer balance playtest.

After changes to the [hero AI](hero-ai.md), shop, or progression, also run the AI-vs-AI match:

```fish
nix develop --command python3 scripts/smoke_test.py --hero-ai
```

After changes to the hero AI policy, also [compare it](hero-ai.md#compare-two-versions) with the last committed version.

After changes to the handbook, heroes, items or the [player website](website.md), rebuild the site and run its checks:

```fish
nix develop --command npm --prefix web run check
```

After map changes, regenerate the map and check that Wesnoth loads it. Verify any affected paths and named locations.

After changes to the Pass map, structures or creep routing, run the Pass base checks. They check the base geometry, a siege through each lane into both bases, and the siege order on a map without barracks gates:

```fish
nix develop --command python3 scripts/test_pass_map.py
```

After changes to tower damage or match setup, run the Opening Guard checks on both maps:

```fish
nix develop --command python3 scripts/test_opening_guard.py
```

## Zombie archer sprite

The [sprite recipe](../images/units/zombie-archer.py) overlays stock skeleton archer bow pixels on the stock walking corpse. To regenerate it, run `python3 images/units/zombie-archer.py CORE_IMAGES` with ImageMagick 7 on `PATH`. `CORE_IMAGES` is the Wesnoth 1.18.8 `data/core/images` directory.

## Combat effect sprites

Run `python3 images/effects/generate_effects.py` to regenerate the original cleave arcs and burn flames. The script uses only the Python standard library.
