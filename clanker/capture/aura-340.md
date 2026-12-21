# Selected aura GUI audit (#337-340)

This test uses local hotseat in the actual Wesnoth 1.18 GUI. It does not test persistent overlays or open Inspect Unit.

Run from the repository root:

```fish
env PYTHONDONTWRITEBYTECODE=1 python3 clanker/capture/aura-340.py /tmp/aura-340-capture
```

Use a new output directory for each run. The runner needs Wesnoth, Xvfb, xdotool, and ImageMagick (`import` and `magick`). Use `--reports-only` to skip pixel comparisons. The runner copies the current add-on files, including uncommitted changes, into a private profile. It does not write to the add-on source or to the usual Wesnoth profile.

The fixture loads the production `lua/gameplay.lua` and `CP_Equipment` theme. It does not load the prototype renderer. It wraps the live reports and overlay API for assertions. In each sorted layout, `cp_aura_layout_guard` must run before the `report_clock` call that skips `aura_overlay.update`. The other clock call must update the overlay. The planned movement case checks that the guard observes the unit at the future location, yet the production overlay still tracks the real location.

Each screenshot comparison holds selection, camera, fog, and terrain constant. Only the reference frame supplies the normal overlay update with its full-view flag set, so that the production code clears the marks. Map crops exclude the sidebar and end-turn button. In the clipping case, the two masked hex centers and the source center must be pixel-identical to their controls. The visible neighbor must differ.

The sidebar checks inspect the actual `report_clock` and `unit_xp_effects` returns. A visible creep must show an effect icon with Guard Aura. Hiding both sources or the recipient must remove it. The fixture also checks the actual `unit_hp` report's resistance tooltip redirection. The test does not check network play, replays, or native enemy `[hides]` as a separate cause; selected enemy sources are ineligible regardless of `[hides]`. The move coverage test relocates the real unit through the fixture rather than testing native move execution.

## Result

The Wesnoth 1.18.8 reports-only run passed 31 checks. All 17 layout markers skipped the sorted clock update. The selected General showed 90, 18, and 36 hexes for rework rank 5, rework rank 2, and legacy Grand Rally, respectively. Rally without a passive gave no marks. Shieldbearer showed six, or four after fog and shroud clipped two neighboring hexes. Frostcaller showed six mixed and 30 hostile hexes at Winter Dread rank 5, and six mixed hexes at rank 4. Hotseat switched from 90 marks for side 1 to zero on handoff and 18 for side 2 after selection.

The full run passed 50 report checks and 19 screenshot comparisons, with no engine Lua errors. The clipped Shieldbearer changed 14,456 map pixels, compared with 21,437 without clipping. The two clipped hex centers and the source center did not change. Fogged, shrouded, hidden, removed, enemy, and hotseat handoff cases matched their unmarked map controls exactly. The reselected General after relocation and the selected side 2 General changed 339,869 and 69,984 map pixels, respectively.
