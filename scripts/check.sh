#!/bin/sh
# Run exactly what CI runs: build the package and run every test target.
#
# Usage: scripts/check.sh
# Exit status is non-zero if the build or any test fails.
set -eu

cd "$(dirname "$0")/.."

echo "== swift build =="
swift build

echo "== swift test =="
swift test

echo "== check.sh: OK =="
