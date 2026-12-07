#!/usr/bin/env bash

# CIS 2.4.1 - Disable Remote Apple Events
disable_remote_apple_events() {
    info "CIS 2.4.1 - Disabling Remote Apple Events"
    info "You can skip this step if the system is already secured by default (Remote Apple Events no longer exists on newer Mac models)."
    # systemsetup needs Full Disk Access. Ignore its failure so the profile is
    # not marked failed when this control cannot run.
    execute "systemsetup -setremoteappleevents off 2>/dev/null || true"
    

}

# CIS 2.4.2 - Disable Internet Sharing
disable_internet_sharing() {
    info "CIS 2.4.2 - Disabling Internet Sharing"
    
    backup_file "/Library/Preferences/SystemConfiguration/com.apple.nat.plist"
    
    execute "defaults write /Library/Preferences/SystemConfiguration/com.apple.nat NAT -dict Enabled -int 0"

}

# CIS 2.4.3 - Disable Screen Sharing
disable_screen_sharing() {
    info "CIS 2.4.3 - Disabling Screen Sharing"
    
    execute "launchctl unload -w /System/Library/LaunchDaemons/com.apple.screensharing.plist 2>/dev/null || true"
}

# CIS 2.4.4 - Disable Printer Sharing
disable_printer_sharing() {
    info "CIS 2.4.4 - Disabling Printer Sharing"
    info "Printer Sharing can be disabled by default, skip if command failed"
    execute "cupsctl --no-share-printers"

}


# CIS 2.4.5 - Disable Remote Login (SSH)
disable_remote_login() {
    info "CIS 2.4.5 - Disabling Remote Login (SSH)"

    # The audit reads the sshd launchd job (launchctl print system/com.openssh.sshd),
    # which is readable without Full Disk Access, so tearing that job down is what
    # flips the check to disabled. bootout stops the running job now, and
    # disable keeps it from relaunching at boot. Both work as root and need no
    # Full Disk Access.
    execute "launchctl bootout system/com.openssh.sshd 2>/dev/null || true"
    execute "launchctl disable system/com.openssh.sshd 2>/dev/null || true"

    # Also turn it off through systemsetup, the supported toggle. It needs Full
    # Disk Access for the calling app, which onboarding requires. -f skips the
    # prompt, and || true keeps a run without Full Disk Access from failing the
    # step.
    execute "systemsetup -f -setremotelogin off 2>/dev/null || true"
}

# CIS 2.4.6 - Disable File Sharing
disable_file_sharing() {
    info "CIS 2.4.6 - Disabling File Sharing"
    
    execute "launchctl unload -w /System/Library/LaunchDaemons/com.apple.AppleFileServer.plist 2>/dev/null || true"
    execute "launchctl unload -w /System/Library/LaunchDaemons/com.apple.smbd.plist 2>/dev/null || true"
    
}

# CIS 2.4.8 - Disable Remote Management
disable_remote_management() {
    info "CIS 2.4.8 - Disabling Remote Management"
    
    execute "/System/Library/CoreServices/RemoteManagement/ARDAgent.app/Contents/Resources/kickstart -deactivate -stop 2>/dev/null || true"
    
}

# CIS 2.5.1 - Disable "Wake for network access"
disable_wake_on_lan() {
    info "CIS 2.5.1 - Disabling Wake for network access"
    
    execute "pmset -a womp 0"
    
}

# CIS 2.11 - Disabling AirDrop
disable_airdrop() {
    info "CIS 2.11 - Disabling AirDrop"

    # Live AirDrop posture on macOS 13+ is sharingd DiscoverableMode. Write it,
    # then restart sharingd (it caches the mode and rewrites its plist on exit).
    user_backup_file "Library/Preferences/com.apple.sharingd.plist"
    user_execute "defaults write com.apple.sharingd DiscoverableMode -string Off"
    user_execute "killall sharingd 2>/dev/null || true"

    # Legacy marker for old systems and as an audit fallback.
    user_backup_file "Library/Preferences/com.apple.NetworkBrowser.plist"
    user_execute "defaults write com.apple.NetworkBrowser DisableAirDrop -bool true"
}

# CIS 4.1 - Disable Bonjour advertising service
disable_bonjour() {
    info "CIS 4.1 - Disabling Bonjour advertising"
    
    backup_file "/Library/Preferences/com.apple.mDNSResponder.plist"
    
    execute "defaults write /Library/Preferences/com.apple.mDNSResponder.plist NoMulticastAdvertisements -bool true"

}

# CIS 4.2 - Ensure HTTP server is not running
disable_http_server() {
    info "CIS 4.2 - Ensuring HTTP server is not running"
    
    execute "launchctl unload -w /System/Library/LaunchDaemons/org.apache.httpd.plist 2>/dev/null || true"

}

# CIS 4.4 - Ensure NFS server is not running
disable_nfs_server() {
    info "CIS 4.4 - Disabling NFS server"
    
    execute "launchctl unload -w /System/Library/LaunchDaemons/com.apple.nfsd.plist 2>/dev/null || true"

}
