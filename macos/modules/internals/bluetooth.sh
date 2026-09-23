#!/usr/bin/env bash

# ==============================================================================
# Module Opsek - Bluetooth Management
# ==============================================================================

# Opsek - Completely disable Bluetooth
disable_bluetooth_completely() {
    info "Opsek - Completely disabling Bluetooth"
    
    backup_file "/Library/Preferences/com.apple.Bluetooth.plist"
    user_backup_byhost com.apple.Bluetooth

    execute "defaults write /Library/Preferences/com.apple.Bluetooth ControllerPowerState -int 0"
    execute "launchctl unload -w /System/Library/LaunchDaemons/com.apple.blued.plist 2>/dev/null || true"
    execute "nvram bluetoothHostControllerSwitchBehavior=never"
    user_execute "defaults write com.apple.Bluetooth PrefKeyServicesEnabled -bool false"
    user_execute "defaults -currentHost write com.apple.Bluetooth PowerEnabled -bool false"
    
}

# Enhanced Opsek function to disable all Bluetooth services
disable_all_bluetooth_services() {
    info "Opsek - Disabling all Bluetooth services and daemons"
    
    local bluetooth_services=(
        "com.apple.bluetoothReporter"
        "com.apple.bluetoothaudiod"
        "com.apple.BluetoothReporter"
        "com.apple.bluetooth.cupsd"
    )
    
    for service in "${bluetooth_services[@]}"; do
        execute "launchctl unload -w /System/Library/LaunchDaemons/$service.plist 2>/dev/null || true"
        execute "launchctl unload -w /System/Library/LaunchAgents/$service.plist 2>/dev/null || true"
    done
    
}

