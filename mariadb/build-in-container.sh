#!/usr/bin/env bash
# Runs build.sh in one fixed image, so that every computer gets the same bytes. Needs Docker.
# Usage: DOWNLOADS=folder mariadb/build-in-container.sh VERSION SHA256 OUT_DIR
set -euo pipefail

IMAGE=buildpack-deps:bookworm@sha256:7b33840603e93b1a5ce7bcca1ea536e8bfcc2c2916f176a361641678fb125e4a
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$3" "$DOWNLOADS"

docker run --rm --platform linux/amd64 --user "$(id -u):$(id -g)" --env DOWNLOADS=/downloads \
    --volume "$here:/scripts:ro" --volume "$(realpath "$DOWNLOADS"):/downloads" --volume "$(realpath "$3"):/out" \
    "$IMAGE" /scripts/build.sh "$1" "$2" /out
