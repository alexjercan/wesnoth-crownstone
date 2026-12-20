# Release Crownstone Pass

## Publish a GitHub Release

1. Push the release commit to GitHub. Check that **Test and package Crownstone** passes. Pull requests, default-branch pushes, and manual runs can build the ZIP without publishing it.
2. Before the first public release, test a clean Wesnoth 1.18 install with two clients through draft, shop, rank-up, and match end. CI checks the unpacked ZIP headlessly on Pass and Lake. It does not replace this multiplayer check.
3. Tag the tested commit and push that tag. Use `v0.1.0-beta.1` for the first public beta, or `v0.1.0` for a normal release.

   ```fish
   git tag -a v0.1.0-beta.1 -m 'Crownstone Pass 0.1.0 beta 1'
   git push origin v0.1.0-beta.1
   ```

4. After the tag checks pass, download `wesnoth-crownstone-v0.1.0-beta.1.zip` from GitHub Releases. Beta, alpha, and RC tags are marked as prereleases. The ZIP contains one `wesnoth-crownstone/` directory, with Pass, Lake, and the shared era. It excludes developer scenarios, playtest variants, tests, and publishing metadata.

To build the same ZIP locally from a clean checkout of the tagged commit:

```fish
python3 scripts/package_release.py v0.1.0-beta.1
```

## Upload to the Wesnoth 1.18 Add-ons server

1. Unpack the release ZIP into `data/add-ons/` under the path printed by `wesnoth --userdata-path`. Use a clean copy, not a symlink to the developer checkout. Keep the directory name `wesnoth-crownstone`. Use a [separate development profile](development.md) for the source checkout.
2. From the source checkout, generate `_server.pbl` in the unpacked copy. Enter your **Wesnoth forum username**, not your GitHub username unless they match. Set the Wesnoth upload version explicitly. For an update, use a higher `X.Y.Z` version than the last Wesnoth upload. Do not derive it by stripping the beta suffix from the GitHub tag.

   ```fish
   set -l addons (wesnoth --userdata-path)/data/add-ons
   read --prompt-str 'Wesnoth forum username: ' -l author
   python3 scripts/prepare_pbl.py "$addons/wesnoth-crownstone" --author "$author" --version 0.1.0
   ```

   The script reads [`packaging/_server.pbl.in`](../packaging/_server.pbl.in) and refuses to replace an existing file unless you pass `--replace`. It does not ask for or store your password. Keep the generated `_server.pbl` out of Git and the public ZIP.

3. Open **Add-ons** in Wesnoth 1.18, connect to the official server, and select **Publish add-on** for Crownstone. Enter your forum password when Wesnoth prompts for it. Check that a clean profile can download the add-on and open both maps.

GitHub never uploads to the Wesnoth server. For updates, release a new GitHub tag and generate metadata for the new Wesnoth version before uploading the new package.
