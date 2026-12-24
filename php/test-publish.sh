#!/usr/bin/env bash
# Tests publish.sh with a local git repository and a stand-in for gh; needs no network.
# Usage: php/test-publish.sh
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
failures=0

# Prints the result of one test and counts a failure.
check() {
    local name=$1
    shift
    if "$@"; then echo "ok    $name"; else echo "FAIL  $name"; failures=$((failures + 1)); fi
}

# Makes the files of a build of version $1 in $2.
make_package() {
    local name="php-$1-1" extension
    mkdir -p "$2"
    for extension in "" -ldap -mailparse -pcov -pdo_pgsql -pdo_sqlite -tidy -xdebug; do
        echo "$1$extension" >"$2/$name$extension-linux-x86_64.tar.gz"
    done
    echo sources >"$2/$name-sources.tar"
}

# Starts a new test: an empty repository, no releases, and the builds of the given versions.
start() {
    rm -rf "$WORK/origin.git" "$WORK/repo" "$WORK/github"
    mkdir -p "$WORK/github"/{artifacts,releases}
    git init --quiet --bare "$WORK/origin.git"
    git clone --quiet "$WORK/origin.git" "$WORK/repo" 2>/dev/null
    cp -R "$HERE" "$WORK/repo/php"
    cp "$WORK/public.pem" "$WORK/repo/php/list-key.pem"
    echo 1 >"$WORK/repo/php/revision"
    local version
    for version in "$@"; do make_package "$version" "$WORK/github/artifacts/package-$version"; done
}

# Runs publish.sh for the versions in the JSON array $1; $2 is the result of the build job.
publish() {
    (cd "$WORK/repo" && VERSIONS=$1 BUILD_RESULT=$2 PHP_LIST_KEY=${KEY:-$(<"$WORK/key.pem")} PATH="$WORK/bin:$PATH" \
        GITHUB=$WORK/github GITHUB_RUN_ID=7 GITHUB_REPOSITORY=o/r GITHUB_SHA=main php/publish.sh) >"$WORK/log" 2>&1
}

# Succeeds if the list on the branch has exactly these versions and number $1.
list_is() {
    local list
    list=$(git -C "$WORK/origin.git" show php-list:php-list.txt | tail -n +2) || return 1
    [ "$(jq --compact-output '[.number, .lines[].version]' <<<"$list")" = "$1" ]
}

# Succeeds if there is no list.
no_list() { ! git -C "$WORK/origin.git" rev-parse --quiet --verify php-list >/dev/null; }

# Succeeds if publish.sh refuses this run and says $1.
refused() {
    local text=$1
    shift
    if publish "$@"; then return 1; fi
    grep -q -- "$text" "$WORK/log"
}

# Succeeds if the checksum in the list is the one of the published file.
checksum_fits() {
    local file="php-$1-1-linux-x86_64.tar.gz" sum
    sum=$(sha256sum "$WORK/github/releases/php-$1-1/$file" | cut -d' ' -f1)
    grep -qF "$sum" <<<"$(git -C "$WORK/origin.git" show php-list:php-list.txt)"
}

mkdir "$WORK/bin"
cat >"$WORK/bin/gh" <<'GH'
#!/usr/bin/env bash
# A stand-in for GitHub: artifacts and releases are folders; a draft has a file .draft beside it.
set -euo pipefail
releases=$GITHUB/releases
case "$1 $2" in
    "api --paginate") ls "$GITHUB/artifacts" ;;
    "run download") mkdir -p "$7" && cp -R "$GITHUB/artifacts/$5/." "$7" ;;
    "release list")
        [ ! -f "$GITHUB/broken" ] || { echo "HTTP 502" >&2; exit 1; }
        tag=$(grep -o 'php-[0-9.]*-[0-9]*' <<<"$*")
        [ ! -d "$releases/$tag" ] || { [ -f "$releases/$tag.draft" ] && echo true || echo false; }
        ;;
    "release download") mkdir -p "$5" && cp "$releases/$3"/* "$5" ;;
    "release delete") rm -r "${releases:?}/$3" "$releases/$3.draft" ;;
    "release create")
        tag=$3
        mkdir "$releases/$tag" && touch "$releases/$tag.draft"
        shift 3
        while [ "${1#--}" = "$1" ]; do cp "$1" "$releases/$tag/" && shift; done
        ;;
    "release edit") rm "$releases/$3.draft" ;;
    *) echo "unexpected: gh $*" >&2 && exit 1 ;;
esac
GH
cat >"$WORK/bin/curl" <<'CURL'
#!/usr/bin/env bash
# A stand-in for php.net; the last but one argument is the output file.
end=2030-12-31T00:00:00+00:00
jq --null-input --arg end "$end" '[["8.6", "8.6.1"], ["8.4", "8.4.29"]] | map({branch: .[0], latest: .[1], state: "stable",
    active_support_end: $end, security_support_end: $end})' >"${@: -2:1}"
CURL
chmod +x "$WORK/bin"/*
openssl genpkey -algorithm ed25519 -out "$WORK/key.pem" 2>/dev/null
openssl pkey -in "$WORK/key.pem" -pubout -out "$WORK/public.pem"

start 8.6.1 8.4.29
check "two builds are published" publish '["8.6.1","8.4.29"]' success
check "the list has both" list_is '[1,"8.6.1","8.4.29"]'
check "the checksum is the one of the file" checksum_fits 8.6.1
check "a repeated run works" publish '["8.6.1","8.4.29"]' success
check "it changes nothing" list_is '[1,"8.6.1","8.4.29"]'
check "a run without a build works" publish '[]' skipped
make_package 8.6.2 "$WORK/github/artifacts/package-8.6.2"
check "a single build is published" publish '["8.6.2"]' success
check "the list has it" list_is '[2,"8.6.2","8.4.29"]'
check "its release exists" checksum_fits 8.6.2

start 8.4.29
check "one failed build does not stop the other" publish '["8.6.1","8.4.29"]' failure
check "the list has only the good one" list_is '[1,"8.4.29"]'

start 8.4.29
check "a lost package is an error" refused "8.6.1 was not built" '["8.6.1","8.4.29"]' success

start 8.4.29
make_package 8.4.29 "$WORK/github/releases/php-8.4.29-1"
echo "from the first run" >"$WORK/github/releases/php-8.4.29-1/php-8.4.29-1-linux-x86_64.tar.gz"
check "a published release is used again" publish '["8.4.29"]' success
check "with its own checksum" checksum_fits 8.4.29

start 8.4.29
make_package 8.4.29 "$WORK/github/releases/php-8.4.29-1"
echo old >"$WORK/github/releases/php-8.4.29-1/php-8.4.29-1-linux-x86_64.tar.gz"
touch "$WORK/github/releases/php-8.4.29-1.draft"
check "a draft is replaced" publish '["8.4.29"]' success
check "by the new file" grep -q "8.4.29" "$WORK/github/releases/php-8.4.29-1/php-8.4.29-1-linux-x86_64.tar.gz"

start 8.4.29
echo '{}' >"$WORK/github/artifacts/package-8.4.29/package.json"
check "an extra file is refused" refused "unexpected files" '["8.4.29"]' success
check "and nothing is listed" no_list

start 8.4.29
touch "$WORK/github/broken"
check "an error of GitHub is not 'no release'" refused "HTTP 502" '["8.4.29"]' success

start 8.4.29
KEY=$(openssl genpkey -algorithm ed25519)
check "a wrong key is refused" refused "signature" '["8.4.29"]' success
check "before a release is made" test -z "$(ls "$WORK/github/releases")"

[ "$failures" -eq 0 ]
