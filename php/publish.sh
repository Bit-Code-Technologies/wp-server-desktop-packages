#!/usr/bin/env bash
# Makes a release for each new package, then puts the new signed list on the branch php-list.
# Usage: GH_TOKEN=token PHP_LIST_KEY=key php/publish.sh LISTS_DIR PACKAGES_DIR
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
lists=$1 packages=$2
mkdir -p "$packages"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
(umask 077 && printf '%s\n' "$PHP_LIST_KEY" >"$work/key")

# Prints the tag of the package in folder $1.
tag_of() {
    jq --raw-output '"php-\(.version)-\(.revision)"' "$1/package.json"
}

# Prints true for a draft, false for a published release and nothing if there is no release $1.
draft_state() {
    gh release list --limit 1000 --json tagName,isDraft --jq ".[] | select(.tagName == \"$1\") | .isDraft"
}

# Puts file $1 on the branch php-list. Someone else's change in the meantime makes the push fail.
push_list() {
    if git fetch --quiet --depth 1 origin php-list; then
        git worktree add --quiet --detach "$work/list" FETCH_HEAD
    else
        git worktree add --quiet --orphan -b php-list "$work/list"
    fi
    cp "$1" "$work/list/php-list.txt"
    git -C "$work/list" add php-list.txt
    git -C "$work/list" -c user.name="github-actions[bot]" \
        -c user.email="41898282+github-actions[bot]@users.noreply.github.com" commit --quiet --message "Update the list of PHP versions"
    git -C "$work/list" push --quiet origin HEAD:refs/heads/php-list
}

missing=()
for folder in "$packages"/*/; do
    [ -f "$folder/package.json" ] || continue
    tag=$(tag_of "$folder")
    case $(draft_state "$tag") in
        # An earlier run stopped before it wrote the list. A published release cannot change, so its files count.
        false) gh release download "$tag" --pattern package.json --dir "$folder" --clobber ;;
        true)
            gh release delete "$tag" --yes
            missing+=("$folder")
            ;;
        *) missing+=("$folder") ;;
    esac
done

# Signed before a release is made, so that a wrong key or list stops everything.
"$here/versions.py" merge "$lists/branches.json" "$lists/php-list.txt" "$packages" "$work/key" "$work/new.txt"
[ -f "$work/new.txt" ] || exit 0
"$here/versions.py" verify "$work/new.txt" "$here/list-key.pem" >/dev/null

for folder in "${missing[@]}"; do
    tag=$(tag_of "$folder")
    # A draft first: a published release cannot get more files.
    gh release create "$tag" "$folder"/* --draft --target "$GITHUB_SHA" --title "PHP ${tag#php-}" --notes \
        "PHP for local sites in WP Server Desktop, built with StaticPHP. Not made or supported by The PHP Group."
    gh release edit "$tag" --draft=false
done
push_list "$work/new.txt"
