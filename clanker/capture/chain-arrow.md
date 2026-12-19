# Chain Arrow rank captures (#305)

Wesnoth 1.18.8 recorded native combat from fixed-art commit `6e2599e5e33c34eb782b2342726da71e361a2a19`. Each clip uses the same camera, native hex grid, and three Northeast Revenants. The Archer first hits the middle enemy for 8 HP. Each bounce hits for 4 HP. The left enemy is a decoy two hexes from the first target and not adjacent to either target that the chain hits.

## Files and captions

Each stem under `clanker/media/` has a silent H.264 `.mp4`, a silent VP9 `.webm`, and a first-frame `.webp` poster. Use the same poster text for all ranks: "Archer below two adjacent enemies, with a third enemy across a gap on the left."

| Stem | Caption | Bounces | Final HP: middle / upper right / left |
| --- | --- | ---: | --- |
| `chain-arrow-rank-1` | Rank 1: One bounce reaches the adjacent enemy. | 1 | 28 / 32 / 36 |
| `chain-arrow-rank-2` | Rank 2: Two bounces. The second returns to the first target. | 2 | 24 / 32 / 36 |
| `chain-arrow-rank-3` | Rank 3: Three bounces. The third hits the adjacent enemy again. | 3 | 24 / 28 / 36 |
| `chain-arrow-rank-4` | Rank 4: Four bounces. Each of the two targets takes two bounce hits. | 4 | 20 / 28 / 36 |
| `chain-arrow-rank-5` | Rank 5, Tenfold Volley: Ten bounces alternate between two adjacent enemies. Both survive. | 10 | 8 / 16 / 36 |

## Reproduce

Run from the repository root in Fish. Use Git, tar, Python 3, Wesnoth 1.18.8, Xvfb, DejaVu Sans, and an FFmpeg build with `x11grab`, `drawtext` with fontconfig, `libx264`, `libvpx-vp9`, and `libwebp`.

```fish
set ff ffmpeg # Use the full binary path if the default lacks x11grab.
set runs (mktemp -d /tmp/crownstone-chain.XXXXXX)
for rank in 1 2 3 4 5
    env PYTHONDONTWRITEBYTECODE=1 python3 clanker/capture/chain-arrow.py \
        --rank $rank --ffmpeg $ff $runs/$rank; or break
end
```

Each rank gets its own userdata, config, cache, and Xvfb display. The runner archives only committed game inputs and writes the fixture into the private add-on. `capture-inputs.txt` identifies the revision and rank. Each run produces `wesnoth.log`, raw `capture.mp4`, and the three delivery files. The encode crops the board, adds the rank header above it, and presents the 30 fps recording at 24 fps. Each native 360 ms flight plays in about 450 ms. No projectile or damage effect is added in the encode.

## Evidence

- The fixture buys real upgrades. Rank 5 buys four Woodcraft and two Aimed Shot ranks after Chain Arrow 4 to reach hero rank 10, then buys Tenfold Volley. The Archer keeps 8 damage. The attack fixture sets one guaranteed strike; the creeps have no ranged retaliation, and no creep HP or resistance is modified.
- Before each recording, the same rank hits the middle enemy with no adjacent eligible target. The log shows `CONTROL: 0 hops; HP primary=28 neighbor=none decoy=36`. In the recorded attack, each of the two eligible enemies has just one eligible neighbor. All three creeps start at 36 HP. The observer checks native flight order, origin direction, adjacency, damage labels, and HP before each bounce. The fixture checks final HP and prints `PASS` only after the recorded combat. The five cases gave identical fixture logs across two runs.
- Rank 5 logs hops `01` through `10`, alternating `(16,23) -> (17,23)` and `(17,23) -> (16,23)`. Hop 10 returns to the middle enemy. The 8 and 16 final HP values confirm that the chain stops at its limit, not because it ran out of eligible targets.
- All ten video files and all five posters decoded without errors. Chromium played both formats at every rank and loaded all posters from `file://` with network access disabled. The 502 x 510 crops keep the Archer, creeps, grid, HP bars, and damage labels visible. In both rank-5 formats, the flight is visible at zero-based frames 50, 65, 80, 94, 109, 122, 136, 150, 164, and 178 (24 fps). These are sample frames within the ten flights, not flight start frames.
