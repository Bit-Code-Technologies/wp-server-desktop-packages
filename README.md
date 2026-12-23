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
