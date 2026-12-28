#!/usr/bin/env bash

cis_check_filevault() {
    info "Checking FileVault compliance"
    
    if fdesetup status | grep -q "FileVault is On"; then
        success "✓ CIS 2.6.1 - FileVault is enabled"
        return 0
    else
        # Critical control: emit as a failure (not a warning) so disk
        # encryption being off is reflected in the score, not half-credited.
        error "✗ CIS 2.6.1 - FileVault is not enabled"
        return 1
    fi
}

cis_check_firewall() {
    info "Checking Firewall compliance"

    # macOS 15 and later print "blocking all non-essential" in block-all mode,
    # not "Firewall is enabled". Match every answer that means on. Any other
    # answer fails.
    if /usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate 2>/dev/null \
        | grep -Eqi "firewall is enabled|blocking all non-essential|set to block all"; then
        success "✓ CIS 2.7.1 - Firewall is enabled"
        return 0
    else
        error "✗ CIS 2.7.1 - Firewall is not enabled"
        return 1
    fi
}

# cis_check_firewall only confirms that the firewall is on. This check also
# reports a firewall that is on without stealth mode, and shows the block-all
# state.
cis_check_firewall_hardening() {
    info "Checking Firewall stealth mode and block-all-incoming"

    local fw="/usr/libexec/ApplicationFirewall/socketfilterfw"
    local issues=0

    if [[ ! -x "$fw" ]]; then
        info "→ CIS 2.7 - socketfilterfw not present on this build, skipping stealth/block-all check"
        return 0
    fi

    # Stealth mode only matters while the firewall is on. macOS keeps the
    # stealth preference set after the firewall is turned off, so check that
    # the firewall is on first.
    local fw_on=false
    if "$fw" --getglobalstate 2>/dev/null | grep -Eqi "firewall is enabled|blocking all non-essential|set to block all"; then
        fw_on=true
    fi

    # Current macOS prints "stealth mode is on". Older releases print "Stealth
    # mode enabled".
    if [[ "$fw_on" == true ]] && "$fw" --getstealthmode 2>/dev/null | grep -Eqi "stealth mode is on|stealth mode enabled"; then
        success "✓ CIS 2.7.2 - Firewall stealth mode is enabled"
    elif [[ "$fw_on" != true ]]; then
        warn "✗ CIS 2.7.2 - Firewall stealth mode is off (the firewall itself is disabled)"
        issues=$((issues+1))
    else
        warn "✗ CIS 2.7.2 - Firewall stealth mode is not enabled"
        issues=$((issues+1))
    fi

    # Block-all is an optional, Paranoid-only control because it breaks AirDrop,
    # printer and file sharing. Off is the intended state for the Recommended
    # profile, so report it as info (neutral), never a failure.
    if "$fw" --getblockall 2>/dev/null | grep -Eqi "blocking all non-essential|set to block all"; then
        success "✓ CIS 2.7.3 - Firewall blocks all incoming connections"
    else
        info "→ CIS 2.7.3 - Block all incoming is off (intended for Recommended; the Paranoid profile turns it on)"
    fi

    return $issues
}

# Read the cached LastUpdatesAvailable count, so the check is instant and works
# offline.
cis_check_software_updates() {
    info "Checking for pending software updates"

    local pending
    if ! pending="$(defaults read /Library/Preferences/com.apple.SoftwareUpdate LastUpdatesAvailable 2>/dev/null)" ||
       ! [[ "$pending" =~ ^[0-9]+$ ]]; then
        info "→ CIS 1.1 - Update status unknown (no cached update count). Open Software Update to refresh."
        return 0
    fi

    if [[ "$pending" =~ ^0+$ ]]; then
        success "✓ CIS 1.1 - No pending software updates"
        return 0
    else
        # Informational, not scored: a detected pending update is real system
        # state that a snapshot restore cannot undo (you cannot un-detect an
        # available update), so counting it against the score would make the
        # score fail to return to baseline after a restore. The user still sees
        # it and can install from System Settings.
        info "→ CIS 1.1 - $pending pending software update(s) available; install from System Settings (not counted in the score)"
        return 0
    fi
}

# Accept a delay of up to 5 seconds. Use the same threshold for the scan and
# require_password_wake.
_screen_lock_is_prompt() {
    if [[ -n "$1" ]]; then
        printf '%s\n' "$1" | grep -Eqi 'screenLock delay is (immediate|[0-5] seconds?)([[:space:].]|$)'
        return
    fi
    # Legacy fallback. Compare literal values without evaluating defaults as arithmetic.
    [[ "$(user_defaults_read com.apple.screensaver askForPassword 2>/dev/null)" == 1 &&
       "$(user_defaults_read com.apple.screensaver askForPasswordDelay 2>/dev/null)" == [0-5] ]]
}

cis_check_lockscreen() {
    info "Checking lock screen password settings"
    local status
    status="$(user_screenlock_status 2>/dev/null || true)"
    if ! _screen_lock_is_prompt "$status"; then
        if echo "$status" | grep -qi 'screenLock is off'; then
            warn "✗ CIS 5.9 - Screen lock is off: a password is not required after the screen saver or display turns off"
        elif echo "$status" | grep -Eqi 'screenLock delay is [0-9]+ seconds?'; then
            warn "✗ CIS 5.9 - Screen lock password delay is too long; set it to Immediately"
        else
            warn "✗ CIS 5.9 - Screen lock could not be confirmed; set Require password to Immediately in System Settings > Lock Screen"
        fi
        return 1
    elif [[ -z "$status" ]]; then
        success "✓ CIS 5.9 - Screen lock password appears required (legacy read, confirm in System Settings > Lock Screen)"
    else
        success "✓ CIS 5.9 - Screen lock requires a password within 5 seconds"
    fi
}

