#!/usr/bin/env bash

# ==============================================================================
# Module Opsek - Kernel Hardening
# ==============================================================================

# Opsek - Secure keyboard settings
secure_keyboard_settings() {
    info "Opsek - Configuring secure keyboard settings"
    
    user_backup_file "Library/Preferences/.GlobalPreferences.plist"
    user_backup_file "Library/Preferences/com.apple.universalaccess.plist"

    # Disable press and hold for accented characters
    user_execute "defaults write NSGlobalDomain ApplePressAndHoldEnabled -bool false"

    # Set fast key repeat rate
    user_execute "defaults write NSGlobalDomain KeyRepeat -int 2"
    user_execute "defaults write NSGlobalDomain InitialKeyRepeat -int 15"

    # Disable automatic spelling correction
    user_execute "defaults write NSGlobalDomain NSAutomaticSpellingCorrectionEnabled -bool false"

    # Disable automatic capitalization
    user_execute "defaults write NSGlobalDomain NSAutomaticCapitalizationEnabled -bool false"

    # Disable automatic period substitution
    user_execute "defaults write NSGlobalDomain NSAutomaticPeriodSubstitutionEnabled -bool false"

    # Disable smart quotes and dashes
    user_execute "defaults write NSGlobalDomain NSAutomaticQuoteSubstitutionEnabled -bool false"
    user_execute "defaults write NSGlobalDomain NSAutomaticDashSubstitutionEnabled -bool false"

    # Disable keyboard navigation to move focus between controls
    user_execute "defaults write NSGlobalDomain AppleKeyboardUIMode -int 3"

    # Secure keyboard access for assistive devices
    user_execute "defaults write com.apple.universalaccess keyboardNavigation -bool true"
    
}

# Harden kernel parameters
harden_kernel() {
    info "Opsek - Hardening kernel parameters"
    
    # Ensure verbose boot without clobbering existing boot-args the machine may
    # need (KASLR is left intact either way). Preserve current flags and only
    # append -v when it is missing.
    local current_bootargs new_bootargs
    current_bootargs="$(nvram boot-args 2>/dev/null | sed 's/^boot-args[[:space:]]*//')"
    if [[ "$current_bootargs" == *-v* ]]; then
        new_bootargs="$current_bootargs"
    elif [[ -n "$current_bootargs" ]]; then
        new_bootargs="$current_bootargs -v"
    else
        new_bootargs="-v"
    fi
    execute "nvram boot-args='$new_bootargs'" || warn "Could not set boot arguments"
    
    # Configure hibernation for security
    execute "pmset -a hibernatemode 25"
    execute "pmset -a destroyfvkeyonstandby 1"
    
}

# Configure logging enhancements
enhance_logging() {
    info "Opsek - Enhancing system logging"
    
    # Enable install logging
    backup_file "/Library/Preferences/com.apple.installer.plist"
    execute "defaults write /Library/Preferences/com.apple.installer UsePackageInstallationLog -bool true"

    # Audit log retention is owned by configure_audit_retention (CIS 3.3).
    # Setting expire-after here too clobbered it (this function runs later in
    # the paranoid profile), so it is intentionally left alone.
}

