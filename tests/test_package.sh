#!/bin/sh
set -eu

project_dir=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
package_dir=$(mktemp -d)

cleanup() {
    rm -r "$package_dir"
}

trap cleanup EXIT HUP INT TERM

"$project_dir/scripts/package.sh" "$package_dir" >/dev/null

archive_path="$package_dir/AutoMod.zip"
extracted_license="$package_dir/LICENSE"

unzip -t "$archive_path" >/dev/null
unzip -Z1 "$archive_path" | grep -Fx 'AutoMod/AutoMod.toc' >/dev/null
unzip -Z1 "$archive_path" | grep -Fx 'AutoMod/LICENSE' >/dev/null
unzip -p "$archive_path" AutoMod/LICENSE > "$extracted_license"
cmp "$project_dir/LICENSE" "$extracted_license"

if unzip -Z1 "$archive_path" | grep -F '/.DS_Store' >/dev/null; then
    printf 'Package contains .DS_Store metadata.\n' >&2
    exit 1
fi

if unzip -Z1 "$archive_path" | awk -F/ '$1 != "AutoMod" { found = 1 } END { exit found }'; then
    :
else
    printf 'Package contains an unexpected top-level path.\n' >&2
    exit 1
fi

versioned_dir="$package_dir/versioned"
AUTOMOD_PACKAGE_VERSION='9.8.7-beta.6' "$project_dir/scripts/package.sh" "$versioned_dir" >/dev/null
if ! unzip -p "$versioned_dir/AutoMod.zip" AutoMod/AutoMod.toc | grep -Fx '## Version: 9.8.7-beta.6' >/dev/null; then
    printf 'Package version override did not update the packaged TOC.\n' >&2
    exit 1
fi

printf 'ok - package contains the addon and MIT license\n'
