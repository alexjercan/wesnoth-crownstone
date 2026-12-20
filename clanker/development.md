# Develop Crownstone Pass

The checkout directory can have any name, including `wesnoth-crownstone`. Wesnoth loads the add-on under the fixed directory name `wesnoth_moba`. Use a separate profile so the normal Wesnoth 1.18 profile can install the server copy under that same name.

## Link and launch the checkout

Run from the checkout root in Fish. Run the `ln` command only once. If it reports that the link already exists, inspect the target before replacing it.

```fish
set -l profile "$HOME/.local/share/wesnoth-crownstone-dev"
set -l addons "$profile/userdata/data/add-ons"
mkdir -p "$addons"
ln -sT "$PWD" "$addons/wesnoth_moba"

nix develop --command wesnoth --nocache \
    --userdata-dir "$profile/userdata" \
    --userconfig-dir "$profile/config" \
    --usercache-dir "$profile/cache"
```

On later launches, skip `ln`. Start Wesnoth as usual, without the profile options, to play the server copy.

## Move an existing checkout

Close sessions that use the old path. From another shell, run:

```fish
cd /home/alex/personal
mv -T --no-clobber wesnoth-moba wesnoth-crownstone
cd /home/alex/personal/wesnoth-crownstone
git worktree repair
```

Run the link setup above from the new path. If your normal profile still contains the old development link, inspect it and remove **only the symlink**. Do not remove a server-installed directory.

```fish
set -l old_link /home/alex/.local/share/wesnoth/1.18/data/add-ons/wesnoth_moba
if test -L "$old_link"; and test (readlink "$old_link") = /home/alex/personal/wesnoth-moba
    unlink "$old_link"
end
```
