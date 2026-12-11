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
python3 scripts/run-bounded.py "${TEST_TIMEOUT:-600}" swift test

echo "== check.sh: OK =="
