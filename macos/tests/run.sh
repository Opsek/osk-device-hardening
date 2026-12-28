#!/usr/bin/env bash
# ==============================================================================
# Opsek macOS test runner
#
# Runs the shell test suite. There is no CI in this repo, so run it before you
# ship any change to the backup and restore code.
#
#   bash macos/tests/run.sh
#
# The exit status is non-zero when any test fails.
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
run_suite "restore_status_test.sh" "$DIR/restore_status_test.sh"
run_suite "trust_test.sh" "$DIR/trust_test.sh"
run_suite "env_test.sh" "$DIR/env_test.sh"
run_suite "checks_test.sh" "$DIR/checks_test.sh"

if [[ "$rc" -eq 0 ]]; then
    echo "### ALL SUITES GREEN"
else
    echo "### SUITE FAILURES (see above)"
fi
exit "$rc"
