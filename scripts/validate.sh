#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

./scripts/test.sh
./tests/test_package.sh
./tests/test_curseforge_release.sh
./tests/test_release_version.sh

lua_runtime="${LUA_RUNTIME:-luajit}"

for lua_file in AutoMod/*.lua; do
    "$lua_runtime" -b "$lua_file" /dev/null
done

while IFS= read -r addon_file; do
    case "$addon_file" in
        ""|"##"*) continue ;;
    esac

    if [ ! -f "AutoMod/$addon_file" ]; then
        printf 'TOC references a missing file: %s\n' "$addon_file" >&2
        exit 1
    fi
done < AutoMod/AutoMod.toc

printf 'Validated tests, release workflows, package contents, Lua syntax, and TOC file references.\n'
