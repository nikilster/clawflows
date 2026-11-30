#!/usr/bin/env bash
# Run all clawflows tests
#
#   ./tests/run_tests.sh                    # everything
#   ./tests/run_tests.sh core/list.bats     # one file (or directory), relative to tests/
#
# Test files run in parallel when GNU parallel is installed (brew install parallel).
# Set JOBS=1 to force a serial run, or JOBS=N to pick the number of workers.
set -euo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BATS="${TESTS_DIR}/bats/bats-core/bin/bats"

if [[ ! -x "$BATS" ]]; then
    echo "error: BATS not found — run: git submodule update --init" >&2
    exit 1
fi

# How many tests to run at once
JOBS="${JOBS:-}"
if [[ -z "$JOBS" ]]; then
    if command -v parallel >/dev/null 2>&1; then
        JOBS="$(getconf _NPROCESSORS_ONLN 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)"
    else
        JOBS=1
        echo "note: install GNU parallel (brew install parallel) to run tests in parallel" >&2
    fi
fi

ARGS=(--timing)
if [[ "$JOBS" -gt 1 ]]; then
    # Parallel across files only: spreading the tests *within* a file costs more
    # in GNU parallel overhead than it saves, since each test is only ~100ms.
    ARGS+=(--jobs "$JOBS" --no-parallelize-within-files)
fi

PATTERN="${1:-}"

if [[ -n "$PATTERN" ]]; then
    # Run specific test file or directory
    "$BATS" "${ARGS[@]}" "${TESTS_DIR}/${PATTERN}"
else
    # Run all tests. Each directory is listed explicitly: `bats tests/` only picks up
    # the top-level files, and `bats -r tests/` would also run the vendored libraries' tests.
    TARGETS=()
    for target in "$TESTS_DIR"/*.bats "$TESTS_DIR"/*/; do
        target="${target%/}"
        [[ "$target" == "${TESTS_DIR}/bats" || "$target" == "${TESTS_DIR}/fixtures" ]] && continue
        TARGETS+=("$target")
    done
    "$BATS" "${ARGS[@]}" "${TARGETS[@]}"
fi
