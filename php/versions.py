#!/usr/bin/env python3
"""Decides which PHP versions must be built, and writes the signed list that WP Server Desktop reads.

Usage:
  versions.py pending BRANCHES LIST REVISION          prints the versions to build as a JSON array
  versions.py merge BRANCHES LIST PACKAGES REVISION KEY OUT
                                                      writes the new signed list to OUT, if anything changed
  versions.py verify LIST PUBLIC_KEY                  prints the list if its signature is right

BRANCHES is php.net's releases/branches.php. LIST is the present signed list, or a path that does not exist.
PACKAGES has a folder for each new package, named after its version. Only the publish job runs merge, and it takes nothing
from the build but the files: a bad library in a build must not choose what is signed.
"""

import base64
import copy
import hashlib
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

SCHEMA = 1
OLDEST_LINE = (8, 1)
# The line for new sites; a person changes it.
DEFAULT_LINE = "8.4"
SYSTEM = "linux-x86_64"
EXTENSIONS = ("ldap", "mailparse", "pcov", "pdo_pgsql", "pdo_sqlite", "tidy", "xdebug")
RELEASES = "https://github.com/Bit-Code-Technologies/wp-server-desktop-packages/releases/download"
VERSION = re.compile(r"[0-9]+\.[0-9]+\.[0-9]+")
EMPTY = {"schema": SCHEMA, "number": 0, "default": DEFAULT_LINE, "lines": []}


def version_key(text):
    """The numbers of a version such as 8.6.1; refuses any other text."""
    if not VERSION.fullmatch(text):
        raise ValueError(f"not a PHP version: {text!r}")
    return tuple(int(part) for part in text.split("."))


def line_key(label):
    """The numbers of a line such as 8.6."""
    return version_key(f"{label}.0")[:2]


def offered(branches):
    """The branches that have a release and are not too old, newest first."""
    found = []
    for branch in branches:
        if branch["state"] not in ("stable", "security", "eol") or not VERSION.fullmatch(branch["latest"]):
            continue
        if line_key(branch["branch"]) >= OLDEST_LINE:
            found.append(branch)
    if not found:
        raise ValueError("php.net lists no PHP line that we offer")
    return sorted(found, key=lambda branch: line_key(branch["branch"]), reverse=True)


def pending(branches, current, revision):
    """The versions that have no package yet, or one from an older recipe."""
    entries = {entry["line"]: entry for entry in current["lines"]}
    versions = []
    for branch in offered(branches):
        entry = entries.get(branch["branch"])
        wanted = (version_key(branch["latest"]), revision)
        if entry is None or (version_key(entry["version"]), entry["revision"]) < wanted:
            versions.append(branch["latest"])
    return versions


def merge(branches, current, packages):
    """The list with the new packages and the present end dates; `current` itself if nothing changed."""
    entries = {entry["line"]: copy.deepcopy(entry) for entry in current["lines"]}
    for package in packages:
        major, minor, _ = version_key(package["version"])
        line = f"{major}.{minor}"
        old = entries.get(line)
        if old and rank(old) > rank(package):
            raise ValueError(f"the list already has PHP {old['version']}, newer than {package['version']}")
        entries[line] = {"line": line, **package}
    for branch in offered(branches):
        if entry := entries.get(branch["branch"]):
            entry["active_until"] = branch["active_support_end"][:10]
            entry["security_until"] = branch["security_support_end"][:10]
    lines = sorted(entries.values(), key=lambda entry: line_key(entry["line"]), reverse=True)
    if DEFAULT_LINE not in entries:
        raise ValueError(f"the list has no PHP {DEFAULT_LINE}, the line for new sites")
    if lines == current["lines"] and current["default"] == DEFAULT_LINE:
        return current
    return {"schema": SCHEMA, "number": current["number"] + 1, "default": DEFAULT_LINE, "lines": lines}


def describe(folder, revision):
    """The entry of the package in `folder`; refuses a folder with other files than a build makes."""
    version = folder.name
    version_key(version)
    tag = f"php-{version}-{revision}"
    php = f"{tag}-{SYSTEM}.tar.gz"
    extensions = {name: f"{tag}-{name}-{SYSTEM}.tar.gz" for name in EXTENSIONS}
    found = {path.name for path in folder.iterdir() if path.is_file() and not path.is_symlink()}
    wrong = {path.name for path in folder.iterdir()} ^ {php, *extensions.values(), f"{tag}-sources.tar"}
    if wrong or found != {path.name for path in folder.iterdir()}:
        raise ValueError(f"PHP {version} has missing or unexpected files: {sorted(wrong)}")
    files = {name: describe_file(folder / file, tag) for name, file in extensions.items()}
    return {
        "version": version,
        "revision": revision,
        "systems": {SYSTEM: {"php": describe_file(folder / php, tag), "extensions": files}},
    }


def describe_file(path, tag):
    """Address, size and checksum of one file of the release `tag`."""
    with path.open("rb") as file:
        sha256 = hashlib.file_digest(file, "sha256").hexdigest()
    return {"url": f"{RELEASES}/{tag}/{path.name}", "bytes": path.stat().st_size, "sha256": sha256}


def rank(package):
    """Orders the packages of one line."""
    return (version_key(package["version"]), package["revision"])


def sign(content, key):
    """The Ed25519 signature of `content`."""
    with tempfile.NamedTemporaryFile() as file:
        file.write(content)
        file.flush()
        command = ["openssl", "pkeyutl", "-sign", "-rawin", "-inkey", key, "-in", file.name]
        return subprocess.run(command, check=True, capture_output=True).stdout


def seal(new_list, key):
    """The text of the signed list: the signature in the first line, then the JSON."""
    content = json.dumps(new_list, indent=1).encode()
    return base64.b64encode(sign(content, key)) + b"\n" + content


def unseal(sealed, public_key):
    """The list inside a signed text; refuses a wrong signature."""
    first, _, content = sealed.partition(b"\n")
    with tempfile.TemporaryDirectory() as folder:
        signature, data = Path(folder, "signature"), Path(folder, "data")
        signature.write_bytes(base64.b64decode(first, validate=True))
        data.write_bytes(content)
        command = ["openssl", "pkeyutl", "-verify", "-rawin", "-pubin", "-inkey", public_key]
        command += ["-sigfile", signature, "-in", data]
        if subprocess.run(command, capture_output=True, check=False).returncode != 0:
            raise ValueError("the signature of the list is wrong")
    return json.loads(content)


def read_list(path):
    """The present list; an empty one before the first release."""
    file = Path(path)
    if not file.exists():
        return EMPTY
    return unseal(file.read_bytes(), str(Path(__file__).with_name("list-key.pem")))


def main(arguments):
    """Runs one command."""
    match arguments:
        case ["pending", branches, present, revision]:
            print(json.dumps(pending(read_json(branches), read_list(present), int(revision))))
        case ["merge", branches, present, packages, revision, key, out]:
            current = read_list(present)
            new_packages = [describe(folder, int(revision)) for folder in sorted(Path(packages).iterdir())]
            new = merge(read_json(branches), current, new_packages)
            if new is current:
                print("nothing changed")
            else:
                Path(out).write_bytes(seal(new, key))
                print(f"list {new['number']}: " + ", ".join(entry["version"] for entry in new["lines"]))
        case ["verify", present, public_key]:
            print(json.dumps(unseal(Path(present).read_bytes(), public_key), indent=1))
        case _:
            sys.exit(__doc__)


def read_json(path):
    """The content of a JSON file."""
    return json.loads(Path(path).read_text())


if __name__ == "__main__":
    main(sys.argv[1:])
