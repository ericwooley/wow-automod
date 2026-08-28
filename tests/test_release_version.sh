#!/bin/sh
set -eu

project_dir=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
test_dir=$(mktemp -d)
test_repo="$test_dir/repository"

cleanup() {
    rm -r "$test_dir"
}

trap cleanup EXIT HUP INT TERM

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

assert_equal() {
    actual=$1
    expected=$2
    message=$3

    if [ "$actual" != "$expected" ]; then
        printf '%s Expected %s, received %s.\n' "$message" "$expected" "$actual" >&2
        exit 1
    fi
}

printf 'feat(ui): add controls\n' | "$project_dir/scripts/validate_commit_message.sh" -
printf 'feat(ui)!: replace controls\n' | "$project_dir/scripts/validate_commit_message.sh" -
printf 'Merge branch '\''main'\''\n' | "$project_dir/scripts/validate_commit_message.sh" -

if printf 'Update controls\n' | "$project_dir/scripts/validate_commit_message.sh" - >/dev/null 2>&1; then
    fail 'Commit validation must reject a subject without a Conventional Commit type.'
fi

mkdir -p "$test_repo/AutoMod"
git init -q "$test_repo"
git -C "$test_repo" config user.name 'Release Test'
git -C "$test_repo" config user.email 'release-test@example.com'
git -C "$test_repo" config core.hooksPath "$test_dir/no-hooks"
git -C "$test_repo" config commit.gpgSign false
git -C "$test_repo" config tag.gpgSign false
printf '## Interface: 11509\n## Version: 1.2.3\n' > "$test_repo/AutoMod/AutoMod.toc"
printf 'baseline\n' > "$test_repo/change.txt"
git -C "$test_repo" add AutoMod/AutoMod.toc change.txt
git -C "$test_repo" commit -q -m 'chore: establish release baseline'
git -C "$test_repo" tag v1.2.3

printf 'fix\n' >> "$test_repo/change.txt"
git -C "$test_repo" add change.txt
git -C "$test_repo" commit -q -m 'fix: correct profile loading'
patch_version=$(cd "$test_repo" && "$project_dir/scripts/next_release_version.sh" --next)
assert_equal "$patch_version" '1.2.4' 'A fix commit must select a patch version.'

beta_version=$(cd "$test_repo" && "$project_dir/scripts/next_release_version.sh" --beta 42)
assert_equal "$beta_version" '1.2.4-beta.42' 'A beta build must include its run number.'

printf 'feature\n' >> "$test_repo/change.txt"
git -C "$test_repo" add change.txt
git -C "$test_repo" commit -q -m 'feat: add profile sharing'
minor_version=$(cd "$test_repo" && "$project_dir/scripts/next_release_version.sh" --next)
assert_equal "$minor_version" '1.3.0' 'A feature commit must select a minor version.'

printf 'breaking\n' >> "$test_repo/change.txt"
git -C "$test_repo" add change.txt
git -C "$test_repo" commit -q -m 'refactor: replace the profile format' -m 'BREAKING CHANGE: profiles use a new record format.'
major_version=$(cd "$test_repo" && "$project_dir/scripts/next_release_version.sh" --next)
assert_equal "$major_version" '2.0.0' 'A breaking commit must select a major version.'

git -C "$test_repo" tag v2.1.0
if (cd "$test_repo" && "$project_dir/scripts/next_release_version.sh" --stable-tag v2.1.0) >/dev/null 2>&1; then
    fail 'A stable tag must match the calculated version.'
fi
git -C "$test_repo" tag -d v2.1.0 >/dev/null

git -C "$test_repo" tag v2.0.0
stable_version=$(cd "$test_repo" && "$project_dir/scripts/next_release_version.sh" --stable-tag v2.0.0)
assert_equal "$stable_version" '2.0.0' 'A matching stable tag must be accepted.'

printf 'invalid\n' >> "$test_repo/change.txt"
git -C "$test_repo" add change.txt
git -C "$test_repo" commit -q -m 'invalid commit subject'
if (cd "$test_repo" && "$project_dir/scripts/next_release_version.sh" --next) >/dev/null 2>&1; then
    fail 'Automatic versioning must reject nonconforming commits.'
fi

test -f .github/workflows/validate.yml || fail 'The repository must validate commit messages in CI.'
grep -F 'pull_request:' .github/workflows/validate.yml >/dev/null ||
    fail 'Commit validation must run for pull requests.'
grep -F './scripts/validate_commit_range.sh "$BASE_SHA" "$GITHUB_SHA"' .github/workflows/validate.yml >/dev/null ||
    fail 'CI must validate each commit in the selected range.'

printf 'ok - Conventional Commits select automatic semantic versions\n'
