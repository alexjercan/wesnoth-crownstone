# Shop effect feedback audit (#370)

Scope: all 28 live `cp254-` items. Legacy inventory still resolves as before. No catalog, price, recipe, effect value, or item targeting changes.

## Item and effect matrix

The inventory in Inspect Unit lists each equipped item's rules and stacking limits. The table shows the other feedback for each effect line.

| Item | Effect | Feedback |
| --- | --- | --- |
| Marching Boots | Max movement; vision | Native Moves; Inspect Unit vision. Inventory states the shared Boots movement cap. |
| Wooden Shield | Physical resistance; max HP | Inspect Unit resistances; native HP. |
| Blade | Weapon damage | Base weapon stat, forecast, and one native red strike number. |
| Hunter's Bow | Vision; initiation damage against creeps | Inspect Unit vision; native conditional special, forecast, and one native red strike number. |
| Oak Staff | Magical resistance; max HP; safe recovery | Inspect Unit resistances; native HP; compact item status and effective green recovery with stock sound. |
| Iron Rivet | Max HP | Native HP. |
| Padded Vest | Physical resistance | Inspect Unit resistances. |
| Ward Bead | Magical resistance | Inspect Unit resistances. |
| Keen Fang | Critical chance | Weapon special and item status; critical caption and red separate bonus damage on a proc. |
| Siphon Vial | Vampirism | Native drain special and green effective drain; stock heal sound for positive gain. |
| Field Dressing | Safe recovery | Compact item status and effective green recovery with stock sound. |
| Wayfinder Boots | Max movement; vision; safe recovery | Native Moves; Inspect Unit vision; compact item status and effective green recovery with stock sound. |
| Ironclad Greaves | Max movement; vision; physical resistance | Native Moves; Inspect Unit vision and resistances. |
| Bulwark Shield | Physical resistance; max HP | Inspect Unit resistances; native HP. |
| Spellguard Shield | Physical and magical resistance; max HP | Inspect Unit resistances; native HP. |
| Bastion Shield | Outside-fountain recovery; physical resistance; max HP | Compact item status and effective green recovery with stock sound; Inspect Unit resistances; native HP. |
| Banner Buckler | Adjacent ally healing; physical resistance; max HP | Compact item status on the carrier and effective green healing on recipients with stock sound; Inspect Unit resistances; native HP. |
| Breaker Blade | Weapon damage; physical resistance; Daze | Base weapon stat, forecast, and native strike number; Inspect Unit resistances; Daze cue and status on the target. |
| Duelist's Edge | Weapon damage; initiation damage against heroes; critical chance | Base and conditional weapon damage in forecast and native strike number; critical special and item status, with a red separate bonus number only for a critical proc. |
| Crimson Blade | Weapon damage; vampirism | Base weapon stat, forecast, and native strike number; native drain special and green effective drain with stock heal sound. |
| Twinfang Blade | Weapon damage; extra strike; max HP | Base weapon damage and strike count, forecast, and native strike numbers; native HP. |
| Crownbreaker | Weapon damage; initiation damage against heroes; critical chance | Base and conditional weapon damage in forecast and native strike number; critical special and item status, with a red separate bonus number only for a critical proc. |
| Siege Bow | Vision; max HP; weapon damage; initiation damage against creeps | Inspect Unit vision; native HP; base and conditional weapon damage in forecast and one native red number per strike. |
| Harrier Bow | Vision; critical chance; accuracy; kill movement | Inspect Unit vision; critical and accuracy specials, with accuracy in forecast; red separate critical bonus on proc; kill refund in native Moves and compact item status. |
| Frostbite Bow | Vision; magical resistance; Slow and immunity | Inspect Unit vision and resistances; native Slow special, caption, sound and status; compact immunity status. |
| Mender's Staff | Magical resistance; max HP; safe recovery; adjacent healing and Burn cleanse | Inspect Unit resistances; native HP; compact item status and effective green healing with stock sound; Burn disappears; at full HP a cleanse caption replaces the absent healing number. |
| Soulleech Staff | Magical resistance; max HP; weapon damage; vampirism | Inspect Unit resistances; native HP; base weapon stat, forecast and native strike number; native drain special and green effective drain with stock heal sound. |
| Snare Staff | Magical resistance; max HP; Pin and immunity | Inspect Unit resistances; native HP; Pin cue and status on target, then compact immunity status. |

## Feedback rules

- Weapon damage and extra strikes use the engine's strike display. Lua item critical damage reports only the effective extra HP lost, including the capped damage on a kill. The existing hero critical display is unchanged.
- Turn recovery and adjacent healing share a single native `healed` animation per visible recipient. The green number is total HP restored after the max-HP cap, not a second number for the item fraction. The animation uses the engine's stock heal sound.
- Native drain already renders a cap-aware green number before Lua hit callbacks run. The item hook adds sound once for a positive gain, including a Lua critical kill that bypasses the engine's pending drain application. It does not repeat the green number.
- No new persistent map badges for equipped items, immunities, or passive stats. Report bonuses on the carrier, not through an unseen adjacent source. Fog and concealment gate custom feedback.

## Verification

- Wesnoth 1.18.8: `nix develop --command python3 scripts/smoke_test.py` passed. This checks live strikes against forecasts, item control and immunity timing, all shop recipes, and recovery and cleanse order. New checks count one sound for positive native drain and the critical-kill fallback, no sound at full HP, and a red `-1 bonus` label for a capped critical kill.
- The live and legacy catalogs, shop effect builders, hero stats, and aura rules match `82ba7e3` byte for byte. The same three fixed-seed gameplay cases at that baseline and with the feedback patch logged identical results: owner recovery `36/46 -> 39/46`, adjacent healing `26/28 -> 28/28`, distant unit unchanged at `23/28`, Burn removed before its tick, 28 HP lost in the critical strike, drain `41/42 -> 42/42`, and a slowed target with 1 move and 0 attacks on its affected turn.
- The capture uses the real engine in a private profile. It stages positions, inventory and initial HP, and forces a hit without changing damage or the critical roll. It disables fog in the capture arena to make the visible feedback reproducible. It records Wesnoth's SDL audio instead of adding sounds in post. Matching the captured mixer PCM against the stock `heal.wav` sample gave normalized correlations above 0.99 for both recovery and item drain. The baseline drain capture had no matching sample.

| Gameplay evidence | What to look for |
| --- | --- |
| [Recovery and Burn cleanse](media/shop-feedback-370-heal.mp4) | Green `+3` on the owner and `+2` on the wounded ally, stock heal sound, and `Burn removed` on the other ally at full HP. |
| [Drain and critical damage](media/shop-feedback-370-strike.mp4) | Native green `1` and heal sound, one native red `14` strike number, then a distinct red `-14 bonus`. |
| [Pin, Daze, and Slow](media/shop-feedback-370-status.mp4) | Native Slow and custom control cue, then [Inspect Unit](media/shop-feedback-370-inspect.webp) and the [sidebar tooltip](media/shop-feedback-370-sidebar.webp). The engine can overlap a map caption and XP when both appear on the same unit. The status report retains the debuff names. |

Reproduce the clips with [`clanker/capture/shop-feedback-370.py`](capture/shop-feedback-370.py). Run it in `nix develop` with `heal`, `strike`, or `status` and a new output directory. Set `--ffmpeg` to a build with `x11grab`, libx264 and AAC. The output also contains the engine log and input checksums.
