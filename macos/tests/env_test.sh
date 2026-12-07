#!/usr/bin/env bash
# ==============================================================================
# Opsek inherited environment test
#
# A run as root must not let the caller's environment choose files or
# binaries. main.sh drops BASH_ENV, ENV, CDPATH and the socketfilterfw seam and
# pins PATH. settings.conf sets LOG_ROOT and ignores an inherited value.
#
# Run: bash macos/tests/env_test.sh   (or via macos/tests/run.sh)
# ==============================================================================

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0; FAIL=0
ok(){ echo "  PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "  FAIL: $1"; FAIL=$((FAIL+1)); }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "=== TEST A: settings.conf ignores an inherited LOG_ROOT ==="
got="$(LOG_ROOT="$TMP/evil" bash -c 'source "$1"; echo "$LOG_ROOT"' _ "$REPO/config/settings.conf")"
[[ "$got" == "/var/log" ]] && ok "LOG_ROOT stays /var/log" || no "LOG_ROOT taken from the caller: $got"

echo "=== TEST B: main.sh prologue drops BASH_ENV for every bash it starts ==="
prologue="$(sed -n '/^unset BASH_ENV ENV CDPATH OPSEK_SOCKETFILTERFW$/,/^fi$/p' "$REPO/main.sh")"
[[ -n "$prologue" ]] && ok "prologue found in main.sh" || no "prologue missing from main.sh"
out="$(env -u BASH_ENV PATH="/tmp/evil:$PATH" OPSEK_SOCKETFILTERFW=/tmp/evil CDPATH=/tmp \
    bash -c "$prologue"'
echo "$PATH|${OPSEK_SOCKETFILTERFW:-unset}|${CDPATH:-unset}"' 2>&1)"
[[ "$out" == "/usr/bin:/bin:/usr/sbin:/sbin|unset|unset" ]] && ok "PATH pinned, seam and CDPATH dropped" || no "unexpected environment: $out"
# BASH_ENV is sourced by the parent bash at startup (sudo and the app strip it
# before that point). What the prologue guarantees is that no bash started
# afterwards sources it: count the sourcings with and without the prologue.
printf 'echo x >> %s\n' "$TMP/count" > "$TMP/count.sh"
BASH_ENV="$TMP/count.sh" bash -c '/bin/bash -c true'
control="$(wc -l < "$TMP/count" | tr -d ' ')"; rm -f "$TMP/count"
BASH_ENV="$TMP/count.sh" bash -c "$prologue"'
/bin/bash -c true'
with_prologue="$(wc -l < "$TMP/count" | tr -d ' ')"
if [[ "$control" == 2 && "$with_prologue" == 1 ]]; then
    ok "child bash does not source BASH_ENV (control $control, with prologue $with_prologue)"
else
    no "child bash still sources BASH_ENV (control $control, with prologue $with_prologue)"
fi

echo "=== TEST C: prologue runs before main.sh sources anything ==="
unset_line="$(grep -n '^unset BASH_ENV ENV CDPATH OPSEK_SOCKETFILTERFW$' "$REPO/main.sh" | cut -d: -f1)"
source_line="$(grep -n '^source ' "$REPO/main.sh" | head -1 | cut -d: -f1)"
dir_line="$(grep -n '^readonly SCRIPT_DIR=' "$REPO/main.sh" | cut -d: -f1)"
if [[ -n "$unset_line" && "$unset_line" -lt "$dir_line" && "$unset_line" -lt "$source_line" ]]; then
    ok "environment dropped (line $unset_line) before SCRIPT_DIR (line $dir_line) and the first source (line $source_line)"
else
    no "prologue line ${unset_line:-none} is not first"
fi

echo
echo "Result: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
