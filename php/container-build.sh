#!/usr/bin/env bash
# Builds PHP and its extensions inside the image of the Dockerfile, and packs them into /out. build.sh starts it.
# Usage: container-build.sh VERSION REVISION
set -euo pipefail
export LC_ALL=C TZ=UTC
umask 022

VERSION=$1 REVISION=$2
SYSTEM=linux-x86_64
NAME="php-$VERSION-$REVISION"
SPC=/work/spc
# Always inside PHP.
INSIDE=apcu,bcmath,bz2,calendar,ctype,curl,dba,dom,event,exif,fileinfo,filter,ftp,gd,gettext,gmp,iconv,igbinary,imagick
INSIDE+=,imap,intl,mbregex,mbstring,memcached,mysqli,mysqlnd,opcache,openssl,opentelemetry,pcntl,pdo,pdo_mysql,pgsql,phar
INSIDE+=,posix,protobuf,readline,redis,session,shmop,simplexml,soap,sockets,sodium,sqlite3,ssh2,sysvmsg,sysvsem,sysvshm
INSIDE+=,tokenizer,xml,xmlreader,xmlwriter,xsl,zip,zlib
# Files that the user can add; StaticPHP builds these, and extensions.sh the others.
SEPARATE=ldap,tidy,pdo_sqlite,pdo_pgsql

export SPC_TARGET=x86_64-linux-gnu.2.17 SPC_CONCURRENCY="$JOBS"
# The compiler's headers have this function for every glibc, so configure would use it on 2.17 too.
export ac_cv_have_decl_epoll_pwait2=no

# Packs folder $1/$2 into /out/$2-$SYSTEM.tar.gz.
pack() {
    tar --create --sort=name --format=ustar --owner=0 --group=0 --numeric-owner --mtime="@$built_at" --directory "$1" "$2" |
        gzip --no-name --best >"/out/$2-$SYSTEM.tar.gz"
}

# Prints the address, size and checksum of file $1 of the release as JSON.
describe() {
    local base=https://github.com/Bit-Code-Technologies/wp-server-desktop-packages/releases/download
    jq --null-input --arg url "$base/$NAME/$(basename "$1")" --argjson bytes "$(stat --format=%s "$1")" \
        --arg sha256 "$(sha256sum "$1" | cut -d' ' -f1)" '{url: $url, bytes: $bytes, sha256: $sha256}'
}

mkdir -p "$HOME"
[ -d "$SPC" ] || cp -R /spc "$SPC"
cd "$SPC"
export PATH="$SPC/bin:$PATH"
bin/spc doctor --auto-fix --no-interaction
bin/spc build:php "$INSIDE" --build-shared="$SEPARATE" --build-cli --build-fpm \
    --dl-with-php="$VERSION" --dl-parallel=8 --dl-retry=3 --no-interaction
bin/spc dump-license --for-extensions="$INSIDE,$SEPARATE" --dump-dir=/work/licenses --no-interaction
/scripts/extensions.sh "$VERSION" "$SPC" /work/extensions

rm -rf /work/packages
built_at=$(stat --format=%Y buildroot/bin/php)
mkdir -p "/work/packages/$NAME"
cp buildroot/bin/php buildroot/bin/php-fpm /work/extensions/timezonedb.so "/work/packages/$NAME/"
cp -R /work/licenses "/work/packages/$NAME/licenses"
cp /work/extensions/licenses/* "/work/packages/$NAME/licenses/"
pack /work/packages "$NAME"

extensions='{}'
for file in buildroot/modules/*.so /work/extensions/*.so; do
    extension=$(basename "$file" .so)
    [ "$extension" != timezonedb ] || continue
    folder="$NAME-$extension"
    mkdir -p "/work/packages/$folder"
    cp "$file" "/work/packages/$folder/"
    strip --strip-debug "/work/packages/$folder/$extension.so"
    pack /work/packages "$folder"
    extensions=$(jq --arg name "$extension" --argjson file "$(describe "/out/$folder-$SYSTEM.tar.gz")" \
        '.[$name] = $file' <<<"$extensions")
done

# Some licenses ask for the sources; the compiler itself is not part of PHP.
tar --create --file "/out/$NAME-sources.tar" --exclude='*zig-*' --directory "$SPC" downloads --directory /work/extensions sources
jq --null-input --arg version "$VERSION" --argjson revision "$REVISION" --arg system "$SYSTEM" \
    --argjson php "$(describe "/out/$NAME-$SYSTEM.tar.gz")" --argjson extensions "$extensions" \
    '{version: $version, revision: $revision, systems: {($system): {php: $php, extensions: $extensions}}}' >/out/package.json
