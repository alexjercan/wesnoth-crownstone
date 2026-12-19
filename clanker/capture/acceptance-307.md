# Expanded ability demo acceptance (#307)

Accepted the offline page and media archived from `405329f3aacbaf8efab2f8575b82f1f25aa39d7c`. The scope was ranks 1-5 of Sweeping Spear, Chain Arrow, Fireburst, and Aftershock. No blocking issues found.

## Offline playback

- Chromium 158 opened `game-design.html` from `file://` with network access disabled. No HTTP(S) page requests or runtime exceptions occurred.
- All 20 rank clips started paused, with native controls, `playsinline`, no autoplay, a visible caption, and accessible names and descriptions. All 20 posters loaded at the declared dimensions. Both sources of each clip played and sought to 85% of the clip. FFmpeg decoded all 40 silent video sources end to end and all 20 posters. Each MP4/WebM pair had the same dimensions, frame rate, and frame count.
- The rank cards stacked at 320 and 375 px and used multiple columns at 1440 px. No page overflow or controls outside the viewport. The rank-5 clip in each group started from its native play control at 320 px with page JavaScript disabled.

## Visual checks

| Group | Ranks 1-5 |
| --- | --- |
| Sweeping Spear | Native grid and consistent Pikeman ready pose, thrust, and recovery. Rank 5 shows the extra rear hits. |
| Chain Arrow | Native grid and consistent bow art. The left decoy stays untouched. Rank 5 shows ten slow, alternating flights between the two adjacent Revenants. Both survive. |
| Fireburst | Native grid and Red Mage art in both formats at every rank. Checked the ready pose, staff raise, release, and recovery. No lower-tier Mage frames. |
| Aftershock | Native grid and consistent Shieldbearer mace strike and recovery. The ring witnesses and their health bars stay in view. |

In both Tenfold Volley formats, zero-based frames `50, 65, 80, 94, 109, 122, 136, 150, 164, 178` at 24 fps show one sample from each flight in order. The first is from the middle to the upper-right Revenant. The tenth returns to the middle. These are sample frames, not flight start frames. Fireburst comparisons used frame `0`, every frame from `38` through `53`, and frames `90` and `137` at 24 fps in both formats.
