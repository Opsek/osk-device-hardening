#!/usr/bin/env bash
# Mock every host probe and write. No elevated access, filesystem changes or live settings.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/utils/common.sh"
source "$root/modules/cis/system.sh"
source "$root/modules/cis/services.sh"
source "$root/checks/cis_checks.sh"
source "$root/checks/opsek_checks.sh"
source "$root/modules/cis/permissions.sh"
source "$root/modules/internals/wifi.sh"
# Load the aggregation function without executing main.sh or its startup checks.
eval "$(sed -n '/^run_opsek_checks() {$/,/^}$/p' "$root/main.sh")"

info() { echo "INFO $*"; }
warn() { echo "WARN $*"; }
success() { echo "PASS $*"; }
function_exists() { [[ "$1" == opsek_check_keyboard_security || "$1" == enable_filevault ]]; }
user_backup_file() { :; }
backup_file() { :; }
execute() {
    # Match the behavior of a masked command failure in the real executor.
    [[ "$1" != *"$fail_write"* || "$1" == *"|| true"* ]]
}
user_execute() { execute "$1"; }
networksetup() {
    case "$1" in
        -listallhardwareports)
            [[ "$power" != list_error ]] || return 1
            [[ "$power" != missing ]] || return 0
            printf 'Hardware Port: Wi-Fi\nDevice: en0\n'
            if [[ "$power" == mixed ]]; then
                printf 'Hardware Port: AirPort\nDevice: en1\n'
            fi ;;
        -getairportpower)
            [[ "$power" != error ]] || return 1
            if [[ "$power" == mixed ]]; then
                [[ "$2" == en0 ]] || return 1
                echo "Wi-Fi Power ($2): Off"
            else
                echo "Wi-Fi Power ($2): $power"
            fi ;;
        *) return 1 ;;
    esac
}
launchctl() {
    case "$services:$1" in
        enabled:print) echo 'system/com.openssh.sshd = {' ;;
        enabled:list) printf 'PID\tStatus\tLabel\n-\t0\tcom.apple.screensharing\n' ;;
        disabled:print) echo 'Could not find service "com.openssh.sshd" in domain for system' >&2; return 113 ;;
        disabled:list) printf 'PID\tStatus\tLabel\n-\t0\tcom.apple.other\n' ;;
        malformed:list) echo 'Unreadable response' ;;
        *) return 1 ;;
    esac
}
systemsetup() { echo 'Remote Apple Events: Off'; }
user_screenlock_status() { echo "$lock"; }
user_defaults_read() {
    case "$2" in
        askForPasswordDelay) echo "$legacy_delay" ;;
        *) echo 1 ;;
    esac
}

failures=0
checks=0
check() {
    local fn="$1" expected="$2" pattern="$3" actual=0 output
    checks=$((checks+1))
    output="$("$fn")" || actual=$?
    if [[ "$expected" != "$actual" || "$output" != *"$pattern"* ||
          ( -n "${4:-}" && "$output" == *"${4:-}"* ) ]]; then
        echo "FAIL $fn: expected exit $expected and '$pattern', got $actual and '$output'"
        failures=$((failures+1))
    fi
}

snapshot_system_state() { :; }
fdesetup() { echo "FileVault is $vault"; }
vault_profile() {
    local PROFILE_RECOMMENDED=enable_filevault
    apply_profile recommended
}
vault=Off
check vault_profile 0 'OPSEK_MODULE enable_filevault MANUAL' 'enable_filevault completed'
vault=On
check vault_profile 0 'enable_filevault completed' 'OPSEK_MODULE enable_filevault MANUAL'

# A failed or malformed update count must never become a passing check.
defaults() {
    [[ "$1" == read && "$3" == LastUpdatesAvailable ]] || return 1
    printf '%s\n' "$cached_updates"
    return "$defaults_status"
}
defaults_status=1
cached_updates=0
check cis_check_software_updates 0 'Update status unknown' 'No pending software updates'
defaults_status=0
for cached_updates in "" "unexpected" "-1" "2.5"; do
    check cis_check_software_updates 0 'Update status unknown' 'No pending software updates'
done
cached_updates=0
check cis_check_software_updates 0 'PASS ✓ CIS 1.1 - No pending software updates'
cached_updates=2
check cis_check_software_updates 0 'INFO → CIS 1.1 - 2 pending software update(s) available'

services=error
check cis_check_remote_services 0 'INFO → CIS 2.4.5 - SSH state unavailable'
check cis_check_remote_services 0 'INFO → CIS 2.4.3 - Screen Sharing state unavailable'
services=malformed
check cis_check_remote_services 0 'INFO → CIS 2.4.3 - Screen Sharing state unavailable'
services=disabled
check cis_check_remote_services 0 'PASS ✓ CIS 2.4.5 - SSH is disabled'
check cis_check_remote_services 0 'PASS ✓ CIS 2.4.3 - Screen Sharing is disabled'
services=enabled
check cis_check_remote_services 2 'WARN ✗ CIS 2.4.3 - Screen Sharing is enabled'

