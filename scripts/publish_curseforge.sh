#!/usr/bin/env bash
set -euo pipefail

project_dir=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
dry_run=false

if [[ ${1:-} == "--dry-run" ]]; then
    dry_run=true
    tag=${2:-}
else
    tag=${1:-${GITHUB_REF_NAME:-}}
fi

if [[ -z $tag ]]; then
    printf 'Provide a stable or beta version tag.\n' >&2
    exit 1
fi

if [[ $tag =~ ^v([0-9]+\.[0-9]+\.[0-9]+)$ ]]; then
    base_version=${BASH_REMATCH[1]}
    version=$base_version
    release_type=release
elif [[ $tag =~ ^v([0-9]+\.[0-9]+\.[0-9]+)-beta\.([0-9]+)$ ]]; then
    base_version=${BASH_REMATCH[1]}
    version=${tag#v}
    release_type=beta
else
    printf 'Unsupported release tag: %s\n' "$tag" >&2
    printf 'Use vX.Y.Z for stable or vX.Y.Z-beta.N for beta.\n' >&2
    exit 1
fi

toc_path="$project_dir/AutoMod/AutoMod.toc"
toc_version=$(awk -F': ' '$1 == "## Version" { print $2; exit }' "$toc_path" | tr -d '\r')

if [[ $toc_version != "$base_version" ]]; then
    printf 'Tag version %s does not match TOC version %s.\n' "$base_version" "$toc_version" >&2
    exit 1
fi

interface_value=$(awk -F': ' '$1 == "## Interface" { print $2; exit }' "$toc_path" | tr -d '\r')
interface_value=${interface_value%%,*}
interface_value=${interface_value//[[:space:]]/}

if [[ ! $interface_value =~ ^1([0-9]{2})([0-9]{2})$ ]]; then
    printf 'Unsupported Classic Era interface value: %s\n' "$interface_value" >&2
    exit 1
fi

minor=$((10#${BASH_REMATCH[1]}))
patch=$((10#${BASH_REMATCH[2]}))
game_version="1.$minor.$patch"
metadata=$(printf '{"changelog":"AutoMod AI Profiles %s.","changelogType":"markdown","displayName":"AutoMod AI Profiles %s","gameVersionNames":["%s"],"releaseType":"%s"}' \
    "$version" "$version" "$game_version" "$release_type")

if [[ $dry_run == true ]]; then
    printf 'release_type=%s\n' "$release_type"
    printf 'version=%s\n' "$version"
    printf 'game_version=%s\n' "$game_version"
    printf 'metadata=%s\n' "$metadata"
    exit 0
fi

if [[ -z ${CURSEFORGE_PROJECT_ID:-} ]]; then
    printf 'CURSEFORGE_PROJECT_ID is not set.\n' >&2
    exit 1
fi

if [[ -z ${CURSEFORGE_API_TOKEN:-} ]]; then
    printf 'CURSEFORGE_API_TOKEN is not set in the release environment.\n' >&2
    exit 1
fi

archive_path=${AUTOMOD_ARCHIVE:-"$project_dir/dist/AutoMod.zip"}
if [[ ! -f $archive_path ]]; then
    printf 'Package not found: %s\n' "$archive_path" >&2
    exit 1
fi

api_base_url=${CURSEFORGE_API_BASE_URL:-https://wow.curseforge.com}
curl_bin=${CURSEFORGE_CURL_BIN:-curl}
response_file=$(mktemp)

cleanup() {
    rm -f "$response_file"
}

trap cleanup EXIT HUP INT TERM

if ! http_code=$("$curl_bin" --silent --show-error --retry 3 \
    --output "$response_file" \
    --write-out '%{http_code}' \
    --header "x-api-token: $CURSEFORGE_API_TOKEN" \
    --form "metadata=$metadata" \
    --form "file=@$archive_path" \
    "$api_base_url/api/projects/$CURSEFORGE_PROJECT_ID/upload-file"); then
    printf 'CurseForge upload request failed.\n' >&2
    exit 1
fi

if [[ $http_code != 200 ]]; then
    printf 'CurseForge upload failed with HTTP %s.\n' "$http_code" >&2
    if [[ -s $response_file ]]; then
        sed -n '1,20p' "$response_file" >&2
    fi
    exit 1
fi

if ! grep -Eq '"id"[[:space:]]*:' "$response_file"; then
    printf 'CurseForge returned success without a file ID.\n' >&2
    exit 1
fi

printf 'Uploaded AutoMod AI Profiles %s to the CurseForge %s channel.\n' "$version" "$release_type"
