#!/usr/bin/env bash

disable_wifi() {
    info "Opsek - Disabling Wi-Fi"

    local interfaces interface
    if ! interfaces="$(_wifi_interfaces)"; then
        warn "Cannot disable Wi-Fi without a readable interface"
        return 1
    fi

    user_backup_file "Library/Preferences/com.apple.systemuiserver.plist"
    backup_file "/Library/Preferences/SystemConfiguration/com.apple.airport.preferences.plist"

    for interface in $interfaces; do
        execute "networksetup -setairportpower '$interface' off" || return 1
        if [[ "$DRY_RUN" == false && "$(_wifi_power "$interface")" != Off ]]; then
            warn "Could not verify Wi-Fi was disabled on $interface"
            return 1
        fi
    done

    user_execute "defaults write com.apple.systemuiserver 'NSStatusItem Visible com.apple.menu.airport' -bool false" || return 1

    # Prevent automatic joining of Wi-Fi networks
    execute "defaults write /Library/Preferences/SystemConfiguration/com.apple.airport.preferences DisableAssociation -bool true" || return 1

    # Disable Wi-Fi networking entirely
    execute "defaults write /Library/Preferences/SystemConfiguration/com.apple.airport.preferences AllowEnable -bool false" || return 1

    if [[ "$DRY_RUN" == false ]]; then
        success "Wi-Fi completely disabled"
    fi
}

