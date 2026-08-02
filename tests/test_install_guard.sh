#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

. ./scripts/install_guard.sh

classic_process='/Applications/World of Warcraft/_classic_era_/World of Warcraft.app/Contents/MacOS/World of Warcraft'
retail_process='/Applications/World of Warcraft/_retail_/World of Warcraft.app/Contents/MacOS/World of Warcraft'

if ! printf '%s\n' "$classic_process" | grep -Eq "$wow_classic_process_pattern"; then
    printf 'Classic Era process fixture did not match the install guard.\n' >&2
    exit 1
fi

if printf '%s\n' "$retail_process" | grep -Eq "$wow_classic_process_pattern"; then
    printf 'Retail process fixture unexpectedly matched the Classic Era guard.\n' >&2
    exit 1
fi

printf 'ok - install guard recognizes only the Classic Era path\n'
