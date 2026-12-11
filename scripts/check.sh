#!/bin/sh
# Run exactly what CI runs: build the package, run every test target, and run
# the benchmark in quick mode (a small document, so the run stays fast).
#
# Usage: scripts/check.sh
#   BENCH_MB=10 scripts/check.sh   # run the full 10 MB benchmark instead
# Exit status is non-zero if the build, any test, or the benchmark fails.
set -eu

cd "$(dirname "$0")/.."

echo "== swift build =="
swift build

echo "== swift test =="
python3 scripts/run-bounded.py "${TEST_TIMEOUT:-600}" swift test

echo "== benchmark (${BENCH_MB:-1} MB) =="
swift run Benchmark "${BENCH_MB:-1}"

echo "== check.sh: OK =="
