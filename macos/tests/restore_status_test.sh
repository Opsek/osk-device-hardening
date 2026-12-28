#!/usr/bin/env bash
# Evaluate only the generated restore blocks under test, with fixture paths.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p "$root/../__tmp"
work="$(mktemp -d "$root/../__tmp/restore-test.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
export TMPDIR="$work"
source "$root/utils/backup.sh"
info() { :; }
debug() { :; }
DRY_RUN=false
OSSEC_GUI_SKIP_BACKUP=0
BACKUP_DIR="$work/snap"
mkdir -p "$BACKUP_DIR/etc/sudoers.d" "$work/live/etc/sudoers.d"
generate_rollback_script "$BACKUP_DIR" stamp
rollback="$BACKUP_DIR/rollback_hardening_stamp.sh"
bash -n "$rollback"

# Keep the fixture isolated even if the generator changes absolute paths.
sed -n '/^if .*BACKUP_DIR.*etc\/sudoers.d\/timeout/,/^fi$/p' "$rollback" |
    sed 's@/etc/sudoers.d/timeout@$work/live/etc/sudoers.d/timeout@g; s@\$BACKUP_DIR\$work/live/@$BACKUP_DIR/@g' > "$work/timeout.sh"
[[ -s "$work/timeout.sh" ]]
sed -n '/^reverted=0$/,/^# Restart affected services/p; /^# Apply firewall state last/,$p' "$rollback" > "$work/status.sh"

failures=0
check() {
    if "$@"; then echo "PASS: $*"; else echo "FAIL: $*"; failures=$((failures+1)); fi
}
# A manual restore point also applies the retention period.
snapshot_block="$(sed -n '/^    if .*SNAPSHOT_ONLY.*then$/,/^    fi$/p' "$root/main.sh")"
if [[ "$snapshot_block" != *generate_rollback_script* ]]; then
    echo "FAIL: missing manual snapshot branch"
    failures=$((failures+1))
fi
if [[ "$snapshot_block" != *cleanup_old_backups* ]]; then
    echo "FAIL: manual snapshot does not apply the retention period"
    failures=$((failures+1))
fi

timeout="$work/live/etc/sudoers.d/timeout"
restore_failures=0
echo original > "$timeout"
source "$work/timeout.sh"
check grep -q original "$timeout"
touch "$BACKUP_DIR/.sudo_timeout_absent.meta"
source "$work/timeout.sh"
check test ! -e "$timeout"
echo saved > "$BACKUP_DIR/etc/sudoers.d/timeout"
source "$work/timeout.sh"
check grep -q saved "$timeout"

# Exercise the real capture function with a stub executor and fixture-only paths.
sed -n '/^configure_sudo_timeout() {/,/^}$/p' "$root/modules/cis/permissions.sh" |
    sed 's@/etc/sudoers@$work/live/etc/sudoers@g; s@\$CURRENT_BACKUP\$work/live/@$CURRENT_BACKUP/@g' > "$work/capture.sh"
source "$work/capture.sh"
backup_file() { :; }
execute() { echo "$1" >> "$work/actions"; }
visudo() { :; }
warn() { :; }
CURRENT_BACKUP="$work/capture"
mkdir -p "$CURRENT_BACKUP"
if configure_sudo_timeout; then
    echo "FAIL: a failed backup should stop the change"
    failures=$((failures+1))
fi
check test ! -f "$work/actions"
check test ! -f "$CURRENT_BACKUP/.sudo_timeout_absent.meta"
rm -f "$timeout"
configure_sudo_timeout
check test -f "$CURRENT_BACKUP/.sudo_timeout_absent.meta"
check test -s "$work/actions"

# A validation failure must restore the backed-up drop-in, never remove it.
CURRENT_BACKUP="$work/existing"
mkdir -p "$CURRENT_BACKUP/etc/sudoers.d"
echo original > "$timeout"
cp "$timeout" "$CURRENT_BACKUP/etc/sudoers.d/timeout"
visudo() { [[ "$2" != *timeout ]]; }
restore_from_backup() { echo "restore $2" >> "$work/actions"; }
if configure_sudo_timeout; then
    echo "FAIL: a rejected drop-in must stop the module"
    failures=$((failures+1))
fi
check grep -q "^restore .*timeout" "$work/actions"
if grep -q "^rm .*timeout" "$work/actions"; then
    echo "FAIL: the original drop-in would have been removed"
    failures=$((failures+1))
fi

# Missing policy exports must leave settings intact. A failed replay is partial.
sed -n '/^if .*BACKUP_DIR.*account_policies.plist/,/^fi$/p' "$rollback" > "$work/policy.sh"
pwpolicy() { echo "$*" >> "$work/policy-actions"; return 1; }
source "$work/policy.sh"
check test ! -e "$work/policy-actions"
mkdir -p "$BACKUP_DIR/var/db/pwpolicy"
echo saved > "$BACKUP_DIR/var/db/pwpolicy/account_policies.plist"
source "$work/policy.sh"
check test "$restore_failures" -eq 1
check grep -q setaccountpolicies "$work/policy-actions"
rm -f "$BACKUP_DIR/var/db/pwpolicy/account_policies.plist"
restore_failures=0

# Successful cleanup cannot mask a failed authorization database write.
REVERT_JOURNAL="$BACKUP_DIR/revert_state.sh"
security() { [[ "$2" == read ]]; }
defaults() { :; }
sp_shared=true
sed -n '/record_revert .*security authorizationdb write system.preferences/p' "$root/utils/backup.sh" > "$work/record.sh"
source "$work/record.sh"
[[ -s "$REVERT_JOURNAL" ]]
( source "$work/status.sh" ) > "$work/auth"
check grep -qx "OPSEK_ROLLBACK_PARTIAL restore_failures=0 revert_warnings=1" "$work/auth"

for scenario in journal firewall both clean; do
    echo true > "$BACKUP_DIR/revert_state.sh"
    echo true > "$BACKUP_DIR/firewall_restore.sh"
    case "$scenario" in
        journal|both) echo false > "$BACKUP_DIR/revert_state.sh" ;;
    esac
    case "$scenario" in
        firewall|both) echo false > "$BACKUP_DIR/firewall_restore.sh" ;;
    esac
    ( source "$work/status.sh" ) > "$work/$scenario"
    if [[ "$scenario" == clean ]]; then
        check grep -qx OPSEK_ROLLBACK_OK "$work/$scenario"
    else
        expected=1
        if [[ "$scenario" == both ]]; then expected=2; fi
        check grep -qx "OPSEK_ROLLBACK_PARTIAL restore_failures=0 revert_warnings=$expected" "$work/$scenario"
    fi
done

# One file plus one saved command from each journal. Ignore bookkeeping.
touch "$BACKUP_DIR/.opsek_kind"
write_snapshot_metadata "$BACKUP_DIR" stamp
check grep -q '^3|' "$BACKUP_DIR.meta"
exit "$failures"
