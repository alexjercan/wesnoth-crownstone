# Develop Crownstone Pass

The checkout and the Wesnoth add-on are both named `wesnoth-crownstone`. Use a separate profile so the normal Wesnoth 1.18 profile can install the server copy without replacing your development link.

## Link and launch the checkout

Run from the checkout root in Fish. Run the `ln` command only once. If it reports that the link already exists, inspect the target before replacing it.

```fish
set -l profile "$HOME/.local/share/wesnoth-crownstone-dev"
set -l addons "$profile/userdata/data/add-ons"
mkdir -p "$addons"
ln -sT "$PWD" "$addons/wesnoth-crownstone"

nix develop --command wesnoth --nocache \
    --userdata-dir "$profile/userdata" \
    --userconfig-dir "$profile/config" \
    --usercache-dir "$profile/cache"
```

On later launches, skip `ln`. Start Wesnoth as usual, without the profile options, to play the server copy.