cis_check_admin_required() {
    info "Checking admin password requirement for system settings"

    local shared
    shared="$(security authorizationdb read system.preferences 2>/dev/null | plutil -extract shared raw - 2>/dev/null)"

    if [[ "$shared" == "false" ]]; then
        success "✓ CIS 5.11 - Administrator password required for system-wide settings"
        return 0
    else
        warn "✗ CIS 5.11 - Administrator password is not required for system-wide settings"
        return 1
    fi
}

cis_check_file_extensions() {
    info "Checking filename extension visibility"

    local show
    show="$(user_defaults_read NSGlobalDomain AppleShowAllExtensions 2>/dev/null)"

    if [[ "$show" == "1" ]]; then
        success "✓ CIS 6.2 - All filename extensions are shown"
        return 0
    else
        warn "✗ CIS 6.2 - All filename extensions are not shown"
        return 1
    fi
}

cis_check_gatekeeper() {
    info "Checking Gatekeeper compliance"
    
    if spctl --status | grep -q "assessments enabled"; then
        success "✓ CIS 2.8 - Gatekeeper is enabled"
        return 0
    else
        error "✗ CIS 2.8 - Gatekeeper is not enabled"
        return 1
    fi
}

cis_check_remote_services() {
    info "Checking remote services compliance"
    
    local issues=0
    
    # Check SSH (remote login). systemsetup -getremotelogin needs Full Disk
    # Access and fails under the GUI's root-without-FDA context, returning an
    # admin error that is easily misread as "SSH enabled". The sshd launchd job
    # state is readable without FDA and reflects the same on/off.
    local ssh_job jobs
    if ssh_job="$(launchctl print system/com.openssh.sshd 2>&1)"; then
        warn "✗ CIS 2.4.5 - SSH is enabled"
        issues=$((issues+1))
    elif [[ "$ssh_job" == *'Could not find service "com.openssh.sshd"'* ]]; then
        success "✓ CIS 2.4.5 - SSH is disabled"
    else
        info "→ CIS 2.4.5 - SSH state unavailable"
    fi

    if ! jobs="$(launchctl list 2>/dev/null)" ||
       ! [[ "$jobs" =~ ^PID[[:space:]]+Status[[:space:]]+Label ]]; then
        info "→ CIS 2.4.3 - Screen Sharing state unavailable"
    elif printf '%s\n' "$jobs" | grep -E '[[:space:]]com\.apple\.screensharing$' >/dev/null; then
        warn "✗ CIS 2.4.3 - Screen Sharing is enabled"
        issues=$((issues+1))
    else
        success "✓ CIS 2.4.3 - Screen Sharing is disabled"
    fi
    
    # Check Remote Apple Events. Capture stderr too and branch explicitly: any
    # output that is neither "On" nor "Off" (a systemsetup error, or the feature
    # being absent on newer Mac models) is reported as not-applicable rather than
    # a false "enabled".
    local rae
    rae="$(systemsetup -getremoteappleevents 2>&1)" || rae=""
    if echo "$rae" | grep -qi "remote apple events: on"; then
        warn "✗ CIS 2.4.1 - Remote Apple Events enabled"
        issues=$((issues+1))
    elif echo "$rae" | grep -qi "remote apple events: off"; then
        success "✓ CIS 2.4.1 - Remote Apple Events disabled"
    else
        info "→ CIS 2.4.1 - Remote Apple Events state unavailable (often not present on newer Macs)"
    fi
    
    return $issues
}

cis_check_user_settings() {
    info "Checking user settings compliance"
    
    local issues=0
    
    # Do not log account names. Distinguish an absent key from a failed
    # read by checking that the enclosing domain is readable and lacks it.
    local domain=/Library/Preferences/com.apple.loginwindow settings guest
    if defaults read "$domain" autoLoginUser >/dev/null 2>&1; then
        warn "✗ CIS 5.8 - Automatic login is enabled"
        issues=$((issues+1))
    elif settings="$(defaults read "$domain" 2>/dev/null)" &&
         [[ "$settings" == "{"*"}" && "$settings" != *autoLoginUser* ]]; then
        success "✓ CIS 5.8 - Automatic login is disabled"
    else
        info "→ CIS 5.8 - Automatic login state unavailable"
    fi

    guest="$(defaults read "$domain" GuestEnabled 2>/dev/null)" || guest=""
    case "$guest" in
        0) success "✓ CIS 6.1.3 - Guest account is disabled" ;;
        1)
            warn "✗ CIS 6.1.3 - Guest account is enabled"
            issues=$((issues+1))
            ;;
        *) info "→ CIS 6.1.3 - Guest account state unavailable" ;;
    esac

    # Password screensaver is covered in detail by cis_check_lockscreen (read
    # from the login user's domain, not root). Not repeated here to avoid a
    # duplicate, wrong-domain CIS 5.9 row.

    return $issues
}
