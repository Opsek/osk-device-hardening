#!/usr/bin/env bash
# ==============================================================================
# Opsek trusted tree test
#
# main.sh refuses to run as root from a tree a non-root user can change. The
# refusal itself needs root, so this exercises the detector it relies on,
# opsek_untrusted_paths, extracted from main.sh, against temp trees owned by the
# current user (passed as the expected uid).
#
# Run: bash macos/tests/trust_test.sh   (or via macos/tests/run.sh)
# ==============================================================================

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0; FAIL=0
ok(){ echo "  PASS: $1"; PASS=$((PASS+1)); }
no(){ echo "  FAIL: $1"; FAIL=$((FAIL+1)); }

eval "$(sed -n '/^opsek_untrusted_paths() {/,/^}/p' "$REPO/main.sh")"
if ! declare -F opsek_untrusted_paths >/dev/null; then
    echo "  FAIL: opsek_untrusted_paths not found in main.sh"
    exit 1
fi

ME="$(id -u)"
BASE="$(cd "$(mktemp -d)" && pwd -P)"
trap 'chmod -R u+w "$BASE" 2>/dev/null; rm -rf "$BASE"' EXIT

make_tree() {
    local root="$1"
    mkdir -p "$root/utils" "$root/modules/cis" "$root/config"
    printf '#!/bin/bash\n' > "$root/main.sh"
    printf 'x\n' > "$root/utils/common.sh"
    printf 'y\n' > "$root/modules/cis/system.sh"
    printf 'z\n' > "$root/config/settings.conf"
    chmod 755 "$root" "$root/utils" "$root/modules" "$root/modules/cis" "$root/config" "$root/main.sh"
    chmod 644 "$root/utils/common.sh" "$root/modules/cis/system.sh" "$root/config/settings.conf"
}

echo "=== TEST A: clean tree owned by the expected uid ==="
make_tree "$BASE/clean"
out="$(opsek_untrusted_paths "$BASE/clean" "$ME")"
[[ -z "$out" ]] && ok "no untrusted path reported" || no "unexpected report: $out"

echo "=== TEST B: group writable module ==="
make_tree "$BASE/gw"
chmod 664 "$BASE/gw/modules/cis/system.sh"
out="$(opsek_untrusted_paths "$BASE/gw" "$ME")"
[[ "$out" == *"/gw/modules/cis/system.sh"* ]] && ok "group writable file reported" || no "group writable file missed: $out"

echo "=== TEST C: world writable directory (a dropped module would load) ==="
make_tree "$BASE/ww"
chmod 777 "$BASE/ww/modules/cis"
out="$(opsek_untrusted_paths "$BASE/ww" "$ME")"
[[ "$out" == *"/ww/modules/cis"* ]] && ok "world writable directory reported" || no "world writable directory missed: $out"

echo "=== TEST D: symlink inside the tree ==="
make_tree "$BASE/ln"
ln -s /tmp/evil.sh "$BASE/ln/modules/cis/zz_evil.sh"
out="$(opsek_untrusted_paths "$BASE/ln" "$ME")"
[[ "$out" == *"/ln/modules/cis/zz_evil.sh"* ]] && ok "symlink reported" || no "symlink missed: $out"

echo "=== TEST E: writable ancestor (the tree could be swapped) ==="
mkdir -p "$BASE/open"; chmod 777 "$BASE/open"
make_tree "$BASE/open/tree"
out="$(opsek_untrusted_paths "$BASE/open/tree" "$ME")"
[[ "$out" == *"$BASE/open"* ]] && ok "world writable ancestor reported" || no "world writable ancestor missed: $out"

echo "=== TEST F: tree owned by a normal user, expected owner root ==="
make_tree "$BASE/user"
out="$(opsek_untrusted_paths "$BASE/user" 0)"
[[ "$out" == *"/user/utils/common.sh"* ]] && ok "user-owned tree reported for root" || no "user-owned tree missed: $out"

echo "=== TEST G: main.sh checks before it sources anything ==="
check_line="$(grep -n 'untrusted="$(opsek_untrusted_paths' "$REPO/main.sh" | head -1 | cut -d: -f1)"
source_line="$(grep -n '^source ' "$REPO/main.sh" | head -1 | cut -d: -f1)"
if [[ -n "$check_line" && -n "$source_line" && "$check_line" -lt "$source_line" ]]; then
    ok "check (line $check_line) runs before the first source (line $source_line)"
else
    no "check line ${check_line:-none} is not before first source line ${source_line:-none}"
fi
grep -q '^#!/bin/bash$' "$REPO/main.sh" && ok "main.sh runs /bin/bash, not the first bash on PATH" || no "main.sh shebang resolves bash through PATH"

echo
echo "Result: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
