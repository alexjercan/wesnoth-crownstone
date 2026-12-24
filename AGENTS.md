# AGENTS.md

Follow the [project conventions and verification steps](clanker/conventions.md). Keep project documentation, including Markdown guides and HTML design pages, in [`clanker/`](clanker/). Do not create a `docs/` directory.

Support fresh matches, current saves, and current replays. Older saves and replays have no guarantees. Do not add migrations, compatibility paths, compatibility tests, or version gates for them. Do not add internal rules, schema, or protocol version fields. Keep version metadata that external tools require.

## Player-facing effect text

- Say what the effect does. If it applies to all targets, omit the target scope. If it applies to a subset, name only the targets it affects: `only against heroes`, `only against creeps`, or `against heroes and creeps`. Do not list unaffected targets or add exclusions in parentheses.
- Use `per strike` for effects that apply whenever the unit strikes. Mention initiating combat or retaliation only when the effect is limited to one of them.
- Name heroes, creeps, and structures directly when the distinction matters. Do not call structures units or use `mobile units` as a target category.
- Effects stack unless stated otherwise. Mention only stacking restrictions, such as `Does not stack`, and name the scope if it matters. Do not explain default behavior in parentheses.
