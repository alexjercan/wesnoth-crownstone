# Shieldbearer native proofs (#326)

These are the original takes. [#366](aura-366.md) replaces the published Guard Aura clip with a match-theme take. Shield Lock, Heavy Footing, and Shock are unchanged.

Each stem in [`../media/`](../media/) has a silent H.264 MP4, a silent VP9 WebM, and a first-frame WebP. The control plays first. Only the R4 effect is credited; the unupgraded takes are controls, not additional rank proofs.

| Stem | Rank | Caption | Native evidence |
| --- | ---: | --- | --- |
| `shieldbearer-shield-lock-rank-4` | 4 | Shield Lock grants 8 temporary HP after defending, even without a reply. Unspent temporary HP expires at the start of the Shieldbearer's next turn. | Archer lands one 6 HP ranged hit. Without the skill, HP goes from 46/46 to 40/46 and stays there. With the skill, HP reads 48/54 after the attack and 40/46 after End Turn. The Archer takes no retaliation. |
| `shieldbearer-heavy-footing-rank-4` | 4 | Heavy Footing reduces the first landed physical hit when defending by 20%. The second hit is unchanged. | Two spear hits deal 6 and 6 without the skill, then 5 and 6 at R4. The Shieldbearer ends at 34 or 35 HP, respectively. |
| `shieldbearer-shock-rank-4` | 4 | Shock adds 5 damage starting on the second consecutive mace hit against the same target. | The Pyromancer takes 10 and 10 without the skill, then 10 and 15 at R4. The Pyromancer ends at 13 or 8 HP. Aftershock is off. |
| `shieldbearer-guard-aura-rank-4` | 4 | Guard Aura gives adjacent allies 20 percentage points of physical resistance while defending. The incoming spear damage falls from 8 to 6 per strike. | The stock attack dialog shows 8x3 when the R4 Shieldbearer is two hexes from the defender and 6x3 when adjacent. Hit chance remains 60%; the defender's reply stays at 8x3. |

## Reproduce

Run in Fish from the repository root. Set `ff` to an FFmpeg build with `x11grab`, `libx264`, `libvpx-vp9`, and `libwebp`. Also install `ffprobe`, `xdotool`, Xvfb, Git, tar, Python 3 and Wesnoth 1.18.8.

```fish
set ff ffmpeg
set run (mktemp -d /tmp/crownstone-shieldbearer.XXXXXX)
mkdir $run/media
for take in a b
    for skill in shield-lock heavy-footing shock guard-aura
        for rank in 0 4
            python3 -B clanker/capture/shieldbearer-326.py --ffmpeg $ff capture $skill $rank $run/$take/$skill-$rank; or exit 1
        end
    end
end
for skill in shield-lock heavy-footing shock guard-aura
    python3 -B clanker/capture/shieldbearer-326.py --ffmpeg $ff export $skill \
        $run/a/$skill-0 $run/a/$skill-4 $run/media; or exit 1
end
```

The driver archives `cbe274aa83f16ed7ae176159af6fb3fe5ac00a9e` into a separate profile on a private Xvfb display per take. It omits match setup in the staged scenario, keeps the combat and turn hooks, and uses two local human sides with no AI turns or waves. The fixture buys the branch with progression XP. Both Guard Aura takes buy R4: the `0` argument selects the distance-two control, not a rank-zero purchase. Only the Shieldbearer's position changes in that comparison. For combat, the fixture fixes the required hits (and the Heavy Footing defender's irrelevant misses) without changing weapon damage or resistance. Shield Lock limits the Archer to one strike. None of these overrides is used in the Guard Aura forecast. Stock End Turn triggers the refresh; there is no village, fountain, or rest healing at the test hex.

All 16 private takes reached one `SHIELDBEARER PASS` each, with matching assertions on the independent repeats. Each take saves `capture-inputs.txt`, the raw recording, and `wesnoth.log`. Frame checks showed the native grid, both matched damage sequences, the 48/54 and 40/46 Shield Lock reads, and both stock forecasts. The clips last 10.3-16.1 seconds and retain holds on both results. Both encodes per stem decoded to the end and all four posters decoded without warnings. No clip uses drawn effects or labels.
