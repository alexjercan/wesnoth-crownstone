---
name: crownstone-html
description: Create or revise standalone offline HTML reference pages, balance proposals, tables, and upgrade trees in the Crownstone Pass style. Use for Crownstone HTML documentation, not Wesnoth game UI or gameplay code.
---

# Crownstone HTML

Use [assets/template.html](assets/template.html) as the starting point. It contains the reusable CSS and classic JavaScript inline so the finished page is one file. See [Resistance comparison](../../../clanker/game-design.html#comparison) for comparisons and view controls, and [Heroes](../../../clanker/game-design.html#heroes) for jump links, role tags, and branch cards. The template works without the reference page.

## Copy and adapt

1. From the project root, copy the template to a new destination. For example, in Fish:

   ```fish
   set report_dir (mktemp -d)
   cp -i .agents/skills/crownstone-html/assets/template.html $report_dir/my-report.html
   ```

   For an installed copy elsewhere, find `assets/template.html` relative to this `SKILL.md`. When revising a page, copy only the relevant CSS and markup into the requested file. Do not overwrite another page with the template.
2. Replace the sample title, eyebrow, page heading, links, and content. Keep one `h1`, named navigation if useful, and an ordered heading hierarchy. State whether the page describes live rules or a proposal. Remove unused sections, styles, and controls.
3. Keep the `<style>` in `<head>` and any classic `<script>` at the end of `<body>`. Use system fonts and inline data. Do not add a CDN, remote assets, libraries, modules, `fetch`, a local server, or a build step. Keep optional navigation links usable when their targets exist; essential content must travel with the file.

## Reuse the patterns

- Use the template's near-black background, tinted surfaces, mint links and focus rings, and pale text. Use blue for tanks, mint for support, and amber for attack roles, with text labels. Use signs and text to explain positive and negative values; do not rely on color alone.
- Wrap wide tables in `.scroll`. Keep the wrapper keyboard focusable and name it with `aria-labelledby` pointing to the unique caption ID. Keep real captions and `scope="col"` and `scope="row"` headers. Align numbers with `.number` and keep units explicit. Let prose wrap and keep horizontal scrolling inside the table region, not across the whole page.
- Use `.cards` and `.card` for summaries or branches. Use an `article` heading and an `ol` for ordered upgrade ranks. Keep native controls with labels, a fieldset and legend for related choices, visible keyboard focus, and one short status message for a view change.
- Put the default view and essential content in HTML. Hide script-only controls with `hidden` until setup succeeds. If the page needs no interactivity, remove the controls and script entirely.
- Start each handler from its own section and named table or card grid. In the template, `#comparison` owns `[data-resistance-table]`, and only `td[data-resistance]` inside that table gets a percent sign. Keep the `data-resistance` values in percentage points and compute from those unchanged values, not from already formatted text. If you rename an ID, hook, radio group, or mode, update its matching markup and script together. Give each copy of a component unique IDs and radio group names.
- Never use a document-wide `tbody tr` selector to format data or select metric cells by column position alone. Keep formatting rules for percentages, XP, and gold separate even when they share one table. For generated content, use `createElement`, `textContent`, and `append` within the owned container; do not interpolate data into `innerHTML`.

## Verify the result

- Open the copied HTML as `file://` with the network disabled. Confirm the page needs no requests and reports no console errors.
- At a narrow width, confirm cards stack, controls wrap, focus is visible, and only the wide table scrolls horizontally. Use Tab to reach scroll regions and the radio group, and arrow keys to switch views.
- Toggle all views and return to the default. For the unmodified example, blade goes from `+15%` to `+30%` and back, and impact goes from `-15%` to `0%` and back. XP must stay `8` and gold must stay `3 gold`. For adapted pages, check exact values in each unit before and after each interaction.
- Disable JavaScript and reload. Confirm the default table, notes, and cards still work and the inactive controls stay hidden.
