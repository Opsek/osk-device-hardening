#!/usr/bin/env bash

# CIS 5.1.1 - Secure Home Folders
secure_home_folders() {
    info "CIS 5.1.1 - Securing home folder permissions"
    
    for user_home in /Users/*; do
        if [[ -L "$user_home" ]]; then
            warn "Skipping symlinked /Users entry: $user_home"
            continue
        fi

        if [[ -d "$user_home" ]] && [[ "$(basename "$user_home")" != "Shared" ]]; then
            execute "chmod 700 '$user_home'" || warn "Could not secure $user_home"
        fi
    done
    

}

# CIS 5.1.2 - Check System Wide Applications for appropriate permissions
check_application_permissions() {
    info "CIS 5.1.2 - Checking system application permissions"

    # /System/Applications lives on the sealed, read-only system volume
    # (SSV, always present on macOS 11+), so only the writable /Applications
    # on the data volume is worth touching.
    execute "chmod -R o-w /Applications"


}

# CIS 5.1.3 - Check System folder for world writable files
fix_system_permissions() {
    info "CIS 5.1.3 - Fixing world-writable files in System folder"

    # /System and most of /usr are on the sealed read-only system volume, so
    # scanning them takes minutes and can change nothing. Only /usr/local is on
    # the writable data volume. Batch the chmod with -exec ... + instead of one
    # process per file.
    execute "find /usr/local -type f -perm -002 -exec chmod o-w {} + 2>/dev/null || true"

}

# CIS 5.1.4 - Check Library folder for world writable files
fix_library_permissions() {
    info "CIS 5.1.4 - Fixing world-writable files in Library folder"

    execute "find /Library -type f -perm -002 -exec chmod o-w {} + 2>/dev/null || true"

}

# CIS 5.2 - Password Policy
configure_password_policy() {
    info "CIS 5.2 - Configuring password policy"

    # Set content rules only. An expiration rule would lock out users whose
    # passwords are older than the limit. Content rules do not reject the
    # current password.
    execute "pwpolicy -n /Local/Default -setglobalpolicy 'minChars=14 requiresAlpha=1 requiresNumeric=1'"

}

# CIS 5.3 - Reduce the sudo timeout period
configure_sudo_timeout() {
    info "CIS 5.3 - Configuring sudo timeout"
    
    local had_timeout=false captured_timeout=false
    backup_file "/etc/sudoers"
    backup_file "/etc/sudoers.d/timeout"
    if [[ "${DRY_RUN:-false}" != true ]]; then
        if [[ -e /etc/sudoers.d/timeout || -L /etc/sudoers.d/timeout ]]; then
            had_timeout=true
        fi
        if [[ "${BACKUP_ENABLED:-true}" == true && "${OSSEC_GUI_SKIP_BACKUP:-}" != 1 ]]; then
            [[ -n "${CURRENT_BACKUP:-}" && -d "$CURRENT_BACKUP" ]] || return 1
            if [[ "$had_timeout" == false ]]; then
                : > "$CURRENT_BACKUP/.sudo_timeout_absent.meta" || return 1
            elif [[ -f "$CURRENT_BACKUP/etc/sudoers.d/timeout" ]] &&
                cmp -s /etc/sudoers.d/timeout "$CURRENT_BACKUP/etc/sudoers.d/timeout"; then
                captured_timeout=true
            else
                warn "Could not back up the existing sudo timeout. Leaving it unchanged."
                return 1
            fi
        fi
    fi

    if execute "printf 'Defaults timestamp_timeout=0\n' | tee /etc/sudoers.d/timeout >/dev/null" &&
       execute "chmod 440 /etc/sudoers.d/timeout"; then
        [[ "${DRY_RUN:-false}" == true ]] && return 0
        if visudo -cf /etc/sudoers >/dev/null 2>&1 &&
           visudo -cf /etc/sudoers.d/timeout >/dev/null 2>&1; then
            return 0
        fi
    fi

    # Only this drop-in was edited. Recover the prior file if available.
    warn "Could not apply or validate the sudo timeout."
    if [[ "$captured_timeout" == true ]]; then
        restore_from_backup "$CURRENT_BACKUP" "/etc/sudoers.d/timeout" || true
    elif [[ "$had_timeout" == false && "${DRY_RUN:-false}" != true ]]; then
        execute "rm -f /etc/sudoers.d/timeout"
    fi
    return 1
}

# CIS 5.4 - Automatically lock the login keychain for inactivity
configure_keychain_lock() {
    info "CIS 5.4 - Configuring keychain auto-lock"

    # Run as the login user so security targets the correct default keychain.
    user_execute "security set-keychain-settings -t 21600 -l"

}

# CIS 5.5 - Ensure login keychain is locked when the computer sleeps
configure_keychain_sleep_lock() {
    info "CIS 5.5 - Configuring keychain lock on sleep"

    user_execute "security set-keychain-settings -l"

}

# CIS 5.6 - Enable OCSP and CRL certificate checking
enable_certificate_checking() {
    info "CIS 5.6 - Enabling certificate revocation checking"
    
    user_backup_file "Library/Preferences/com.apple.security.revocation.plist"

    user_execute "defaults write com.apple.security.revocation CRLStyle -string RequireIfPresent"
    user_execute "defaults write com.apple.security.revocation OCSPStyle -string RequireIfPresent"
    
}

# CIS 5.7 - Do not enable the "root" account
disable_root_account() {
    info "CIS 5.7 - Ensuring root account is disabled"
    
    execute "dscl . -create /Users/root UserShell /usr/bin/false"
    
}

# CIS 5.8 - Disable automatic login
disable_automatic_login() {
    info "CIS 5.8 - Disabling automatic login"
    
    backup_file "/Library/Preferences/com.apple.loginwindow.plist"
    
    execute "defaults delete /Library/Preferences/com.apple.loginwindow autoLoginUser 2>/dev/null || true"
    
}

# CIS 5.9 - Require a password to wake the computer from sleep or screen saver
require_password_wake() {
    info "CIS 5.9 - Requiring password on wake"

    # On macOS 13 and later, no script can set this. sysadminctl asks for a
    # password, and the defaults keys are ignored. Read the state and warn.
    local status
    status="$(user_screenlock_status 2>/dev/null || true)"

    if _screen_lock_is_prompt "$status"; then
        success "CIS 5.9 - A password is already required within 5 seconds of the screen saver"
    else
        OPSEK_MANUAL_REQUIRED=true
        warn "CIS 5.9 - Set Require password to Immediately in System Settings > Lock Screen. This cannot be set from a script on this macOS; the MDM profile can enforce it."
    fi
}

# CIS 5.11 - Require an administrator password to access system-wide preferences
require_admin_system_prefs() {
    info "CIS 5.11 - Requiring admin password for system preferences"
    
    local temp_dir
    local auth_plist
    temp_dir="$(mktemp -d "${TMPDIR:-/tmp}/system.preferences.XXXXXX")" || {
        warn "Could not create secure temporary directory for system.preferences"
        return 1
    }
    chmod 700 "$temp_dir"
    auth_plist="$temp_dir/system.preferences.plist"

    execute "security authorizationdb read system.preferences > '$auth_plist'"
    execute "defaults write '$auth_plist' shared -bool false"
    execute "security authorizationdb write system.preferences < '$auth_plist'"
    rm -rf "$temp_dir"
    
}

# CIS 5.12 - Disable ability to login to another user's active and locked session
disable_fast_user_switching() {
    info "CIS 5.12 - Disabling fast user switching"
    
    backup_file "/Library/Preferences/.GlobalPreferences.plist"
    
    execute "defaults write /Library/Preferences/.GlobalPreferences MultipleSessionEnabled -bool false"
    
}

# CIS 5.16 - Secure individual keychains and items
secure_keychains() {
    info "CIS 5.16 - Securing keychains"

    user_execute "security set-keychain-settings -t 21600 -l"

}
