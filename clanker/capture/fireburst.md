# Fireburst rank captures (#304)

These are native Wesnoth 1.18.8 captures from `6e2599e5e33c34eb782b2342726da71e361a2a19`. Each rank uses its own temporary add-on, settings, cache, and Xvfb display. The capture runner reads gameplay and art from the archived commit, not the working tree. It only adds the fixture event to the private scenario.

## Reproduce

From the repository root, with Wesnoth 1.18.8, Xvfb, Git, tar, Python 3, and FFmpeg with `x11grab`, `libx264`, `libvpx-vp9`, and `libwebp`:

```fish
set run (mktemp -d /tmp/crownstone-fireburst.XXXXXX)
set ff ffmpeg # Use the full FFmpeg path if the default lacks x11grab.
python3 clanker/capture/fireburst.py --ffmpeg $ff $run
```

Add `--rank 1` (or any rank 1 to 5) to capture one clip. Each rank directory contains the raw recording, revision note, and engine log. The runner requires `FIREBURST <rank> PASS` before encoding. The offline outputs are `fireburst-rank-{1,2,3,4,5}.{mp4,webm,webp}` under `$run/media`. The published copies are in [`clanker/media/`](../media/). The videos are silent, use the same 480 by 550 crop, and play the captured frames at 80% speed. The WebP is the opening frame.

## Comparison and captions

The Red Mage casts one fireball north. The target is the center Skeleton. Both Shieldbearers stand one hex from the target and have a native 25% weakness to fire, so the five ranks give five different rounded splash values. The lower Skeleton is adjacent only to the caster. The far-right Skeleton is two hexes from the target but adjacent to a Shieldbearer, so it also checks that the splash does not spread again.

| Rank | Judge by the splash numbers | Suggested caption |
| --- | --- | --- |
| 1 | Each Shieldbearer: 46 to 44 HP | 20% splash. Each Shieldbearer next to the target takes 2 damage. |
| 2 | Each Shieldbearer: 46 to 43 HP | 30% splash. Each Shieldbearer next to the target takes 3 damage. |
| 3 | Each Shieldbearer: 46 to 42 HP | 40% splash. Each Shieldbearer next to the target takes 4 damage. |
| 4 | Each Shieldbearer: 46 to 41 HP | 50% splash. Each Shieldbearer next to the target takes 5 damage. |
| 5 | Each Shieldbearer: 46 to 39 HP | Inferno: 65% splash. Each Shieldbearer next to the target takes 7 damage. The splash does not spread. |

Shared caption: The direct fireball deals 8 damage. The two Skeletons outside the target's adjacent hexes stay at full health.

The fixture buys each rank using XP and the normal progression code. Each caster buys Spellshield 4, Backdraft 1, and Cinderfield 1 before Fireburst. This makes the rank 5 purchase legal without Ember Brand. No one moves onto the Cinderfield or retaliates. The fixture changes only the fireball's strike count and hit chance. It does not change base damage, HP, resistance, animations, or floating damage labels.

## Verification

- All five cases passed in two runs. The target went from 28 to 20 HP. Both other Skeletons stayed at 28 HP, the Red Mage stayed at 33 HP, and both Shieldbearers matched the table.
- Both video formats decoded to the end for all five ranks. All five WebP posters decoded. Both video formats are 24 fps and 5.75 seconds with no audio stream.
- Sampled the opening, windup, primary impact, splash, and recovery in both video formats. The native hex grid stayed visible. The same Red Mage art appears through the cast, and both splash labels are readable at about 3.7 seconds.
