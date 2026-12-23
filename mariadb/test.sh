#!/usr/bin/env bash
# Tests build.sh with a tiny stand-in for the official archive; needs no network.
# Usage: mariadb/test.sh
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
VERSION=1.2.3
OFFICIAL="mariadb-$VERSION-linux-systemd-x86_64"
PACKAGE="mariadb-$VERSION-linux-x86_64"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
failures=0

# Prints the result of one test and counts a failure.
check() {
    local name=$1
    shift
    if "$@"; then echo "ok    $name"; else echo "FAIL  $name"; failures=$((failures + 1)); fi
}

# Makes a stand-in for the official archive in the download folder; $1 is a path to leave out.
make_official() {
    local root="$WORK/official/$OFFICIAL" program
    rm -rf "$WORK/official"
    mkdir -p "$root"/{bin,share/english,share/charsets,share/mroonga,share/german,mariadb-test} "$WORK/downloads"
    for program in mariadbd mariadb mariadb-admin mariadb-dump mariadb-check mariadb-upgrade my_print_defaults extra; do
        cp /bin/true "$root/bin/$program"
    done
    touch "$root"/{COPYING,THIRDPARTY,CREDITS,INSTALL-BINARY} "$root"/share/{one,two}.sql "$root/share/english/errmsg.sys" \
        "$root/share/charsets/Index.xml" "$root/share/mroonga/install.sql" "$root/share/german/errmsg.sys" "$root/mariadb-test/run"
    if [ -n "${1:-}" ]; then rm "$root/$1"; fi
    tar -czf "$WORK/downloads/$OFFICIAL.tar.gz" -C "$WORK/official" "$OFFICIAL"
    SHA256=$(sha256sum "$WORK/downloads/$OFFICIAL.tar.gz" | cut -d' ' -f1)
}

# Runs build.sh on the stand-in; the arguments are the version, the checksum and the name of the output folder.
build() {
    DOWNLOADS="$WORK/downloads" "$HERE/build.sh" "$1" "$2" "$WORK/$3" >"$WORK/log" 2>&1
}

# Succeeds if the build is refused with this text and leaves nothing in its output folder.
refused() {
    local text=$1
    shift
    if build "$@"; then return 1; fi
    grep -q -- "$text" "$WORK/log" && [ -z "$(ls -A "$WORK/$3" 2>/dev/null)" ]
}

# Succeeds if the package has exactly the expected files.
has_only_the_kept_files() {
    diff <(tar -tzf "$WORK/first/$PACKAGE.tar.gz" | grep -v '/$' | LC_ALL=C sort) - <<LIST
$PACKAGE/COPYING
$PACKAGE/CREDITS
$PACKAGE/NOTICE
$PACKAGE/THIRDPARTY
$PACKAGE/bin/mariadb
$PACKAGE/bin/mariadb-admin
$PACKAGE/bin/mariadb-check
$PACKAGE/bin/mariadb-dump
$PACKAGE/bin/mariadb-upgrade
$PACKAGE/bin/mariadbd
$PACKAGE/bin/my_print_defaults
$PACKAGE/share/charsets/Index.xml
$PACKAGE/share/english/errmsg.sys
$PACKAGE/share/one.sql
$PACKAGE/share/two.sql
LIST
}

# Succeeds if a build in a folder with the setgid bit gives the same bytes.
same_in_a_shared_folder() {
    mkdir "$WORK/shared" && chmod g+s "$WORK/shared"
    build "$VERSION" "$SHA256" shared && cmp "$WORK/first/$PACKAGE.tar.gz" "$WORK/shared/$PACKAGE.tar.gz"
}

# Succeeds if the note names the day of the changes, which the GPL asks for.
notice_has_a_date() {
    tar -xOzf "$WORK/first/$PACKAGE.tar.gz" "$PACKAGE/NOTICE" | grep -qE '^Changes, made on [0-9]{4}-[0-9]{2}-[0-9]{2}:$'
}

# Succeeds if the checksum file fits the package.
checksum_fits() {
    (cd "$WORK/first" && sha256sum --quiet -c "$PACKAGE.tar.gz.sha256")
}

make_official
check "a package is built" build "$VERSION" "$SHA256" first
check "it has only the kept files" has_only_the_kept_files
check "its checksum file fits" checksum_fits
sleep 1
check "a second build works" build "$VERSION" "$SHA256" second
check "both builds are the same" cmp "$WORK/first/$PACKAGE.tar.gz" "$WORK/second/$PACKAGE.tar.gz"
check "a shared folder changes nothing" same_in_a_shared_folder
check "the note has a date" notice_has_a_date
check "a wrong checksum is refused" refused "checksum" "$VERSION" "${SHA256//[0-9]/a}" wrong
check "a bad version is refused" refused "version" "../1.2.3" "$SHA256" bad-version
check "a bad checksum text is refused" refused "SHA-256" "$VERSION" "abc" bad-sum
make_official bin/mariadb-upgrade
check "a missing program is refused" refused "mariadb-upgrade" "$VERSION" "$SHA256" missing

[ "$failures" -eq 0 ]
