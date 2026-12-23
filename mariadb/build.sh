#!/usr/bin/env bash
# Builds a small MariaDB package from the official archive: only the files a local site needs, without debug data.
# Usage: mariadb/build.sh VERSION SHA256 OUT_DIR
#   SHA256     checksum of the official archive
#   DOWNLOADS  optional folder that keeps the official archive for the next build
set -euo pipefail
export LC_ALL=C TZ=UTC
umask 022

# The day of the changes, for the note in the package; set it for each new release.
CHANGED_ON=2026-12-24

KEEP=(
    bin/mariadbd
    bin/mariadb
    bin/mariadb-admin
    bin/mariadb-dump
    bin/mariadb-check
    bin/mariadb-upgrade
    bin/my_print_defaults
    'share/*.sql'
    'share/english/*'
    'share/charsets/*'
    COPYING
    THIRDPARTY
    CREDITS
)

# Prints the problem and stops.
fail() {
    echo "build.sh: $*" >&2
    exit 1
}

# Stops if file $1 does not have the expected checksum.
verify() {
    echo "$SHA256  $1" | sha256sum --check --status || fail "the checksum of $1 is wrong"
}

# Puts the official archive at $1, unless it is there already, and checks it.
fetch() {
    local archive=$1
    if [ ! -f "$archive" ]; then
        curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --retry 3 \
            --output "$archive.part" "$URL"
        verify "$archive.part"
        mv "$archive.part" "$archive"
    fi
    verify "$archive"
}

# Writes the note about our changes, which the GPL asks for, to $1.
write_notice() {
    cat >"$1" <<NOTICE
This is a smaller copy of MariaDB Server $VERSION. It is not made or supported by the MariaDB Foundation or MariaDB plc.

Made from:  $URL
SHA-256:    $SHA256

Changes, made on $CHANGED_ON:
- Only the files in this package were kept.
- Debug data was removed from the programs in bin/ with "strip --strip-debug".
Nothing was compiled again.

MariaDB Server is free software under the GNU General Public License, version 2. The text is in COPYING, and the
licenses of the included libraries are in THIRDPARTY. There is no warranty.

The source code, mariadb-$VERSION.tar.gz, and the script that made this package are at the same place as the package:
https://github.com/Bit-Code-Technologies/wp-server-desktop-packages/releases
NOTICE
}

# Packs folder $1/$NAME into $2 with the same bytes each time; $3 is the time that all files get.
pack() {
    tar --create --sort=name --format=ustar --owner=0 --group=0 --numeric-owner --mtime="@$3" --directory "$1" "$NAME" |
        gzip --no-name --best >"$2"
}

[ $# -eq 3 ] || fail "usage: build.sh VERSION SHA256 OUT_DIR"
VERSION=$1 SHA256=$2 OUT_DIR=$3
[[ $VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "the version must look like 11.8.10"
[[ $SHA256 =~ ^[0-9a-f]{64}$ ]] || fail "SHA-256 must be 64 digits 0-9 and a-f"

OFFICIAL="mariadb-$VERSION-linux-systemd-x86_64"
NAME="mariadb-$VERSION-linux-x86_64"
URL="https://archive.mariadb.org/mariadb-$VERSION/bintar-linux-systemd-x86_64/$OFFICIAL.tar.gz"

mkdir -p "$OUT_DIR"
work=$(mktemp -d "$OUT_DIR/.build-XXXXXX")
trap 'rm -rf "$work"' EXIT
downloads=${DOWNLOADS:-$work}
mkdir -p "$downloads" "$work/$NAME"

fetch "$downloads/$OFFICIAL.tar.gz"
tar --extract --gzip --file "$downloads/$OFFICIAL.tar.gz" --directory "$work/$NAME" --strip-components=1 \
    --no-same-owner --wildcards --no-wildcards-match-slash "${KEEP[@]/#/$OFFICIAL/}"
[ -z "$(find "$work/$NAME" ! -type f ! -type d)" ] || fail "the archive has links or special files"

time=$(stat --format=%Y "$work/$NAME/bin/mariadbd")
strip --strip-debug "$work/$NAME"/bin/*
write_notice "$work/$NAME/NOTICE"
chmod -R u=rwX,go=rX,ug-s "$work/$NAME"

pack "$work" "$work/$NAME.tar.gz" "$time"
(cd "$work" && sha256sum "$NAME.tar.gz" >"$NAME.tar.gz.sha256")
mv "$work/$NAME.tar.gz" "$work/$NAME.tar.gz.sha256" "$OUT_DIR/"
cat "$OUT_DIR/$NAME.tar.gz.sha256"
