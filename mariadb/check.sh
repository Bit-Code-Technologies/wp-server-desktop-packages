#!/usr/bin/env bash
# Checks a built package: safe paths, only plain files, and every program starts on a clean Debian 12. Needs Docker.
# Usage: mariadb/check.sh PACKAGE
set -euo pipefail

IMAGE=debian:12-slim@sha256:8fc23199a66929a35c183c2592c022cd5a99f07fd512fc0e1b9cee4b7329fe2c
package=$(realpath "$1")

if tar -tzf "$package" | grep -E '^/|(^|/)\.\.(/|$)'; then
    echo "check.sh: the package has an unsafe path" >&2
    exit 1
fi
if tar -tvzf "$package" | grep -v '^[-d]'; then
    echo "check.sh: the package has a link or a special file" >&2
    exit 1
fi

# The text is checked, not the exit code: mariadb-upgrade ends with 1 after it prints its version.
docker run --rm --platform linux/amd64 --network none --volume "$package:/package.tar.gz:ro" "$IMAGE" sh -euc '
    mkdir /package
    tar -xzf /package.tar.gz -C /package --strip-components=1
    for program in /package/bin/*; do
        text=$("$program" --no-defaults --version 2>&1 || true)
        echo "$text" | grep -m1 -F -- "MariaDB" || { echo "check.sh: $program does not start: $text" >&2; exit 1; }
    done
'
