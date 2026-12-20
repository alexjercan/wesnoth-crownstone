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

1. Close Wesnoth. To build a ZIP from the current checkout and prepare it for upload in one step, run:

   ```fish
   scripts/prepare_upload.fish --build v0.1.0-beta.1
   ```

   This names the ZIP in `dist/`. It does not create a Git tag or publish a GitHub Release. To prepare an existing release ZIP instead, pass its path:

   ```fish
   scripts/prepare_upload.fish ~/Downloads/wesnoth-crownstone-v0.1.0-beta.1.zip
   ```

   The script prompts for your **Wesnoth forum username**. It uses the GitHub release version from the ZIP name, including any beta suffix, and removes only the leading `v`. For example, `v0.1.0-beta.4` uploads as `0.1.0-beta.4`. If you renamed the ZIP, enter the release version at the prompt.

   Choose a version higher than the last Wesnoth upload. Wesnoth sorts suffixes as text and treats a suffix as newer than the same number without a suffix. After `0.1.0-beta.4`, `0.1.0-beta.5` and `0.1.1` are both newer.

   The script unpacks the ZIP, generates `_server.pbl` from [`packaging/_server.pbl.in`](../packaging/_server.pbl.in), and installs the release in your normal Wesnoth profile. It prints the backup path if it replaced a previous install. It refuses to replace a development symlink. Keep `_server.pbl` out of Git and the public ZIP.

2. Open **Add-ons** in Wesnoth 1.18, connect to the official server, and select **Publish add-on** for Crownstone. Enter your forum password when Wesnoth prompts for it. Check that a clean profile can download the add-on and open both maps.

GitHub never uploads to the Wesnoth server. For updates, release a new GitHub tag and generate metadata for the new Wesnoth version before uploading the new package.
