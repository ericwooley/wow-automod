#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

assert_contains() {
    value=$1
    expected=$2
    message=$3

    printf '%s\n' "$value" | grep -F "$expected" >/dev/null || fail "$message"
}

toc_version=$(awk -F': ' '$1 == "## Version" { print $2; exit }' AutoMod/AutoMod.toc)
test_dir=$(mktemp -d)

cleanup() {
    rm -r "$test_dir"
}

trap cleanup EXIT HUP INT TERM

stable_output=$(./scripts/publish_curseforge.sh --dry-run "v$toc_version")
assert_contains "$stable_output" 'release_type=release' 'Stable tags must create release files.'
assert_contains "$stable_output" "version=$toc_version" 'Stable tags must use the TOC version.'
assert_contains "$stable_output" 'game_version=1.15.9' 'Uploads must target the current Classic Era version.'
assert_contains "$stable_output" '"releaseType":"release"' 'Stable metadata must use the release channel.'

beta_output=$(./scripts/publish_curseforge.sh --dry-run "v$toc_version-beta.1")
assert_contains "$beta_output" 'release_type=beta' 'Beta tags must create beta files.'
assert_contains "$beta_output" "version=$toc_version-beta.1" 'Beta metadata must retain the beta number.'
assert_contains "$beta_output" '"releaseType":"beta"' 'Beta metadata must use the beta channel.'

if ./scripts/publish_curseforge.sh --dry-run "v$toc_version-alpha.1" >/dev/null 2>&1; then
    fail 'Alpha tags must not upload through the release workflow.'
fi

if ./scripts/publish_curseforge.sh --dry-run 'v99.0.0' >/dev/null 2>&1; then
    fail 'The tag base version must match the TOC version.'
fi

./scripts/package.sh "$test_dir" >/dev/null
upload_log="$test_dir/upload.log"
upload_output=$(CURSEFORGE_API_TOKEN='test-token' \
    CURSEFORGE_PROJECT_ID='1672419' \
    CURSEFORGE_CURL_BIN="$PWD/tests/fixtures/fake_curseforge_curl.sh" \
    CURSEFORGE_TEST_CURL_LOG="$upload_log" \
    AUTOMOD_ARCHIVE="$test_dir/AutoMod.zip" \
    ./scripts/publish_curseforge.sh "v$toc_version-beta.1")

assert_contains "$upload_output" 'CurseForge beta channel' 'A successful beta upload must report its channel.'
grep -F 'https://wow.curseforge.com/api/projects/1672419/upload-file' "$upload_log" >/dev/null ||
    fail 'The upload must use the World of Warcraft project endpoint.'
grep -F '"releaseType":"beta"' "$upload_log" >/dev/null ||
    fail 'The upload request must send beta metadata.'
grep -F "file=@$test_dir/AutoMod.zip" "$upload_log" >/dev/null ||
    fail 'The upload request must send the verified addon package.'

grep -F "      - 'v*'" .github/workflows/release.yml >/dev/null ||
    fail 'The release workflow must run for version tags.'
grep -F "if: github.ref == 'refs/heads/main'" .github/workflows/release.yml >/dev/null ||
    fail 'Routine main pushes must keep their GitHub release job.'
grep -F 'gh release create "$tag" dist/AutoMod.zip' .github/workflows/release.yml >/dev/null ||
    fail 'Routine main pushes must continue publishing the addon package.'
grep -F 'environment: release' .github/workflows/release.yml >/dev/null ||
    fail 'CurseForge uploads must use the release environment.'
grep -F 'CURSEFORGE_PROJECT_ID: '\''1672419'\''' .github/workflows/release.yml >/dev/null ||
    fail 'The workflow must use the AutoMod AI Profiles project ID.'
grep -F 'CURSEFORGE_API_TOKEN: ${{ secrets.CURSEFORGE_API_TOKEN }}' .github/workflows/release.yml >/dev/null ||
    fail 'The workflow must read the CurseForge token from the release environment.'
grep -F './scripts/publish_curseforge.sh "$GITHUB_REF_NAME"' .github/workflows/release.yml >/dev/null ||
    fail 'The workflow must publish the verified package for the pushed tag.'

printf 'ok - CurseForge release channels map tags to beta and stable files\n'
