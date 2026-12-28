#!/usr/bin/env bash

# The revert journal (revert_state.sh) holds the commands that return live
# system toggles to their values from before Apply. backup_file and
# restore_from_backup handle file edits.
#
# Every hardening function that flips a toggle needs a capture in
# snapshot_system_state. Settings stored in a plist belong in backup_file.

# Shell-quote a value for eval'd revert journal lines.
shell_quote() {
    printf '%q' "$1"
}

# Create the revert journal. No-op under dry-run or GUI skip-snapshot.
init_revert_journal() {
    [[ "${OSSEC_GUI_SKIP_BACKUP:-}" == "1" ]] && return 0
    [[ "$DRY_RUN" == true ]] && return 0
    [[ -z "${REVERT_JOURNAL:-}" ]] && return 0
    {
        printf '# Opsek revert journal generated %s\n' "${TIMESTAMP:-unknown}"
        printf '# One restore command per line; executed by the rollback script.\n'
    } > "$REVERT_JOURNAL" 2>/dev/null || true
    chmod 600 "$REVERT_JOURNAL" 2>/dev/null || true
}

# Append a fully-expanded restore command to the journal. No-op under dry-run.
record_revert() {
    local cmd="$1"
    [[ "$DRY_RUN" == true ]] && return 0
    [[ -z "${REVERT_JOURNAL:-}" ]] && return 0
    printf '%s\n' "$cmd" >> "$REVERT_JOURNAL" 2>/dev/null || true
}

# Record launchctl load -w for currently-loaded jobs.
_record_launchd_revert() {
    local label="$1" plist="$2"
    if launchctl list 2>/dev/null | grep -q "$label"; then
        record_revert "launchctl load -w '$plist'"
    fi
}

# Journal the inverse of a defaults write. Use for configd-owned plists where
# a raw cp would fail or be overwritten. Domain may be a bare domain or path.
_record_defaults_revert() {
    local domain="$1" key="$2" type="${3:-}"
    local cur
    cur="$(defaults read "$domain" "$key" 2>/dev/null || true)"
    if [[ -n "$cur" ]]; then
        # `defaults read` returns 0/1 for booleans, but `defaults write -bool`
        # only accepts true|false|yes|no (a bare 0/1 errors out). Translate.
        if [[ "$type" == "bool" ]]; then
            case "$cur" in
                1|true|TRUE|yes|YES) cur=true ;;
                0|false|FALSE|no|NO) cur=false ;;
            esac
        fi
        if [[ -n "$type" ]]; then
            record_revert "defaults write $domain '$key' -$type $(shell_quote "$cur")"
        else
            record_revert "defaults write $domain '$key' $(shell_quote "$cur")"
        fi
    else
        record_revert "defaults delete $domain '$key' 2>/dev/null || true"
    fi
}

