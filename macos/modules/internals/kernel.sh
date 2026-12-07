#!/usr/bin/env bash

secure_keyboard_settings() {
    info "Opsek - Configuring secure keyboard settings"
    
    user_backup_file "Library/Preferences/.GlobalPreferences.plist"
    user_backup_file "Library/Preferences/com.apple.universalaccess.plist"

    user_execute "defaults write NSGlobalDomain ApplePressAndHoldEnabled -bool false"

    user_execute "defaults write NSGlobalDomain KeyRepeat -int 2"
    user_execute "defaults write NSGlobalDomain InitialKeyRepeat -int 15"

    user_execute "defaults write NSGlobalDomain NSAutomaticSpellingCorrectionEnabled -bool false"

    user_execute "defaults write NSGlobalDomain NSAutomaticCapitalizationEnabled -bool false"

    user_execute "defaults write NSGlobalDomain NSAutomaticPeriodSubstitutionEnabled -bool false"

    user_execute "defaults write NSGlobalDomain NSAutomaticQuoteSubstitutionEnabled -bool false"
    user_execute "defaults write NSGlobalDomain NSAutomaticDashSubstitutionEnabled -bool false"

    # AppleKeyboardUIMode 3 turns on full keyboard access, so Tab moves focus
    # between all controls.
    user_execute "defaults write NSGlobalDomain AppleKeyboardUIMode -int 3"

    user_execute "defaults write com.apple.universalaccess keyboardNavigation -bool true"
    
}

harden_kernel() {
    info "Opsek - Hardening kernel parameters"
    
    # Turn on verbose boot. Keep the existing boot-args, which the machine may
    # need, and append -v unless they already contain the text "-v". KASLR is
    # not affected.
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
    
    # Hibernate to disk and remove the FileVault key from memory on standby.
    execute "pmset -a hibernatemode 25"
    execute "pmset -a destroyfvkeyonstandby 1"
    
}

enhance_logging() {
    info "Opsek - Enhancing system logging"
    
    backup_file "/Library/Preferences/com.apple.installer.plist"
    execute "defaults write /Library/Preferences/com.apple.installer UsePackageInstallationLog -bool true"

    # Audit log retention belongs to configure_audit_retention (CIS 3.3). This
    # function runs later in the paranoid profile, so an expire-after write here
    # would override it.
}

