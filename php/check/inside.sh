#!/bin/bash
# The part of check.sh that runs on the old system: loads every extension, then installs WordPress and opens it through PHP-FPM.
# Usage: inside.sh VERSION
set -euo pipefail

SEPARATE=(ldap mailparse pcov pdo_pgsql pdo_sqlite tidy timezonedb)
settings=(-d zend_extension=/php/xdebug.so -d xdebug.mode=off)
for extension in "${SEPARATE[@]}"; do settings+=(-d "extension=/php/$extension.so"); done
/php/php -n "${settings[@]}" /check/extensions.php "$1"
/php/php-fpm -n "${settings[@]}" -m >/site/fpm.txt 2>&1
for extension in xdebug "${SEPARATE[@]}"; do
    grep -qix "$extension" /site/fpm.txt || { echo "php-fpm does not load $extension:" >&2; cat /site/fpm.txt >&2; exit 1; }
done

# WP-CLI takes the path of the site address from the folder where it starts.
mkdir /site/www
cd /site/www
# Runs WP-CLI and stops at the first PHP message.
wp() {
    /php/php -n -d memory_limit=512M -d display_errors=stderr -d error_reporting=-1 /downloads/wp-cli.phar "$@" \
        2>/site/errors.txt || { cat /site/errors.txt >&2; exit 1; }
    if [ -s /site/errors.txt ]; then cat /site/errors.txt >&2; exit 1; fi
}
wp core download --quiet
/php/php -n /check/wait-for-db.php
wp config create --dbname=wp --dbuser=root --dbhost=db --quiet --extra-php <<<"define('WP_DEBUG', true);
define('WP_DEBUG_LOG', '/site/messages.txt'); define('WP_DEBUG_DISPLAY', false);"
wp core install --url=http://web:8080 --title=Check --admin_user=admin --admin_password=admin \
    --admin_email=admin@example.com --skip-email
wp eval-file /check/images.php
mkdir wp-content/mu-plugins
cp /check/no-network.php wp-content/mu-plugins/
/php/php-fpm -n "${settings[@]}" --nodaemonize --fpm-config /check/fpm.conf 2>/site/fpm.txt &
trap 'kill $!' EXIT
/php/php -n /check/pages.php || { cat /site/fpm.txt >&2; exit 1; }
if [ -s /site/messages.txt ]; then
    echo "PHP messages from WordPress:" >&2
    cat /site/messages.txt >&2
    exit 1
fi
echo "all checks passed"
