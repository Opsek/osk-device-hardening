#!/usr/bin/env bash

# ==============================================================================
# Module CIS - Configuration utilisateurs
# ==============================================================================

# NOTE: CIS 5.8, 5.9, 5.11 and 5.12 live in modules/cis/permissions.sh.
# They are kept there as the canonical implementations.

# CIS 5.13 - Create a custom message for the Login Screen
set_login_message() {
    info "CIS 5.13 - Setting login screen message"
    
    backup_file "/Library/Preferences/com.apple.loginwindow.plist"
    
    local login_message="This system is for authorized users only. All activity is logged and monitored."
    execute "defaults write /Library/Preferences/com.apple.loginwindow LoginwindowText '$login_message'"
    
}


# CIS 6.1.1 - Display login window as name and password
configure_login_window_style() {
    info "CIS 6.1.1 - Configuring login window style"
    
    backup_file "/Library/Preferences/com.apple.loginwindow.plist"
    
    execute "defaults write /Library/Preferences/com.apple.loginwindow SHOWFULLNAME -bool true"
    
}

# CIS 6.1.2 - Disable "Show password hints"
disable_password_hints() {
    info "CIS 6.1.2 - Disabling password hints"
    
    backup_file "/Library/Preferences/com.apple.loginwindow.plist"
    
    execute "defaults write /Library/Preferences/com.apple.loginwindow RetriesUntilHint -int 0"
    
}

# CIS 6.1.3 - Disable guest account login
disable_guest_account() {
    info "CIS 6.1.3 - Disabling guest account"
    
    backup_file "/Library/Preferences/com.apple.loginwindow.plist"
    
    execute "defaults write /Library/Preferences/com.apple.loginwindow GuestEnabled -bool false"
    execute "sysadminctl -guestAccount off 2>/dev/null || true"
    
}

# CIS 6.1.4 - Disable "Allow guests to connect to shared folders"
disable_guest_shared_folders() {
    info "CIS 6.1.4 - Disabling guest access to shared folders"
    
    backup_file "/Library/Preferences/com.apple.AppleFileServer.plist"
    backup_file "/Library/Preferences/SystemConfiguration/com.apple.smb.server.plist"
    
    execute "defaults write /Library/Preferences/com.apple.AppleFileServer guestAccess -bool false"
    execute "defaults write /Library/Preferences/SystemConfiguration/com.apple.smb.server AllowGuestAccess -bool false"
    
}

# CIS 6.1.5 - Remove Guest home folder
remove_guest_home() {
    info "CIS 6.1.5 - Removing guest home folder"
    
    execute "rm -rf /Users/Guest" || true
    
}

# CIS 6.2 - Turn on filename extensions
show_filename_extensions() {
    info "CIS 6.2 - Showing filename extensions"
    
    user_backup_file "Library/Preferences/.GlobalPreferences.plist"

    user_execute "defaults write NSGlobalDomain AppleShowAllExtensions -bool true"
    # Restart Finder so the change is visible immediately for the user.
    user_execute "killall Finder 2>/dev/null || true"

}

# CIS 6.3 - Disable the automatic run of safe files in Safari
disable_safari_safe_files() {
    info "CIS 6.3 - Disabling Safari automatic safe file opening"
    
    user_backup_file "Library/Preferences/com.apple.Safari.plist"

    user_execute "defaults write com.apple.Safari AutoOpenSafeDownloads -bool false"

}
