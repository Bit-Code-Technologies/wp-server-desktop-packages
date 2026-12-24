# Packages for WP Server Desktop

Programs that WP Server Desktop downloads when it sets up local WordPress sites. The files are in
[Releases](https://github.com/Bit-Code-Technologies/wp-server-desktop-packages/releases).

## MariaDB

The official Linux archive of MariaDB is about 410 MB. A local site needs only a small part of it. The package here is
about 24 MB:

- It has only the server, the command-line tools and the data files that a local site needs.
- Debug data is removed from the programs. Nothing is compiled again.
- It runs on x86_64 Linux with glibc 2.28 or newer, `libcrypt.so.1` and `libsystemd.so.0`.

This package is not made or supported by the MariaDB Foundation or MariaDB plc. MariaDB is a trademark of its owner.

### Check a package yourself

You need Docker. The build gives the same bytes each time, so your SHA-256 must be the one in the release.

```sh
DOWNLOADS=downloads mariadb/build-in-container.sh 11.8.10 \
  15ca40274597af84fa8f89f8248b37740c5a712c003df80b4c7b32a4486e2027 out
```

### Make a new release

1. Take both checksums from `archive.mariadb.org/mariadb-VERSION/`: `bintar-linux-systemd-x86_64/sha256sums.txt` and
   `source/sha256sums.txt`.
2. Set `CHANGED_ON` in `mariadb/build.sh` to the day of the release, and push.
3. Start **Release MariaDB** on the Actions page with the version and the checksums. Use a higher revision if this
   version already has a package.
4. Put the new address, size and SHA-256 in `crates/wpsd-local/src/programs.rs` of the app.

### Licenses

MariaDB Server is under the GNU General Public License, version 2. The license texts are in the package, and the
official source code is in the same release.

## PHP

One package for each PHP line from 8.1 up, built with [StaticPHP](https://github.com/crazywhalecc/static-php-cli). It has
the command-line program and PHP-FPM, with the extensions that WordPress uses. Extensions such as Xdebug are separate files.
The packages run on x86_64 Linux with glibc 2.17 or newer. They are not made or supported by The PHP Group.

### How new versions come

The workflow **PHP** runs every day:

1. It compares the versions of [php.net](https://www.php.net/releases/branches.php) with our list.
2. It builds each missing version and installs WordPress with it on an old Linux.
3. It makes a release for each version that passed, and puts the new list on the branch `php-list`.

When a version fails, the list keeps the version before it, and the workflow run is red.

### The list

WP Server Desktop reads [`php-list.txt`](https://raw.githubusercontent.com/Bit-Code-Technologies/wp-server-desktop-packages/php-list/php-list.txt).
The first line is an Ed25519 signature of all bytes after it. The app has the public key, `php/list-key.pem`, and ignores a
list with a wrong signature. The private key is the secret `PHP_LIST_KEY` of the environment `php-list`, which only `main`
can use. Never change the list by hand.

### Change something

- **The recipe** (extensions, corrections, StaticPHP): change it, then raise the number in `php/revision`. All lines are
  built again.
- **The PHP line for new sites:** `DEFAULT_LINE` in `php/versions.py`.
- **Try it here** (Docker, about 10 GB of disk):

```sh
WORK=work php/build.sh 8.6.1 out && php/check.sh 8.6.1 out
```

### Licenses

The license texts of PHP and of all libraries are in the package. The sources are in the same release. A build takes the
newest release of each library, and `downloads/.cache.json` in the sources says which one. PHP 8.1 is
different: it does not compile with OpenSSL 4, so it gets the newest OpenSSL 3.5.
