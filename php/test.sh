#!/usr/bin/env bash
# Tests the version list, publishing, and that build.sh refuses a bad version; needs no network.
# Usage: php/test.sh
set -euo pipefail

cd "$(dirname "$0")"
python3 test_versions.py
for version in '' 8.6 '8.6.1;id' ../8.6.1 8.6.0RC1; do
    if ./build.sh "$version" /nonexistent 2>/dev/null; then
        echo "FAIL  build.sh takes the version '$version'" >&2
        exit 1
    fi
done
echo "ok    a bad version is refused"
./test-publish.sh
