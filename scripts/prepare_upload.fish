#!/usr/bin/env fish
# Install a release for manual upload from the normal Wesnoth profile.

argparse --max-args=1 'h/help' 'b/build=' -- $argv; or exit 1
set -l usage 'Usage: scripts/prepare_upload.fish [release.zip | --build vMAJOR.MINOR.PATCH]'
if set -q _flag_help
    echo "$usage"
    echo '--build packages the checkout into dist/ before preparing the upload.'
    echo 'Prompts for the Wesnoth upload version and forum username. Does not publish.'
    exit 0
end
if set -q _flag_build; and test (count $argv) -gt 0
    echo "$usage" >&2
    exit 1
end

set -l script_dir (path dirname (status filename))
set -l zip "$argv[1]"
if set -q _flag_build
    set zip (python3 "$script_dir/package_release.py" "$_flag_build"); or exit 1
    echo "Built: $zip"
else if test -z "$zip"
    read --prompt-str 'Release ZIP path: ' zip; or exit 1
end
if not test -f "$zip"
    echo "Release ZIP not found: $zip" >&2
    exit 1
end
set zip (realpath -- "$zip"); or exit 1
set -l userdata (wesnoth --userdata-path); or exit 1
if not string match -q '/*' -- "$userdata"
    echo 'Wesnoth did not report an absolute userdata directory.' >&2
    exit 1
end
set -l addons "$userdata/data/add-ons"
set -l installed "$addons/wesnoth-crownstone"
if test -L "$installed"
    echo "Refusing to replace a symlink: $installed" >&2
    exit 1
end
if test -e "$installed"; and not test -f "$installed/_main.cfg"
    echo "Refusing to replace a path that is not a Wesnoth add-on: $installed" >&2
    exit 1
end

read --prompt-str 'Wesnoth forum username: ' -l author; or exit 1
read --prompt-str 'Wesnoth upload version (X.Y.Z): ' -l upload_version; or exit 1
mkdir -p -- "$addons"; or exit 1
# Keep the staged and previous copies outside the add-on search path.
set -l staging (mktemp -d "$userdata/crownstone-upload.XXXXXXXX"); or exit 1
set -l staged "$staging/wesnoth-crownstone"
set -l backup "$staging/previous-install"
python3 -m zipfile -e "$zip" "$staging"; or exit 1
python3 "$script_dir/prepare_pbl.py" "$staged" --author "$author" --version "$upload_version"; or exit 1

if test -d "$installed"
    mv -T --no-clobber -- "$installed" "$backup"; or exit 1
    if not test -d "$backup"
        echo "Could not back up the existing install: $installed" >&2
        exit 1
    end
end
if not mv -T --no-clobber -- "$staged" "$installed"; or test -e "$staged"
    if test -d "$backup"
        mv -T --no-clobber -- "$backup" "$installed"
        if test -d "$backup"
            echo "Previous install remains at: $backup" >&2
        end
    end
    echo "Could not install the staged release: $staged" >&2
    exit 1
end

if test -d "$backup"
    echo "Previous install saved at: $backup"
else
    rmdir -- "$staging" 2>/dev/null
end
echo "Ready: $installed"
echo 'Open Wesnoth > Add-ons > Publish add-on for Crownstone.'
