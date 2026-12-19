# Handbook verification

Verified the [game design handbook](game-design.html) after the rank card and Guides changes.

- Chromium at 320 and 1280 pixels: Previous and Next work from the keyboard, the last rank prevents further navigation, and rank and video fragments reveal their card. No page-wide horizontal overflow.
- At 320 pixels with JavaScript disabled: all ranks remain visible in order, and all ten guides are visible without disclosures. Each hero links directly to its guide.
- Offline Chromium decoded all 81 posters and played each MP4 and forced WebM fallback end to end. No autoplay, remote requests, failed loads, or console errors.
- All 700 IDs are unique. IDs from before the redesign remain available. All 642 fragment and ARIA references and 255 local file targets resolve.
- The 19 refreshed proof sets match the handbook dimensions in both video formats and their posters. MP4 and WebM durations differ by at most 0.1 seconds to the precision of the capture metadata. Healing sound remains embedded in both formats; see [combat feedback verification](combat-feedback-371.md).
