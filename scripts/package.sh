#!/bin/sh
set -eu

project_dir=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
output_dir=${1:-"$project_dir/dist"}
archive_path="$output_dir/AutoMod.zip"
staging_dir=$(mktemp -d)

cleanup() {
    if [ -d "$staging_dir" ]; then
        rm -r "$staging_dir"
    fi
}

trap cleanup EXIT HUP INT TERM

mkdir -p "$staging_dir/AutoMod" "$output_dir"
cp -R "$project_dir/AutoMod/." "$staging_dir/AutoMod/"
cp "$project_dir/LICENSE" "$staging_dir/AutoMod/LICENSE"

(
    cd "$staging_dir"
    zip -qr AutoMod.zip AutoMod -x '*/.DS_Store'
)

unzip -t "$staging_dir/AutoMod.zip" >/dev/null
unzip -Z1 "$staging_dir/AutoMod.zip" | grep -Fx 'AutoMod/AutoMod.toc' >/dev/null
unzip -Z1 "$staging_dir/AutoMod.zip" | grep -Fx 'AutoMod/LICENSE' >/dev/null

cp "$staging_dir/AutoMod.zip" "$archive_path"

printf 'Packaged AutoMod AI Profiles at %s\n' "$archive_path"
