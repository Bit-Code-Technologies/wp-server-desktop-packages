#!/usr/bin/env bash
# Gets the PHP versions of php.net, and our present list from the branch php-list. Before the first release there is none.
# Usage: php/get-lists.sh OUT_DIR
set -euo pipefail

mkdir -p "$1"
curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --retry 3 \
    --output "$1/branches.json" https://www.php.net/releases/branches.php

# Exit code 2 means that the branch does not exist; every other problem must stop the job.
found=0
git ls-remote --exit-code origin refs/heads/php-list >/dev/null || found=$?
case $found in
    0)
        git fetch --quiet --depth 1 origin +php-list:refs/remotes/origin/php-list
        git show origin/php-list:php-list.txt >"$1/php-list.txt"
        ;;
    2) echo "There is no list yet." ;;
    *) exit "$found" ;;
esac