# Capture pre-Apply state of live toggles into the revert journal.
# Toggles common to both profiles are always captured. The others are captured
# for every profile except recommended.
snapshot_system_state() {
    local profile="${1:-recommended}"

    [[ "${OSSEC_GUI_SKIP_BACKUP:-}" == "1" ]] && return 0
    [[ "$DRY_RUN" == true ]] && return 0
    [[ -z "${REVERT_JOURNAL:-}" ]] && return 0

    debug "Capturing system state for revert journal (profile: $profile)"

    # Captured for every profile.

    # Gatekeeper (enable_gatekeeper). Restore turns it off again if it was off.
    if spctl --status 2>/dev/null | grep -q "assessments enabled"; then
        record_revert "spctl --master-enable"
    else
        record_revert "spctl --master-disable"
    fi

    # Firewall is captured to a dedicated file and applied last. cfprefsd and the
    # firewall daemon must restart first, otherwise a live toggle would be overwritten.
    # Tests replace socketfilterfw with a shell function named in
    # OPSEK_SOCKETFILTERFW. Only a defined function is honored, never a path:
    # an inherited value must not choose what root runs now or what the
    # generated firewall_restore.sh runs at restore time.
    local fw="/usr/libexec/ApplicationFirewall/socketfilterfw"
    if [[ -n "${OPSEK_SOCKETFILTERFW:-}" ]] && declare -F "$OPSEK_SOCKETFILTERFW" >/dev/null; then
        fw="$OPSEK_SOCKETFILTERFW"
    fi
    local fw_target="$(dirname "$REVERT_JOURNAL")/firewall_restore.sh"
    if command -v "$fw" >/dev/null 2>&1; then
        local fw_global fw_stealth fw_block g s b
        fw_global="$("$fw" --getglobalstate 2>/dev/null || true)"
        fw_stealth="$("$fw" --getstealthmode 2>/dev/null || true)"
        fw_block="$("$fw" --getblockall 2>/dev/null || true)"
        # "(State = 0)" is the only off state. 1 and 2 are both on.
        echo "$fw_global"  | grep -q  "State = 0" && g=off || g=on
        # The stealth and block-all wording changed across macOS releases
        # ("Stealth mode enabled" before, "Firewall stealth mode is on" now).
        # A state that cannot be read is left out of the restore rather than
        # guessed, so restore never turns a protection off by mistake.
        s="$(_fw_switch_state "$fw_stealth")"
        b="$(_fw_switch_state "$fw_block")"
        # Global state last: if it ends up off, stealth and block-all have no
        # effect.
        {
            [[ -n "$s" ]] && printf "'%s' --setstealthmode %s\n" "$fw" "$s"
            [[ -n "$b" ]] && printf "'%s' --setblockall %s\n"    "$fw" "$b"
            printf "'%s' --setglobalstate %s\n" "$fw" "$g"
        } > "$fw_target" 2>/dev/null || true
        chmod 600 "$fw_target" 2>/dev/null || true
    fi

    # Remote Apple Events: revert via launchd because systemsetup needs FDA.
    # Only record if AEServer is currently loaded.
    if launchctl print system/com.apple.AEServer >/dev/null 2>&1; then
        record_revert "launchctl enable system/com.apple.AEServer"
    fi

    # Network time (configure_time_sync) is not journaled. No audit check reads
    # it, and systemsetup -setusingnetworktime needs Full Disk Access, so its
    # revert line would always fail.

    # Internet Sharing NAT (disable_internet_sharing). A SystemConfiguration
    # plist owned by configd, so it is reverted via defaults (the restore loop
    # skips that directory). Read the nested NAT dict and journal the inverse.
    local nat_enabled
    nat_enabled="$(defaults read /Library/Preferences/SystemConfiguration/com.apple.nat NAT 2>/dev/null | grep -oE 'Enabled = [0-9]' | grep -oE '[0-9]' || true)"
    if [[ "$nat_enabled" == "1" ]]; then
        record_revert "defaults write /Library/Preferences/SystemConfiguration/com.apple.nat NAT -dict Enabled -int 1"
    elif [[ "$nat_enabled" == "0" ]]; then
        record_revert "defaults write /Library/Preferences/SystemConfiguration/com.apple.nat NAT -dict Enabled -int 0"
    fi

    # Guest SMB access: journal only the configd-owned plist. AppleFileServer.plist
    # is restored by the cp loop.
    _record_defaults_revert "/Library/Preferences/SystemConfiguration/com.apple.smb.server" "AllowGuestAccess" "bool"

    # Printer sharing (disable_printer_sharing).
    if cupsctl 2>/dev/null | grep -q "_share_printers=1"; then
        record_revert "cupsctl --share-printers"
    fi

    # Wake-on-LAN + hibernate (disable_wake_on_lan, configure_hibernate_mode,
    # harden_kernel). Capture the currently active pmset values.
    local pm key
    for key in womp hibernatemode standby standbydelay DestroyFVKeyOnStandby; do
        pm="$(pmset -g 2>/dev/null | awk -v k="$key" '$1==k{print $2; exit}' || true)"
        if [[ -n "$pm" ]]; then
            case "$key" in
                DestroyFVKeyOnStandby) record_revert "pmset -a destroyfvkeyonstandby $pm" ;;
                *) record_revert "pmset -a $key $pm" ;;
            esac
        fi
    done

    # Aggressive toggles, captured for paranoid and for custom per-module runs.
    # Recording a toggle that the run leaves unchanged does no harm.
    if [[ "$profile" != "recommended" ]]; then
        # Sharing / remote-access daemons (disable_screen_sharing,
        # disable_file_sharing, disable_http_server, disable_nfs_server,
        # disable_unnecessary_daemons).
        _record_launchd_revert "com.apple.screensharing" "/System/Library/LaunchDaemons/com.apple.screensharing.plist"
        _record_launchd_revert "com.apple.AppleFileServer" "/System/Library/LaunchDaemons/com.apple.AppleFileServer.plist"
        _record_launchd_revert "com.apple.smbd" "/System/Library/LaunchDaemons/com.apple.smbd.plist"
        _record_launchd_revert "org.apache.httpd" "/System/Library/LaunchDaemons/org.apache.httpd.plist"
        _record_launchd_revert "com.apple.nfsd" "/System/Library/LaunchDaemons/com.apple.nfsd.plist"
        _record_launchd_revert "com.apple.netbiosd" "/System/Library/LaunchDaemons/com.apple.netbiosd.plist"
        _record_launchd_revert "com.apple.AppleShareClientCore" "/System/Library/LaunchDaemons/com.apple.AppleShareClientCore.plist"
        # Remaining daemons from disable_unnecessary_daemons not covered above.
        _record_launchd_revert "com.apple.dhcp6d" "/System/Library/LaunchDaemons/com.apple.dhcp6d.plist"
        _record_launchd_revert "com.apple.alf.useragent" "/System/Library/LaunchDaemons/com.apple.alf.useragent.plist"
        _record_launchd_revert "com.openssh.sshd" "/System/Library/LaunchDaemons/ssh.plist"

        # Bluetooth daemons and agents (disable_all_bluetooth_services). Power
        # state reverts through the Bluetooth plists. These lines reload the
        # helper services, best effort, for each job that is loaded now.
        local bt_svc
        for bt_svc in com.apple.bluetoothReporter com.apple.bluetoothaudiod com.apple.BluetoothReporter com.apple.bluetooth.cupsd; do
            _record_launchd_revert "$bt_svc" "/System/Library/LaunchDaemons/$bt_svc.plist"
            _record_launchd_revert "$bt_svc" "/System/Library/LaunchAgents/$bt_svc.plist"
        done

        # Wi-Fi association flags (disable_wifi). SystemConfiguration plist owned
        # by configd: revert via defaults, restored as the live Wi-Fi power is.
        _record_defaults_revert "/Library/Preferences/SystemConfiguration/com.apple.airport.preferences" "DisableAssociation" "bool"
        _record_defaults_revert "/Library/Preferences/SystemConfiguration/com.apple.airport.preferences" "AllowEnable" "bool"

        # Location services (disable_location_services). The locationd daemon
        # owns the plist, so journal the inverse instead of relying on a raw cp.
        _record_defaults_revert "/var/db/locationd/Library/Preferences/ByHost/com.apple.locationd" "LocationServicesEnabled" "bool"

        # Fast user switching (disable_fast_user_switching) writes
        # MultipleSessionEnabled in the system .GlobalPreferences. Journal the
        # inverse.
        _record_defaults_revert "/Library/Preferences/.GlobalPreferences" "MultipleSessionEnabled" "bool"

        # Admin password for system-wide preferences (require_admin_system_prefs)
        # flips the "shared" flag of the system.preferences authorization
        # right. No file holds it, so capture the current value and journal a
        # best-effort restore through authorizationdb.
        local sp_shared
        sp_shared="$(security authorizationdb read system.preferences 2>/dev/null | plutil -extract shared raw - 2>/dev/null || true)"
        if [[ "$sp_shared" == "true" || "$sp_shared" == "false" ]]; then
            # Keep the write status separate from temporary file cleanup.
            record_revert "(__opsek_tmp=\$(mktemp) || exit 1; security authorizationdb read system.preferences > \"\$__opsek_tmp\" 2>/dev/null && defaults write \"\$__opsek_tmp\" shared -bool $sp_shared && security authorizationdb write system.preferences < \"\$__opsek_tmp\"; __opsek_status=\$?; rm -f \"\$__opsek_tmp\"; exit \"\$__opsek_status\")"
        fi

        # Remote Management / ARD (disable_remote_management). Best effort: only
        # if the agent is currently running.
        if pgrep -x ARDAgent >/dev/null 2>&1; then
            record_revert "/System/Library/CoreServices/RemoteManagement/ARDAgent.app/Contents/Resources/kickstart -activate -configure -access -on -restart -agent"
        fi

        # Wi-Fi power per interface (disable_wifi). Only if currently on.
        local wifi_ifaces iface pw
        wifi_ifaces="$(networksetup -listallhardwareports 2>/dev/null | awk '/Wi-Fi|AirPort/{getline; print $2}' || true)"
        for iface in $wifi_ifaces; do
            [[ -z "$iface" ]] && continue
            pw="$(networksetup -getairportpower "$iface" 2>/dev/null || true)"
            echo "$pw" | grep -qi "): On" && record_revert "networksetup -setairportpower '$iface' on"
        done

        # IPv6 per network service (disable_ipv6_on_interfaces). Record a revert
        # only where IPv6 is currently automatic (the common case we change).
        local services svc
        services="$(networksetup -listallnetworkservices 2>/dev/null | tail -n +2 || true)"
        while IFS= read -r svc; do
            [[ -z "$svc" || "$svc" == *"*"* ]] && continue
            if networksetup -getinfo "$svc" 2>/dev/null | grep -qi "IPv6: Automatic"; then
                record_revert "networksetup -setv6automatic '$svc'"
            fi
        done <<< "$services"

        # Bluetooth runtime (disable_bluetooth_completely,
        # disable_all_bluetooth_services). backup_file covers the
        # ControllerPowerState plist. Here, journal the nvram override and a
        # reload of blued.
        local bt_nvram
        bt_nvram="$(nvram bluetoothHostControllerSwitchBehavior 2>/dev/null | awk '{print $2}' || true)"
        if [[ -n "$bt_nvram" ]]; then
            record_revert "nvram bluetoothHostControllerSwitchBehavior=$(shell_quote "$bt_nvram")"
        else
            record_revert "nvram -d bluetoothHostControllerSwitchBehavior"
        fi
        record_revert "launchctl load -w '/System/Library/LaunchDaemons/com.apple.blued.plist'"

        # Kernel boot-args (harden_kernel). Restore the prior value, or remove
        # the variable if none was set.
        local bootargs
        bootargs="$(nvram boot-args 2>/dev/null | sed -e 's/^boot-args[[:space:]]*//' || true)"
        if [[ -n "$bootargs" ]]; then
            record_revert "nvram boot-args=$(shell_quote "$bootargs")"
        else
            record_revert "nvram -d boot-args"
        fi
    fi

    # Snapshot account and global password policies for restore.
    local pwpolicy_dir="$CURRENT_BACKUP/var/db/pwpolicy"
    if [[ "$DRY_RUN" == false ]]; then
        mkdir -p "$pwpolicy_dir"
        pwpolicy -getaccountpolicies > "$pwpolicy_dir/account_policies.plist" 2>/dev/null || true
        if [[ -s "$pwpolicy_dir/account_policies.plist" ]]; then
            chmod 600 "$pwpolicy_dir/account_policies.plist"
        fi
    fi
    local global_policy
    global_policy="$(pwpolicy -n /Local/Default -getglobalpolicy 2>/dev/null || true)"
    if [[ -n "$global_policy" ]]; then
        record_revert "pwpolicy -n /Local/Default -setglobalpolicy $(shell_quote "$global_policy")"
    fi

    debug "Revert journal capture complete"
    # Always succeed: this runs as a standalone statement inside apply_profile
    # under `set -e`, and the captures above are all best-effort.
    return 0
}

