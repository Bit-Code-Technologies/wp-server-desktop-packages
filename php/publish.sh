#!/usr/bin/env bash
# Makes a release for each package that this workflow run built, then puts the new signed list on the branch php-list.
# Runs only in the publish job.
#   VERSIONS      JSON array of the versions that the run wanted to build
#   BUILD_RESULT  "success" if all of them were built
#   PHP_LIST_KEY  the private key for the list
#   GH_TOKEN, GITHUB_RUN_ID, GITHUB_REPOSITORY, GITHUB_SHA
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
revision=$(<"$here/revision")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/packages"
(umask 077 && printf '%s\n' "$PHP_LIST_KEY" >"$work/key")

# Prints true for a draft, false for a published release and nothing if there is no release $1.
draft_state() {
    gh release list --limit 1000 --json tagName,isDraft --jq ".[] | select(.tagName == \"$1\") | .isDraft"
}

# Puts file $1 on the branch php-list. It fails if the branch changed after get-lists.sh read it.
push_list() {
    if [ -f "$work/lists/php-list.txt" ]; then
        git worktree add --quiet --detach "$work/list" origin/php-list
    else
        git worktree add --quiet --orphan -b php-list "$work/list"
    fi
    cp "$1" "$work/list/php-list.txt"
    git -C "$work/list" add php-list.txt
    git -C "$work/list" -c user.name="github-actions[bot]" \
        -c user.email="41898282+github-actions[bot]@users.noreply.github.com" commit --quiet --message "Update the list of PHP versions"
    git -C "$work/list" push --quiet origin HEAD:refs/heads/php-list
    git worktree remove --force "$work/list"
}

# Read again: a repeated job must not start from the list of the first try.
"$here/get-lists.sh" "$work/lists"

built=$(gh api --paginate "repos/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID/artifacts" --jq '.artifacts[].name')
new=()
for version in $(jq --raw-output '.[]' <<<"$VERSIONS"); do
    if ! grep -qxF "package-$version" <<<"$built"; then
        echo "PHP $version was not built."
        [ "$BUILD_RESULT" != success ] || exit 1
        continue
    fi
    tag="php-$version-$revision"
    state=$(draft_state "$tag")
    if [ "$state" = false ]; then
        # An earlier run stopped before it wrote the list. A published release cannot change, so its files count.
        gh release download "$tag" --dir "$work/packages/$version"
        continue
    fi
    [ "$state" != true ] || gh release delete "$tag" --yes
    gh run download "$GITHUB_RUN_ID" --name "package-$version" --dir "$work/packages/$version"
    new+=("$version")
done

# Signed before a release is made, so that a wrong key, list or file stops everything.
"$here/versions.py" merge "$work/lists/branches.json" "$work/lists/php-list.txt" "$work/packages" "$revision" "$work/key" "$work/new.txt"
[ -f "$work/new.txt" ] || exit 0
"$here/versions.py" verify "$work/new.txt" "$here/list-key.pem" >/dev/null

for version in "${new[@]}"; do
    tag="php-$version-$revision"
    # A draft first: a published release cannot get more files.
    gh release create "$tag" "$work/packages/$version"/* --draft --target "$GITHUB_SHA" --title "PHP $version, package $revision" \
        --notes "PHP for local sites in WP Server Desktop, built with StaticPHP. Not made or supported by The PHP Group."
    gh release edit "$tag" --draft=false
done
push_list "$work/new.txt"
