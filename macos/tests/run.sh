#!/usr/bin/env bash
# ==============================================================================
# Opsek macOS test runner
#
# Runs the shell-level verification suite. There is no CI in this repo, so this
# is the gate: run it before shipping any change to the backup / restore path.
#
#   bash macos/tests/run.sh
#
# Exit status is non-zero if any test fails, so it can be wired into a hook or a
# documented `make verify`.
# ==============================================================================
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
rc=0

run_suite() {
    local name="$1" script="$2"
    echo ">>> $name"
    if bash "$script"; then
        echo
    else
        rc=1
    fi
}

echo "### Opsek shell test suite"
echo

run_suite "roundtrip_test.sh" "$DIR/roundtrip_test.sh"
run_suite "trust_test.sh" "$DIR/trust_test.sh"
run_suite "env_test.sh" "$DIR/env_test.sh"

if [[ "$rc" -eq 0 ]]; then
    echo "### ALL SUITES GREEN"
else
    echo "### SUITE FAILURES (see above)"
fi
exit "$rc"
