#!/bin/sh
set -eu

base_ref=${1:-}
head_ref=${2:-HEAD}
script_dir=$(CDPATH= cd -- "$(dirname "$0")" && pwd)

if [ -z "$base_ref" ]; then
    printf 'Provide the first commit before the validation range.\n' >&2
    exit 1
fi

git rev-parse --verify "$base_ref^{commit}" >/dev/null
git rev-parse --verify "$head_ref^{commit}" >/dev/null

for commit in $(git rev-list --reverse "$base_ref..$head_ref"); do
    if ! git show -s --format='%B' "$commit" | "$script_dir/validate_commit_message.sh" -; then
        printf 'Invalid commit: %s %s\n' "$commit" "$(git show -s --format='%s' "$commit")" >&2
        exit 1
    fi
done

printf 'Validated Conventional Commits in %s..%s.\n' "$base_ref" "$head_ref"
