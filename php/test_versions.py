"""Tests of versions.py; they need no network."""

import subprocess
import tempfile
import unittest
from pathlib import Path

import versions


def branch(line, latest, state="stable"):
    """One entry in the form of php.net."""
    end = "2030-12-31T00:00:00+00:00"
    return {"branch": line, "latest": latest, "state": state, "active_support_end": end, "security_support_end": end}


def package(version, revision=1):
    """One new package."""
    return {"version": version, "revision": revision, "systems": {}}


BRANCHES = [
    branch("8.6", "8.6.1"),
    branch("8.4", "8.4.29"),
    branch("8.1", "8.1.34", "eol"),
    branch("8.0", "8.0.30", "eol"),
    {"branch": "3.0", "latest": "3.0.x (latest)", "state": None, "active_support_end": None, "security_support_end": None},
]
FIRST = [package("8.6.1"), package("8.4.29"), package("8.1.34")]


class Pending(unittest.TestCase):
    def test_first_run_builds_every_offered_line(self):
        self.assertEqual(versions.pending(BRANCHES, versions.EMPTY, 1), ["8.6.1", "8.4.29", "8.1.34"])

    def test_only_a_newer_version_or_recipe_is_built(self):
        current = versions.merge(BRANCHES, versions.EMPTY, FIRST)
        self.assertEqual(versions.pending(BRANCHES, current, 1), [])
        self.assertEqual(len(versions.pending(BRANCHES, current, 2)), 3)
        newer = [branch("8.7", "8.7.0"), branch("8.6", "8.6.10"), branch("8.4", "8.4.28")]
        self.assertEqual(versions.pending(newer, current, 1), ["8.7.0", "8.6.10"])

    def test_a_test_version_and_strange_text_are_left_out(self):
        strange = [branch("8.6", "8.6.1"), branch("8.7", "8.7.0RC1"), branch("8.8", "8.8.0;id"), branch("8.9", "8.9.0", "future")]
        self.assertEqual(versions.pending(strange, versions.EMPTY, 1), ["8.6.1"])

    def test_an_empty_answer_is_an_error(self):
        with self.assertRaises(ValueError):
            versions.pending([], versions.EMPTY, 1)


class Merge(unittest.TestCase):
    def setUp(self):
        self.current = versions.merge(BRANCHES, versions.EMPTY, FIRST)

    def test_the_newest_line_is_first_and_has_its_end_dates(self):
        self.assertEqual([entry["line"] for entry in self.current["lines"]], ["8.6", "8.4", "8.1"])
        self.assertEqual(self.current["lines"][0]["security_until"], "2030-12-31")
        self.assertEqual((self.current["number"], self.current["default"]), (1, "8.4"))

    def test_nothing_new_gives_the_same_list(self):
        self.assertIs(versions.merge(BRANCHES, self.current, []), self.current)

    def test_a_failed_build_keeps_the_old_package(self):
        newer = [branch("8.6", "8.6.2"), branch("8.4", "8.4.30")]
        merged = versions.merge(newer, self.current, [package("8.6.2")])
        self.assertEqual([entry["version"] for entry in merged["lines"]], ["8.6.2", "8.4.29", "8.1.34"])
        self.assertEqual(merged["number"], 2)

    def test_an_older_package_is_refused(self):
        with self.assertRaises(ValueError):
            versions.merge(BRANCHES, self.current, [package("8.4.9")])

    def test_a_list_without_the_default_line_is_refused(self):
        with self.assertRaises(ValueError):
            versions.merge(BRANCHES, versions.EMPTY, [package("8.6.1")])


class Describe(unittest.TestCase):
    def test_only_the_files_of_a_build_are_described(self):
        with tempfile.TemporaryDirectory() as folder:
            package_folder = Path(folder, "8.6.1")
            package_folder.mkdir()
            names = ["", *(f"-{name}" for name in versions.EXTENSIONS)]
            for name in names:
                Path(package_folder, f"php-8.6.1-2{name}-linux-x86_64.tar.gz").write_text("abc")
            with self.assertRaises(ValueError):
                versions.describe(package_folder, 2)
            Path(package_folder, "php-8.6.1-2-sources.tar").touch()
            php = versions.describe(package_folder, 2)["systems"]["linux-x86_64"]["php"]
            self.assertTrue(php["url"].endswith("/download/php-8.6.1-2/php-8.6.1-2-linux-x86_64.tar.gz"))
            self.assertEqual((php["bytes"], php["sha256"][:8]), (3, "ba7816bf"))
            Path(package_folder, "more").mkdir()
            with self.assertRaises(ValueError):
                versions.describe(package_folder, 2)


class Signature(unittest.TestCase):
    def test_only_the_untouched_list_is_accepted(self):
        with tempfile.TemporaryDirectory() as folder:
            key, public = str(Path(folder, "key")), str(Path(folder, "public"))
            subprocess.run(["openssl", "genpkey", "-algorithm", "ed25519", "-out", key], check=True, capture_output=True)
            subprocess.run(["openssl", "pkey", "-in", key, "-pubout", "-out", public], check=True)
            current = versions.merge(BRANCHES, versions.EMPTY, FIRST)
            sealed = versions.seal(current, key)
            self.assertEqual(versions.unseal(sealed, public), current)
            with self.assertRaises(ValueError):
                versions.unseal(sealed.replace(b"8.6.1", b"8.6.0"), public)
            with self.assertRaises(ValueError):
                versions.unseal(b"\n" + sealed.partition(b"\n")[2], public)


if __name__ == "__main__":
    unittest.main()
