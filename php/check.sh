#!/usr/bin/env bash
# Checks the packages of one PHP version: safe files, every extension loads on an old Linux, and WordPress works. Needs
# Docker and the internet.
# Usage: php/check.sh VERSION OUT_DIR    (the folder that build.sh filled)
#   DOWNLOADS  optional folder that keeps WP-CLI and WordPress for the next check
set -euo pipefail

# The oldest system that we support, with glibc 2.28.
SYSTEM_IMAGE=debian:buster-slim@sha256:bb3dc79fddbca7e8903248ab916bb775c96ec61014b3d02b4f06043b604726dc
DB_IMAGE=mariadb:11.8.10@sha256:2b25eed044d8a905fc485627cd479a424b44561ae5f5a39b63cc3e89edbb20d8
WEB_IMAGE=caddy:2.11.4-alpine@sha256:6aeddd44c3078b0f9a35206472a11420648a79c184603ef95957d0a20044cb2b
WP_CLI_URL=https://github.com/wp-cli/wp-cli/releases/download/v3.0.1/wp-cli-3.0.1.phar
WP_CLI_SHA256=9fa301a5a49818abc77f5a0c70656978487cefc53150c1abc3ac2562d733a161
here=$(cd "$(dirname "$0")" && pwd)
version=$1
out=$(realpath "$2")
work=$(mktemp -d)
downloads=${DOWNLOADS:-$work/downloads}
mkdir -p "$downloads"
downloads=$(realpath "$downloads")
name="wpsd-php-check-$$"

# Removes everything that this check made.
clean_up() {
    docker rm --force --volumes "$name-db" "$name-web" >/dev/null 2>&1 || true
    docker network rm "$name" >/dev/null 2>&1 || true
    rm -rf "$work"
}
trap clean_up EXIT

# Prints the problem and stops.
fail() {
    echo "check.sh: $*" >&2
    exit 1
}

for package in "$out"/*-linux-x86_64.tar.gz; do
    if tar -tzf "$package" | grep -E '^/|(^|/)\.\.(/|$)'; then fail "$package has an unsafe path"; fi
    if tar -tvzf "$package" | grep -v '^[-d]'; then fail "$package has a link or a special file"; fi
    tar -xzf "$package" -C "$work"
done
mkdir "$work/php" "$work/site"
mv "$work"/php-*/*.so "$work/php/"
mv "$work"/php-*/php "$work"/php-*/php-fpm "$work/php/"
[ -f "$downloads/wp-cli.phar" ] || curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --retry 3 \
    --output "$downloads/wp-cli.phar" "$WP_CLI_URL"
echo "$WP_CLI_SHA256  $downloads/wp-cli.phar" | sha256sum --check --status || fail "the checksum of WP-CLI is wrong"

docker network create "$name" >/dev/null
docker run --rm --detach --name "$name-db" --network "$name" --network-alias db --tmpfs /var/lib/mysql \
    --env MARIADB_ALLOW_EMPTY_ROOT_PASSWORD=1 --env MARIADB_DATABASE=wp "$DB_IMAGE" >/dev/null
docker run --rm --detach --name "$name-web" --network "$name" --network-alias web --volume "$work/site:/site:ro" \
    --volume "$here/check/Caddyfile:/etc/caddy/Caddyfile:ro" "$WEB_IMAGE" >/dev/null
docker run --rm --platform linux/amd64 --network "$name" --network-alias php --user "$(id -u):$(id -g)" --env HOME=/site \
    --env WP_CLI_CACHE_DIR=/downloads --volume "$downloads:/downloads" \
    --volume "$work/php:/php:ro" --volume "$here/check:/check:ro" --volume "$work/site:/site" \
    "$SYSTEM_IMAGE" /check/inside.sh "$version"
