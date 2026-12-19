# Combat feedback integration checks

Verified the integrated feedback from `1c28696` through `d4453ab` in Wesnoth 1.18.8. The standard, hero-rework, and private compact smoke tests passed. The scoreboard, shop, and Chain Arrow engine and replay suite also passed.

- The combat tests check actual HP changes and forecast parity, including elemental bonus damage, criticals, splash, temporary HP, and drain. Lifecycle checks cover effect expiry, cleanse, and respawn cleanup.
- The integrated drain fixture checks that fog hides the sound without changing HP. See the [aura capture report](capture/aura-366.md) for GUI coverage checks with fog, shroud, concealment, source removal, and viewer handoff.
- Offline Chromium decoded all 81 handbook posters and played all 162 MP4 and WebM sources through to the end. No remote requests, console errors, or failed loads occurred.
- The waveform check found one stock heal cue in each format of Second Wind, Radiant Mend, and Frost Mend, and two in each Rescue Beacon comparison (one in each take). The handbook labels those clips as having healing sound.

No new live multiplayer or save-resume verification was run for the combined revision. The shop proof still has a brief overlap between the debuff and XP captions; it does not affect damage, duration, or sidebar status.
