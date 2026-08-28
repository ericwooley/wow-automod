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
beta_version="$toc_version-beta.1"
test_dir=$(mktemp -d)

cleanup() {
    rm -r "$test_dir"
}

trap cleanup EXIT HUP INT TERM

stable_output=$(./scripts/publish_curseforge.sh --dry-run release "$toc_version")
assert_contains "$stable_output" 'release_type=release' 'Stable tags must create release files.'
assert_contains "$stable_output" "version=$toc_version" 'Stable tags must use the TOC version.'
assert_contains "$stable_output" 'game_version=1.15.9' 'Uploads must target the current Classic Era version.'
assert_contains "$stable_output" '"releaseType":"release"' 'Stable metadata must use the release channel.'

beta_output=$(./scripts/publish_curseforge.sh --dry-run beta "$beta_version")
assert_contains "$beta_output" 'release_type=beta' 'Beta tags must create beta files.'
assert_contains "$beta_output" "version=$beta_version" 'Beta metadata must retain the beta number.'
assert_contains "$beta_output" '"releaseType":"beta"' 'Beta metadata must use the beta channel.'

if ./scripts/publish_curseforge.sh --dry-run alpha "$toc_version-alpha.1" >/dev/null 2>&1; then
    fail 'Alpha tags must not upload through the release workflow.'
fi

if ./scripts/publish_curseforge.sh --dry-run release "$beta_version" >/dev/null 2>&1; then
    fail 'The stable channel must reject beta versions.'
fi

AUTOMOD_PACKAGE_VERSION="$beta_version" ./scripts/package.sh "$test_dir" >/dev/null
upload_log="$test_dir/upload.log"
upload_output=$(CURSEFORGE_API_TOKEN='test-token' \
    CURSEFORGE_PROJECT_ID='1672419' \
    CURSEFORGE_CURL_BIN="$PWD/tests/fixtures/fake_curseforge_curl.sh" \
    CURSEFORGE_TEST_CURL_LOG="$upload_log" \
    AUTOMOD_ARCHIVE="$test_dir/AutoMod.zip" \
    ./scripts/publish_curseforge.sh beta "$beta_version")

assert_contains "$upload_output" 'CurseForge beta channel' 'A successful beta upload must report its channel.'
grep -F 'https://wow.curseforge.com/api/projects/1672419/upload-file' "$upload_log" >/dev/null ||
    fail 'The upload must use the World of Warcraft project endpoint.'
grep -F '"releaseType":"beta"' "$upload_log" >/dev/null ||
    fail 'The upload request must send beta metadata.'
grep -F "file=@$test_dir/AutoMod.zip" "$upload_log" >/dev/null ||
    fail 'The upload request must send the verified addon package.'

grep -F 'workflow_dispatch:' .github/workflows/release.yml >/dev/null ||
    fail 'Stable releases must support a manual workflow run.'
grep -F "if: github.event_name == 'push'" .github/workflows/release.yml >/dev/null ||
    fail 'Routine main pushes must keep their GitHub release job.'
grep -F 'gh release create "$tag" dist/AutoMod.zip' .github/workflows/release.yml >/dev/null ||
    fail 'Routine main pushes must continue publishing the addon package.'
grep -F 'environment: release' .github/workflows/release.yml >/dev/null ||
    fail 'CurseForge uploads must use the release environment.'
grep -F 'CURSEFORGE_PROJECT_ID: '\''1672419'\''' .github/workflows/release.yml >/dev/null ||
    fail 'The workflow must use the AutoMod AI Profiles project ID.'
grep -F 'CURSEFORGE_API_TOKEN: ${{ secrets.CURSEFORGE_API_TOKEN }}' .github/workflows/release.yml >/dev/null ||
    fail 'The workflow must read the CurseForge token from the release environment.'
grep -F './scripts/next_release_version.sh --beta "$GITHUB_RUN_NUMBER"' .github/workflows/release.yml >/dev/null ||
    fail 'Each main push must calculate a beta version.'
grep -F './scripts/publish_curseforge.sh beta "${{ steps.version.outputs.version }}"' .github/workflows/release.yml >/dev/null ||
    fail 'Each main push must upload a CurseForge beta.'
grep -F 'STABLE_TAG: ${{ inputs.tag }}' .github/workflows/release.yml >/dev/null ||
    fail 'A manual run must pass its tag through the environment.'
grep -F './scripts/next_release_version.sh --stable-tag "$STABLE_TAG"' .github/workflows/release.yml >/dev/null ||
    fail 'A manual run must validate its stable tag.'
grep -F './scripts/publish_curseforge.sh release "${{ steps.version.outputs.version }}"' .github/workflows/release.yml >/dev/null ||
    fail 'A manual run must upload a stable CurseForge release.'

printf 'ok - CurseForge release channels publish main pushes as beta and manual tags as stable\n'
