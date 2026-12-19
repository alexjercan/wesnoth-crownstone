# General capture proofs (#327)

These are the original takes. [#366](aura-366.md) replaces the published aura clips and updates the driver to use the match theme. The Reserve Orders clip remains unchanged.

These five clips cover the General rows in [proof plan #324](proof-plan-324.md#general---extended-coverage-and-recipient-selection). Each stem in [`clanker/media/`](../media/) has a silent `.mp4`, a silent `.webm`, and a `.webp` poster. Use the Grand Rally clips together. Do not label their R4 control as Field Command.

| Stem | Display name and rank | Caption |
| --- | --- | --- |
| `grand-rally-rank-4` | Grand Rally R4 | The upper Shieldbearer is five hexes from the General. The lower one is six hexes away. Neither gets a Leadership damage bonus or temporary HP. |
| `grand-rally-rank-5` | Grand Rally R5 (Field Command) | The Shieldbearer five hexes away goes from 10 to 12 forecast damage per strike and gets 2 temporary HP at turn start. The Shieldbearer six hexes away gets neither bonus. |
| `reserve-orders-rank-4` | Reserve Orders R4 | The Shieldbearer has more HP than the Archer but a lower HP percentage. Only the Shieldbearer gets 8 temporary HP at turn start. |
| `good-fortune-rank-4` | Good Fortune R4 | The General steps adjacent to the Vanguard. The same spear attack goes from 60% to 80% hit chance. |
| `formation-rank-4` | Formation R4 | The General steps adjacent to the defending Vanguard. The same incoming frost attack drops from 11 to 9 cold damage per strike. |

## Reproduce

Run from the repository root in Fish. Use stock Wesnoth 1.18.8, Python 3, Git, tar, Xvfb, xdotool, ImageMagick `import`, and FFmpeg with `x11grab`, `libx264`, `libvpx-vp9`, and `libwebp`. The default FFmpeg on the capture host lacks `x11grab`. Use the explicit binary below or another full build.

```fish
set ff /nix/store/dk9609vd2g1nxq1sbyyc85723zvgbslk-ffmpeg-full-9.0.2-bin/bin/ffmpeg
set run (mktemp -d /tmp/claude-1000/general-327.XXXXXX)
set stems grand-rally-rank-4 grand-rally-rank-5 reserve-orders-rank-4 good-fortune-rank-4 formation-rank-4
for take in final repeat
    for stem in $stems
        python3 -B clanker/capture/general-327.py --case $stem --ffmpeg $ff $run/$take/$stem; or exit 1
    end
end
for stem in $stems
    diff -u (rg '^GENERAL #327' $run/final/$stem/wesnoth.log | psub) \
        (rg '^GENERAL #327' $run/repeat/$stem/wesnoth.log | psub); or exit 1
    rg '^GENERAL #327 PASS ' $run/final/$stem/wesnoth.log
    for ext in mp4 webm webp
        $ff -v error -xerror -i $run/final/$stem/$stem.$ext -f null -; or exit 1
    end
end
```

The [driver](general-327.py) stages only the committed add-on inputs at `cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e`. It copies the [fixture](general-327.lua), selects the stock Default theme, and appends capture events to the staged scenario. It does not replace the scenario's refresh, move, or combat events. Every take starts a new private Xvfb server, profile, engine log, and match. It records the full 1280 x 800 frame at native speed with the grid and sidebar on. The poster uses the held result frame. The driver also writes native screenshots at each checkpoint for review. Review both videos before copying the named outputs. Keep the fixture, raw capture, log, and checkpoint screenshots separate from the published media.

The fixture clears the normal roster and structures after scenario setup. Only sides 1 and 2 have local human controllers; the other sides are null. It uses bare grass and fixed neutral time on the stage. There are no waves, AI actions, shops, or attacks. It supplies XP for `progression.purchase`, not rank variables. The General is a leader. Wounded allies start off healing terrain with rest disabled and the normal damage flag set to prevent safe-turn recovery. For refresh proofs, use the native End Turn button on both human sides. Fixture checks run after the stock `turn refresh` event. For forecasts, the real Attack Enemy dialog opens by selecting the attacker and clicking the adjacent target. The fixtures also assert the same engine forecast at the actual attack-from hex. They do not force a hit or alter a weapon.

## Exact results

- **Grand Rally:** The General is at `(11,24)`. Upper Shieldbearer `(16,23)` targets Pyromancer `(17,23)`; lower Shieldbearer `(17,26)` targets Pyromancer `(18,26)`. Their distances from the General are 5 and 6. Both boards buy Leadership R4 and Formation R2 before Rally. Formation affects defense only; these melee forecasts have no reply. This gives hero ranks 10 and 11 and keeps the General's art tier the same. Upper/lower forecast at R4: `10 x 2` / `10 x 2`; at R5: `12 x 2` / `10 x 2`. All four forecasts show 60%. Both witnesses start at `32/46` HP. After side 1 turn 2 refresh, both stay `32/46` at R4. At R5, the upper witness shows `34/48`, with `temporary=2`; the lower witness stays `32/46`, with `temporary=0`. There is no closer recipient.
- **Reserve Orders:** General `(16,24)` has Reserve Orders R4 and no Rally. Both witnesses start adjacent: Shieldbearer `(15,24)` at `27/46` (58.7%); Archer `(17,24)` at `23/36` (63.9%). At side 1 turn 2 refresh the Shieldbearer shows `35/54`, with `temporary=8`. The Archer stays `23/36`, with `temporary=0`.
- **Good Fortune:** Vanguard `(16,24)` aims its spear at Pyromancer `(17,24)` on side 1 turn 1. The General moves from `(14,24)` to `(15,24)` for one move. The native forecast changes from `8 x 3` at 60% to `8 x 3` at 80%. There is no change in target, weapon, attack-from hex, or terrain.
- **Formation:** Frostcaller `(17,24)` aims its cold attack at Vanguard `(16,24)` on side 2 turn 1, then again on side 2 turn 2. Only the General moves, from `(14,24)` to `(15,24)`, on side 1 turn 2. The fixture checks the Formation resistance bonus changes from 0 to 20 percentage points. The native forecast changes from `11 x 2` to `9 x 2`, both at 60%. The target stays at `42/42` HP.

## Acceptance evidence

The accepted source takes and fresh repeats are under `/tmp/claude-1000/general-327.hFmeLe/{final,repeat}/<stem>/` on the capture host. Each `wesnoth.log` has one `GENERAL #327 PASS` line and matching `GENERAL #327` lines across the two takes. The staged `lua/gameplay.lua` matched the archive blob byte for byte in all ten runs. The GUI generated names can differ across takes; the logged unit IDs, positions, ranks, HP, and forecasts agree.

Both published video formats decoded end to end, and all posters decoded. Visual checks covered the board, stock dialog, right sidebar, and held result in each case. The repeat checkpoints also showed the same forecasts and HP. These sample times (seconds) locate readable values in both **published** video encodes:

| Clip | Duration (approx.) | Native checkpoints | Poster |
| --- | ---: | --- | --- |
| Grand Rally R4 | 19.10 s | `5.00` upper forecast; `9.00` lower forecast; `14.75` lower HP; `17.70` upper HP | Upper `32/46` at turn 2 |
| Grand Rally R5 | 18.57 s | `5.00` upper forecast; `9.00` lower forecast; `14.75` lower HP; `17.70` upper HP | Upper `34/48` at turn 2 |
| Reserve Orders R4 | 13.07 s | `2.90` Shieldbearer before; `4.80` Archer before; `8.65` Archer after; `11.80` Shieldbearer after | Shieldbearer `35/54` at turn 2 |
| Good Fortune R4 | 12.57 s | `3.40` outside forecast; `10.90` inside forecast | Spear `8 x 3`, 80% |
| Formation R4 | 14.07 s | `3.40` outside forecast; `12.40` inside forecast | Frost `9 x 2`, 60% |

The published files use H.264 and VP9. The shared capture tooling and design HTML were not changed for this batch.