generate_rollback_script() {
    local backup_dir="$1"
    local timestamp="$2"

    [[ "${OSSEC_GUI_SKIP_BACKUP:-}" == "1" ]] && return 0

    if [[ -z "$backup_dir" || -z "$timestamp" ]]; then
        error "Backup directory and timestamp are required"
        return 1
    fi
    
    local rollback_script="$backup_dir/rollback_hardening_$timestamp.sh"
    
    cat > "$rollback_script" <<'ROLL'
#!/usr/bin/env bash
# Rollback script generated by mac_hardening
set -euo pipefail

BACKUP_DIR="$(dirname "${BASH_SOURCE[0]}")"

echo "Starting rollback from $BACKUP_DIR"

# Restore backed-up files to their original absolute paths. Skip bookkeeping
# files and /etc/sudoers (handled separately).
restore_failures=0
# Read from a process substitution, not a pipe, so the loop runs in this shell
# and restore_failures survives (a `find | while` body runs in a subshell).
while IFS= read -r -d '' src; do
    dest="${src#"$BACKUP_DIR"}"
    if [[ "$dest" == "$src" || "$dest" != /* || "$dest" == "/etc/sudoers" ]]; then
        continue
    fi
    # Daemon-owned plists must not be cp'd back: configd (SystemConfiguration)
    # rejects the write, and com.apple.alf.plist (the firewall) gets re-synced
    # and overwritten by its daemon, clobbering the firewall toggle. These are
    # reverted through the journal / dedicated firewall pass instead.
    case "$dest" in
        /etc/sudoers.d/timeout|/var/db/pwpolicy/account_policies.plist|/.opsek_kind) continue ;;
        /Library/Preferences/SystemConfiguration/*) continue ;;
        /Library/Preferences/com.apple.alf.plist) continue ;;
    esac
    mkdir -p "$(dirname "$dest")" 2>/dev/null || true
    if cp -p "$src" "$dest" 2>/dev/null; then
        # Give per-user files back to their owner: cp as root would otherwise
        # leave the account unable to manage its own preferences.
        case "$dest" in
            /Users/*/*)
                owner="$(echo "$dest" | cut -d/ -f3)"
                if [[ -n "$owner" && "$owner" != "Shared" ]]; then
                    chown "$owner" "$dest" 2>/dev/null || true
                fi
                ;;
        esac
        echo "Restored $dest"
    else
        echo "Failed to restore $dest"
        restore_failures=$((restore_failures + 1))
    fi
done < <(find "$BACKUP_DIR" -type f \
    ! -name 'rollback_hardening_*.sh' \
    ! -name 'revert_state.sh' \
    ! -name 'firewall_restore.sh' \
    ! -name '*.meta' \
    -print0)

if [[ -f "$BACKUP_DIR/etc/sudoers" ]]; then
    echo "Validating sudoers file before restore"

    if visudo -c -f "$BACKUP_DIR/etc/sudoers"; then
        echo "Sudoers file valid, restoring"
        cp "$BACKUP_DIR/etc/sudoers" "/etc/sudoers"
        chmod 0440 /etc/sudoers
    else
        echo "ERROR: Invalid sudoers backup. Skipping this file."
        restore_failures=$((restore_failures + 1))
    fi
fi

# An uncaptured drop-in must stay untouched (including manual snapshots).
if [[ -f "$BACKUP_DIR/etc/sudoers.d/timeout" ]]; then
    if cp -p "$BACKUP_DIR/etc/sudoers.d/timeout" "/etc/sudoers.d/timeout" && chmod 440 /etc/sudoers.d/timeout; then
        echo "Restored /etc/sudoers.d/timeout"
    else
        restore_failures=$((restore_failures + 1))
    fi
elif [[ -f "$BACKUP_DIR/.sudo_timeout_absent.meta" ]]; then
    if ! rm -f /etc/sudoers.d/timeout; then
        restore_failures=$((restore_failures + 1))
    fi
fi

# A missing or empty policy export never proves the original policy was absent.
if [[ -s "$BACKUP_DIR/var/db/pwpolicy/account_policies.plist" ]]; then
    echo "Restoring account password policies from snapshot"
    if ! pwpolicy -setaccountpolicies "$BACKUP_DIR/var/db/pwpolicy/account_policies.plist"; then
        restore_failures=$((restore_failures + 1))
    fi
fi

# Replay the revert journal. Best-effort: missing services or unset nvram
# variables are expected and logged as warnings.
reverted=0
revert_warnings=0
if [[ -f "$BACKUP_DIR/revert_state.sh" ]]; then
    echo "Reverting system toggles from the revert journal"
    while IFS= read -r line; do
        case "$line" in
            ''|\#*) continue ;;
        esac
        if eval "$line" >/dev/null 2>&1; then
            reverted=$((reverted + 1))
        else
            revert_warnings=$((revert_warnings + 1))
            echo "  warning: could not apply revert: $line"
        fi
    done < "$BACKUP_DIR/revert_state.sh"
fi

# Restart affected services
launchctl unload /System/Library/LaunchDaemons/com.apple.auditd.plist 2>/dev/null || true
launchctl load /System/Library/LaunchDaemons/com.apple.auditd.plist 2>/dev/null || true

# Reload the preferences daemon so restored per-user plists take effect without
# a logout (cfprefsd caches preferences in memory).
killall cfprefsd 2>/dev/null || true
killall SystemUIServer 2>/dev/null || true
killall Finder 2>/dev/null || true

# Apply firewall state last, after cfprefsd has settled.
if [[ -f "$BACKUP_DIR/firewall_restore.sh" ]]; then
    echo "Re-applying firewall state (final pass)"
    while IFS= read -r fwline; do
        case "$fwline" in ''|\#*) continue ;; esac
        if eval "$fwline" >/dev/null 2>&1; then
            reverted=$((reverted + 1))
        else
            revert_warnings=$((revert_warnings + 1))
            echo "  warning: could not restore firewall setting: $fwline"
        fi
    done < "$BACKUP_DIR/firewall_restore.sh"
fi

echo ""
echo "Rollback summary:"
echo "  Files restored from snapshot (failures: $restore_failures)."
echo "  System toggles reverted: $reverted (warnings: $revert_warnings)."
echo "Some settings take full effect only after a restart."
echo "Note: a few steps are intentionally not reverted because undoing them would"
echo "weaken the Mac or cannot be undone safely. The root account stays disabled,"
echo "tightened file permissions are left in place, and a removed Guest home is not"
echo "recreated."
if [[ "$restore_failures" -eq 0 && "$revert_warnings" -eq 0 ]]; then
    echo "OPSEK_ROLLBACK_OK"
else
    echo "OPSEK_ROLLBACK_PARTIAL restore_failures=$restore_failures revert_warnings=$revert_warnings"
fi
ROLL
    
    chmod +x "$rollback_script"
    info "Rollback helper saved: $rollback_script"
}

# Write a world-readable <backup_dir>.meta sidecar so the non-root GUI can show
# the saved item count, size and rollback name without descending into the 700
# snapshot dir. Format: fileCount|sizeBytes|rollbackScriptName
write_snapshot_metadata() {
    local backup_dir="$1"
    local timestamp="$2"

    [[ "${OSSEC_GUI_SKIP_BACKUP:-}" == "1" ]] && return 0

    if [[ -z "$backup_dir" || -z "$timestamp" ]]; then
        return 0
    fi
    if [[ "$DRY_RUN" == true ]]; then
        return 0
    fi
    [[ -d "$backup_dir" ]] || return 0

    # Count saved files and commands, excluding the scripts and bookkeeping.
    local file_count command_count journal item_count size_kb size_bytes meta_file
    file_count="$(find "$backup_dir" -type f ! -name 'rollback_hardening_*.sh' \
        ! -name 'revert_state.sh' ! -name 'firewall_restore.sh' ! -name '*.meta' \
        ! -name '.opsek_kind' 2>/dev/null | wc -l | tr -d ' ' || true)"
    item_count=${file_count:-0}
    for journal in "$backup_dir/revert_state.sh" "$backup_dir/firewall_restore.sh"; do
        [[ -f "$journal" ]] || continue
        command_count="$(grep -cvE '^[[:space:]]*(#|$)' "$journal" 2>/dev/null | tr -d ' ' || true)"
        item_count=$((item_count + ${command_count:-0}))
    done
    size_kb="$(du -sk "$backup_dir" 2>/dev/null | awk '{print $1}' || true)"
    size_bytes=$(( ${size_kb:-0} * 1024 ))
    meta_file="${backup_dir}.meta"

    printf '%s|%s|%s\n' "${item_count:-0}" "${size_bytes:-0}" "rollback_hardening_${timestamp}.sh" \
        > "$meta_file" 2>/dev/null || true
    chmod 644 "$meta_file" 2>/dev/null || true
    debug "Snapshot metadata written: $meta_file"
}

# Restore a single file from a snapshot back to its original path.
restore_from_backup() {
    local backup_dir="$1"
    local file="$2"

    if [[ -f "$backup_dir$file" ]]; then
        execute "cp -p '$backup_dir$file' '$file'"
        success "Restored: $file"
        return 0
    else
        warn "Backup not found: $backup_dir$file"
        return 1
    fi
}

# Reads a socketfilterfw stealth or block-all answer and prints "on", "off",
# or nothing when the wording is not recognised. Known shapes:
#   "Firewall stealth mode is on" / "is off"          (current releases)
#   "Stealth mode enabled" / "Stealth mode disabled"  (older releases)
#   "Firewall has block all state set to enabled." / "... disabled."
#   "Firewall is set to block all non-essential incoming connections"
# Off words are tested first: "disabled" contains "abled", never the reverse.
_fw_switch_state() {
    local text
    text="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
    case "$text" in
        *disabled*|*" is off"*|*" mode off"*) echo off ;;
        *enabled*|*" is on"*|*" mode on"*|*"block all non-essential"*|*"blocking all non-essential"*) echo on ;;
        *) ;;
    esac
}
