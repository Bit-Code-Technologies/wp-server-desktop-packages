#!/usr/bin/env bash
# Builds the extensions that StaticPHP does not know, or not for every PHP version. container-build.sh starts it.
# Usage: extensions.sh PHP_VERSION SPC_DIR OUT_DIR
set -euo pipefail

VERSION=$1 ROOT=$2/buildroot OUT=$3
export PATH="$2/pkgroot/x86_64-linux/zig:$ROOT/bin:$PATH"
export CC=zig-cc CXX=zig-c++ CFLAGS="-fPIC -O2 -I$ROOT/include" LDFLAGS="-L$ROOT/lib"
PECL=https://pecl.php.net/get

# Xdebug has no release for PHP 8.6 yet; this commit allows 8.2 to 8.6.
XDEBUG_NEW=(https://github.com/xdebug/xdebug/archive/61a5212380bbd6f4f173ac4b869ba43fc8f5168f.tar.gz
    8631c07be81319b21ddf1c345d4ffe6340f32566544b63b5b7617f76cc4b760f)
XDEBUG=("$PECL/xdebug-3.5.3.tgz" f073de91bea046106abf4d6071c963ea71e58571df6ce58948ceca89d121cb2d)
PCOV=("$PECL/pcov-1.0.12.tgz" 23255c8c9335a9636ccb743f5302436a97a582a0bbde9869485be911bbc15da8)
MAILPARSE=("$PECL/mailparse-3.2.3.tgz" abd4264cea71c6c3cf317f30415760e7648542d440087528105c53c41c09679b)
# Always the newest: an old one would be worse than the time zones inside PHP. So it has no fixed checksum.
TIMEZONEDB=("$PECL/timezonedb" "")

# Downloads the source of extension $1 from $2, checks SHA-256 $3 if there is one, and builds $1.so.
build() {
    local name=$1 url=$2 sha256=$3 archive="$OUT/sources/$1.tar.gz" source="$OUT/build/$1"
    curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --retry 3 --output "$archive" "$url"
    [ -z "$sha256" ] || echo "$sha256  $archive" | sha256sum --check --status || {
        echo "extensions.sh: the checksum of $name is wrong" >&2
        return 1
    }
    mkdir -p "$source"
    # A PECL archive has package.xml beside the folder with the source.
    tar --extract --gzip --file "$archive" --directory "$source" --strip-components=1 --exclude=package.xml
    (cd "$source" && phpize && ./configure --with-php-config="$ROOT/bin/php-config" && make -j"$JOBS") >"$OUT/build/$name.log" 2>&1 || {
        tail -n 40 "$OUT/build/$name.log" >&2
        return 1
    }
    cp "$source/modules/$name.so" "$OUT/"
    cp "$source/LICENSE" "$OUT/licenses/ext-$name.txt"
}

rm -rf "$OUT"
mkdir -p "$OUT"/{sources,build,licenses}
[[ $VERSION != 8.6.* ]] || XDEBUG=("${XDEBUG_NEW[@]}")
build xdebug "${XDEBUG[@]}"
build pcov "${PCOV[@]}"
build mailparse "${MAILPARSE[@]}"
build timezonedb "${TIMEZONEDB[@]}"
