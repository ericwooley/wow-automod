#!/bin/sh
set -eu

: "${CURSEFORGE_TEST_CURL_LOG:?}"

response_path=
: > "$CURSEFORGE_TEST_CURL_LOG"

while [ "$#" -gt 0 ]; do
    printf '%s\n' "$1" >> "$CURSEFORGE_TEST_CURL_LOG"
    if [ "$1" = "--output" ]; then
        response_path=$2
        shift
        printf '%s\n' "$1" >> "$CURSEFORGE_TEST_CURL_LOG"
    fi
    shift
done

if [ -z "$response_path" ]; then
    printf 'The upload command did not provide a response file.\n' >&2
    exit 1
fi

printf '{"id":4242}\n' > "$response_path"
printf '200'
