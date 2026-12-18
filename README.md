# Crownstone Pass

A two-lane MOBA scenario for up to 3v3 in Battle for Wesnoth 1.18.

## Quick start

From the repository root in Fish, install the add-on once, then launch Wesnoth:

```fish
set -l addons (nix develop --command wesnoth --userdata-path)/data/add-ons
mkdir -p "$addons"
ln -s "$PWD" "$addons/wesnoth_moba"
nix develop --command wesnoth
```

In Multiplayer, create **Crownstone Pass (up to 3v3)** with the **Crownstone Pass** era. Set unused hero slots to **Nobody**. See [play instructions](clanker/play.md) for details.
