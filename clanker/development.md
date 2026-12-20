# Develop Crownstone Pass

The checkout and the Wesnoth add-on are both named `wesnoth-crownstone`. Use a separate profile so the normal Wesnoth 1.18 profile can install the server copy without replacing your development link.

Run from the checkout root in Fish.

```fish
nix run .#dev
```

The launcher creates or reuses a link to this checkout in `~/.local/share/wesnoth-crownstone-dev`. Wesnoth reads local edits with its cache disabled. If the add-on path already points elsewhere or contains a copy, the launcher stops so you can inspect it.

Start Wesnoth as usual to play the server copy.
