#!/bin/sh
set -eu

message_file=${1:-}
if [ -z "$message_file" ]; then
    printf 'Provide a commit message file or standard input.\n' >&2
    exit 1
fi

if [ "$message_file" = "-" ]; then
    subject=$(sed -n '1p')
else
    subject=$(sed -n '1p' "$message_file")
fi

case "$subject" in
    Merge\ *) exit 0 ;;
esac

pattern='^(build|chore|ci|docs|feat|fix|perf|refactor|revert|style|test)(\([a-z0-9][a-z0-9._/-]*\))?!?: .+'

if ! printf '%s\n' "$subject" | grep -Eq "$pattern"; then
    printf 'Commit message must use Conventional Commits.\n' >&2
    printf 'Example: feat(minimap): add profile notes\n' >&2
    exit 1
fi
