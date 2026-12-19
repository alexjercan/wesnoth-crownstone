# Vanguard capture proofs (#325)

These clips cover the four Vanguard R4 rows in the [proof plan](proof-plan-324.md). The R0 takes are controls. Sweeping Spear is not part of this batch. The current Hold Ground media were [recaptured for #368](martial-feedback-368.md) with the temporary HP feedback. The original capture record follows.

| Media stem in `clanker/media/` | Caption | Engine evidence |
| --- | --- | --- |
| `vanguard-hold-ground-rank-4` | The first spear hit grants 8 temporary HP. The second adds none. The buffer expires on Vanguard's next turn. | R0 stays at 30/42 HP. At R4 the native readout shows 30/42 before combat and 38/50 after the first hit. It stays at 38/50 after the second hit and through the opposing refresh, then returns to 30/42 on Vanguard's refresh. In both takes the Archer goes from 36 to 28 to 20 HP. |
| `vanguard-iron-constitution-rank-4` | Four purchases raise maximum HP from 42 to 58. Current HP stays at 30. | The native upgrade dialog buys R1 through R4 at 10, 12, 14 and 16 XP. The engine records 30/42, 30/46, 30/50, 30/54 and 30/58 HP on the same turn. No heal or turn boundary occurs. |
| `vanguard-anchor-stance-rank-4` | The mace drops from 11 to 10 damage per strike when Vanguard defends. It still deals 11 when Vanguard attacks. | The stock attack dialogs compare R0 and R4 on the same two grass hexes. The opening mace is 11x2 at R0 and 10x2 at R4. In reverse combat the mace reply is 11x2 at both ranks. The spear remains 6x3, and both weapons have 60% hit chance. |
| `vanguard-intercept-rank-4` | The Pyromancer takes 20% less mace damage per strike when Vanguard stands next to it: 10 becomes 8. | The same attacker and defender stay at (16,23) and (16,24). Vanguard moves from (18,24) to (17,24), changing its distance to the defender from two hexes to one. The native forecast changes from 10x2 to 8x2. The 60% hit chance and both units' HP are unchanged. |

## Reproduction

Run from the repository root in Fish. Use Wesnoth 1.18.8, Xvfb, xdotool and FFmpeg with `x11grab`, H.264, VP9 and WebP support.

```fish
set ff /nix/store/dk9609vd2g1nxq1sbyyc85723zvgbslk-ffmpeg-full-9.0.2-bin/bin/ffmpeg
set run (mktemp -d /tmp/cp325-vanguard.XXXXXX)
python3 -B clanker/capture/vanguard-325.py --ffmpeg $ff $run
```

Each take stages the gameplay inputs from `cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e` in a private profile. It uses a private Xvfb display, the stock GUI and grid, local human sides 1 and 2, seed 10, grass and fixed afternoon. The stage removes the match units and skips hero draft without replacing the match combat, movement or refresh events. The GUI receives real clicks for attacks, forecasts, movement and End Turn.

Hold Ground uses two guaranteed spear strikes and an Archer with no melee reply. It does not change weapon damage or resistance. The initial wound suppresses safe-turn recovery, and a pause after the first strike refreshes the stock HP readout. Iron Constitution adds a fixture menu entry to supply XP and open the game's unmodified upgrade dialog. The other purchases use the same progression rules during setup. Neither forecast case forces hit chances. Intercept uses a real one-hex move.

The raw takes, capture inputs and engine logs are in the run directory. Three fresh runs of all six takes produced identical `VANGUARD` evidence, one `VANGUARD PASS` per take, and no engine errors. The two video formats contain the same silent footage. The WebP is a native result frame from the R4 take. All 12 files decoded in full with FFmpeg `-xerror`. Frame review confirmed the between-strike HP readout and refresh, the four purchases and final HP, all four Anchor Stance forecasts, and the Intercept move and two forecasts. No overlays or effects are drawn for the proofs.
