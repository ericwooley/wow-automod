#!/usr/bin/env bash
set -euo pipefail

script_dir=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
repository_dir=$(git rev-parse --show-toplevel)
cd "$repository_dir"

mode=${1:---next}
candidate_tag=
beta_number=

case "$mode" in
    --next)
        ;;
    --beta)
        beta_number=${2:-}
        if [[ ! $beta_number =~ ^[1-9][0-9]*$ ]]; then
            printf 'Provide a positive beta build number.\n' >&2
            exit 1
        fi
        ;;
    --stable-tag)
        candidate_tag=${2:-}
        if [[ ! $candidate_tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            printf 'Provide a stable tag in vX.Y.Z format.\n' >&2
            exit 1
        fi

        candidate_commit=$(git rev-parse --verify "$candidate_tag^{commit}")
        head_commit=$(git rev-parse HEAD)
        if [[ $candidate_commit != "$head_commit" ]]; then
            printf 'Stable tag %s does not point to the checked-out commit.\n' "$candidate_tag" >&2
            exit 1
        fi
        ;;
    *)
        printf 'Use --next, --beta BUILD, or --stable-tag TAG.\n' >&2
        exit 1
        ;;
esac

base_tag=
while IFS= read -r tag; do
    if [[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ && $tag != "$candidate_tag" ]]; then
        base_tag=$tag
        break
    fi
done < <(git tag --merged HEAD --sort=-version:refname)

if [[ -n $base_tag ]]; then
    base_version=${base_tag#v}
    base_ref=$base_tag
else
    toc_path=AutoMod/AutoMod.toc
    base_version=$(awk -F': ' '$1 == "## Version" { print $2; exit }' "$toc_path" | tr -d '\r')
    if [[ ! $base_version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        printf 'The TOC does not contain a valid base version.\n' >&2
        exit 1
    fi

    base_ref=$(git log --format='%H' -S"## Version: $base_version" -- "$toc_path" | tail -1)
    if [[ -z $base_ref ]]; then
        base_ref=$(git rev-list --max-parents=0 HEAD | tail -1)
    fi
fi

"$script_dir/validate_commit_range.sh" "$base_ref" HEAD >/dev/null

bump=patch
for commit in $(git rev-list --reverse "$base_ref..HEAD"); do
    subject=$(git show -s --format='%s' "$commit")
    case "$subject" in
        Merge\ *) continue ;;
    esac

    message=$(git show -s --format='%B' "$commit")
    if printf '%s\n' "$subject" | grep -Eq '^[a-z]+(\([^)]*\))?!: ' ||
        printf '%s\n' "$message" | grep -Eq '^BREAKING([ -])CHANGE: '; then
        bump=major
        break
    fi

    if [[ $bump == patch ]] && printf '%s\n' "$subject" | grep -Eq '^feat(\([^)]*\))?: '; then
        bump=minor
    fi
done

IFS=. read -r major minor patch <<< "$base_version"
case "$bump" in
    major)
        next_version="$((major + 1)).0.0"
        ;;
    minor)
        next_version="$major.$((minor + 1)).0"
        ;;
    patch)
        next_version="$major.$minor.$((patch + 1))"
        ;;
esac

if [[ -n $candidate_tag ]]; then
    candidate_version=${candidate_tag#v}
    if [[ $candidate_version != "$next_version" ]]; then
        printf 'Stable tag %s does not match calculated version v%s.\n' "$candidate_tag" "$next_version" >&2
        exit 1
    fi
    printf '%s\n' "$candidate_version"
elif [[ -n $beta_number ]]; then
    printf '%s-beta.%s\n' "$next_version" "$beta_number"
else
    printf '%s\n' "$next_version"
fi
