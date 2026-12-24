#!/usr/bin/env bash
# Builds one PHP version with its extensions in a container. Needs Docker, about 10 GB of disk and 6 GB of memory.
# Usage: php/build.sh VERSION OUT_DIR
#   WORK          optional folder that keeps the sources and libraries for the next try of the same version
#   JOBS          optional number of compiler processes; all processors without it
#   GITHUB_TOKEN  optional token without rights, because GitHub limits downloads without one
set -euo pipefail

# Prints the problem and stops.
fail() {
    echo "build.sh: $*" >&2
    exit 1
}

[ $# -eq 2 ] || fail "usage: build.sh VERSION OUT_DIR"
[[ $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "the version must look like 8.6.1"

here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$2" ${WORK:+"$WORK"}
out=$(realpath "$2")
work=$(realpath "${WORK:-$(mktemp -d "$out/.work-XXXXXX")}")
[ -n "${WORK:-}" ] || trap 'rm -rf "$work"' EXIT

docker build --quiet --platform linux/amd64 --tag wpsd-php-builder "$here"
docker run --rm --platform linux/amd64 --user "$(id -u):$(id -g)" --cpus "${JOBS:-$(nproc)}" \
    --env HOME=/work/home --env JOBS="${JOBS:-$(nproc)}" --env GITHUB_TOKEN \
    --volume "$here:/scripts:ro" --volume "$work:/work" --volume "$out:/out" \
    wpsd-php-builder /scripts/container-build.sh "$1" "$(cat "$here/revision")"
