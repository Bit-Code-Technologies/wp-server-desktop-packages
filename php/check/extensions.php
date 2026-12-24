<?php
/**
 * Checks that this is the PHP version in the first argument, and that every extension reports a real version; WordPress
 * ignores Imagick without one.
 */

$expected = [
    'apcu', 'bcmath', 'bz2', 'calendar', 'curl', 'dba', 'dom', 'event', 'exif', 'fileinfo', 'filter', 'ftp', 'gd', 'gettext',
    'gmp', 'iconv', 'igbinary', 'imagick', 'imap', 'intl', 'mbstring', 'memcached', 'mysqli', 'mysqlnd', 'Zend OPcache',
    'openssl', 'opentelemetry', 'pcntl', 'pdo_mysql', 'pgsql', 'phar', 'posix', 'protobuf', 'readline', 'redis', 'session',
    'shmop', 'simplexml', 'soap', 'sockets', 'sodium', 'sqlite3', 'ssh2', 'sysvmsg', 'sysvsem', 'sysvshm', 'tokenizer', 'xml',
    'xmlreader', 'xmlwriter', 'xsl', 'zip', 'zlib',
    'ldap', 'mailparse', 'pcov', 'pdo_pgsql', 'pdo_sqlite', 'tidy', 'timezonedb', 'xdebug',
];
$problems = PHP_VERSION === $argv[1] ? [] : ["this is PHP " . PHP_VERSION . ", not $argv[1]"];
foreach ($expected as $name) {
    if (!extension_loaded($name)) {
        $problems[] = "$name is missing";
    }
}
foreach (array_merge(get_loaded_extensions(), get_loaded_extensions(true)) as $name) {
    if (!preg_match('/^\D*\d/', (string) phpversion($name))) {
        $problems[] = "$name has no version: " . var_export(phpversion($name), true);
    }
}
if ($problems) {
    fwrite(STDERR, implode("\n", $problems) . "\n");
    exit(1);
}
if (igbinary_unserialize(igbinary_serialize(['a' => 1])) !== ['a' => 1] || !Memcached::HAVE_IGBINARY) {
    fwrite(STDERR, "igbinary does not work\n");
    exit(1);
}
if ((new PDO('sqlite::memory:'))->query('SELECT 1')->fetchColumn() != 1) {
    fwrite(STDERR, "pdo_sqlite does not work\n");
    exit(1);
}
echo 'PHP ', PHP_VERSION, ' with ', count(get_loaded_extensions()), " extensions\n";