services=disabled
systemsetup() { echo 'Remote Apple Events: Off'; return 1; }
check cis_check_remote_services 0 'Remote Apple Events state unavailable' 'Remote Apple Events disabled'

# A missing autoLoginUser key is meaningful only in a readable domain.
defaults() {
    if [[ "$#" == 2 ]]; then
        [[ "$login_state" == disabled ]] || return 1
        echo '{ GuestEnabled = 0; }'
        return 0
    fi
    case "$login_state:$3" in
        enabled:autoLoginUser) echo 'private-user' ;;
        enabled:GuestEnabled) echo 1 ;;
        disabled:GuestEnabled) echo 0 ;;
        malformed:GuestEnabled) echo 10 ;;
        *) return 1 ;;
    esac
}
login_state=error
check cis_check_user_settings 0 'Automatic login state unavailable' 'Automatic login is disabled'
check cis_check_user_settings 0 'Guest account state unavailable' 'Guest account is enabled'
login_state=malformed
check cis_check_user_settings 0 'Guest account state unavailable' 'Guest account is disabled'
login_state=enabled
check cis_check_user_settings 2 'Automatic login is enabled' 'private-user'
check cis_check_user_settings 2 'Guest account is enabled'
login_state=disabled
check cis_check_user_settings 0 'Automatic login is disabled'
check cis_check_user_settings 0 'Guest account is disabled'

PROFILE=paranoid
for power in missing list_error error Unknown mixed; do
    check opsek_check_wifi 0 'INFO → Opsek - Wi-Fi state unavailable'
done
power=On
check opsek_check_wifi 1 'WARN ✗ Opsek - Wi-Fi is not disabled'
PROFILE=recommended
check opsek_check_wifi 0 'INFO → Opsek - Wi-Fi is on (optional'
power=Off
check opsek_check_wifi 0 'INFO → Opsek - Wi-Fi is off (optional'
PROFILE=paranoid
check opsek_check_wifi 0 'PASS ✓ Opsek - Wi-Fi is disabled'

DRY_RUN=false
for fail_write in setairportpower systemuiserver DisableAssociation AllowEnable; do
    check disable_wifi 1 '' 'PASS'
done
fail_write=none
check disable_wifi 0 'PASS Wi-Fi completely disabled'
for power in missing list_error error Unknown mixed On; do
    check disable_wifi 1 '' 'PASS'
done
DRY_RUN=true
check disable_wifi 0 'INFO' 'PASS'

manual_check() {
    OPSEK_MANUAL_REQUIRED=false
    "$step"
    echo "manual=$OPSEK_MANUAL_REQUIRED"
}

# macOS can print a refusal and still return 0.
systemsetup() {
    [[ "$1" != "$refused" ]] || { echo "$answer"; return "$code"; }
}
DRY_RUN=false
for refusal in 'requires Full Disk Access privileges.:0' 'requires Full Disk Access privileges.:1' ':1'; do
    answer="${refusal%:*}" code="${refusal##*:}"
    for refused in -setusingnetworktime -setnetworktimeserver; do
        step=configure_time_sync; check manual_check 0 'manual=true'
    done
    refused=-setremoteappleevents
    step=disable_remote_apple_events; check manual_check 0 'manual=true'
done
refused=none
for step in configure_time_sync disable_remote_apple_events; do
    check manual_check 0 'manual=false'
done
refused=-setremoteappleevents
DRY_RUN=true
check manual_check 0 'manual=false'

step=require_password_wake
for lock in 'screenLock delay is immediate' 'screenLock delay is 0 seconds' 'screenLock delay is 5 seconds'; do
    check cis_check_lockscreen 0 'PASS ✓ CIS 5.9'
    check manual_check 0 'manual=false'
done
for lock in 'screenLock delay is 6 seconds' 'screenLock delay is 60 seconds' 'screenLock is off'; do
    check cis_check_lockscreen 1 'WARN ✗ CIS 5.9'
    check manual_check 0 'manual=true'
done
lock=''
for legacy_delay in 6 60 'x[$(false)]'; do
    check cis_check_lockscreen 1 'WARN ✗ CIS 5.9'
    check manual_check 0 'manual=true'
done
for legacy_delay in 0 5; do
    check cis_check_lockscreen 0 'PASS ✓ CIS 5.9'
    check manual_check 0 'manual=false'
done

check run_opsek_checks 2 '2 Opsek compliance issues found'
echo "Mocked compliance checks: $checks checks, $failures failures"
[[ "$failures" == 0 ]]
