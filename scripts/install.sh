#!/bin/sh
set -eu

script_dir="$(CDPATH= cd -- "$(dirname "$0")" && pwd)"
project_dir="$(dirname "$script_dir")"
source_dir="$project_dir/AutoMod"
addons_dir="${WOW_CLASSIC_ERA_ADDONS_DIR:-/Applications/World of Warcraft/_classic_era_/Interface/AddOns}"
target_dir="$addons_dir/AutoMod"
backup_root="${WOW_AUTOMOD_BACKUP_DIR:-$(dirname "$addons_dir")/AutoMod Backups}"
timestamp="$(date '+%Y%m%dT%H%M%S')"
backup_dir="$backup_root/AutoMod-$timestamp"
failed_dir="$backup_root/AutoMod-failed-$timestamp"

. "$script_dir/install_guard.sh"

if wow_classic_is_running; then
    printf 'Refusing to install while World of Warcraft Classic is running.\n' >&2
    exit 1
fi

if [ ! -f "$source_dir/AutoMod.toc" ]; then
    printf 'AutoMod AI Profiles source is missing: %s\n' "$source_dir" >&2
    exit 1
fi

if [ "$(basename "$addons_dir")" != "AddOns" ]; then
    printf 'AddOn destination must end in AddOns: %s\n' "$addons_dir" >&2
    exit 1
fi

if [ ! -d "$addons_dir" ]; then
    printf 'WoW AddOns directory does not exist: %s\n' "$addons_dir" >&2
    exit 1
fi

"$script_dir/validate.sh"

mkdir -p "$backup_root"

had_existing=0
if [ -e "$target_dir" ]; then
    if [ -e "$backup_dir" ]; then
        printf 'Backup destination already exists: %s\n' "$backup_dir" >&2
        exit 1
    fi

    mv "$target_dir" "$backup_dir"
    had_existing=1
fi

if ! cp -R "$source_dir" "$target_dir"; then
    if [ -e "$target_dir" ]; then
        mv "$target_dir" "$failed_dir"
    fi
    if [ "$had_existing" -eq 1 ]; then
        mv "$backup_dir" "$target_dir"
    fi
    printf 'Install failed; the previous installation was restored.\n' >&2
    exit 1
fi

printf 'Installed AutoMod AI Profiles to %s\n' "$target_dir"
if [ "$had_existing" -eq 1 ]; then
    printf 'Previous installation moved to %s\n' "$backup_dir"
fi
