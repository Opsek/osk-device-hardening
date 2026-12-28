#!/usr/bin/env bash

opsek_check_bluetooth() {
    info "Checking Opsek Bluetooth compliance"

    # Read the live controller state, which is what System Settings shows. The
    # system ControllerPowerState key can be stale and read "disabled" while
    # Bluetooth is on.
    local state
    state="$(system_profiler SPBluetoothDataType 2>/dev/null)"

    if echo "$state" | grep -Eqi "State: On|Bluetooth Power: On"; then
        warn "✗ Opsek - Bluetooth is not disabled"
        return 1
    elif echo "$state" | grep -Eqi "State: Off|Bluetooth Power: Off"; then
        success "✓ Opsek - Bluetooth is disabled"
        return 0
    fi

    # Fallback when system_profiler does not expose the state: require the system
    # power key to be exactly 0 AND the user ByHost power to be off or absent.
    local cps user_pe
    cps="$(defaults read /Library/Preferences/com.apple.Bluetooth ControllerPowerState 2>/dev/null)"
    user_pe="$(user_defaults_read_currenthost com.apple.Bluetooth PowerEnabled 2>/dev/null)"
    if [[ "$cps" == "0" && ( -z "$user_pe" || "$user_pe" == "0" ) ]]; then
        success "✓ Opsek - Bluetooth is disabled"
        return 0
    else
        warn "✗ Opsek - Bluetooth is not disabled"
        return 1
    fi
}

# Shared with disable_wifi. Only return device names safe to use in an execute command.
_wifi_interfaces() {
    local ports
    ports="$(networksetup -listallhardwareports 2>/dev/null)" || return 1
    printf '%s\n' "$ports" | awk '
        /^Hardware Port: (Wi-Fi|AirPort)$/ {
            if (getline <= 0 || $1 != "Device:" || $2 !~ /^en[0-9]+$/) exit 1
            print $2
            found = 1
        }
        END { if (!found) exit 1 }
    '
}

_wifi_power() {
    local response
    response="$(networksetup -getairportpower "$1" 2>/dev/null)" || return 1
    case "$response" in
        "Wi-Fi Power ($1): On"|"AirPort Power ($1): On") echo On ;;
        "Wi-Fi Power ($1): Off"|"AirPort Power ($1): Off") echo Off ;;
        *) return 1 ;;
    esac
}

opsek_check_wifi() {
    info "Checking Opsek Wi-Fi compliance"
    local interfaces interface state unavailable=false
    if ! interfaces="$(_wifi_interfaces)"; then
        info "→ Opsek - Wi-Fi state unavailable (no readable Wi-Fi interface)"
        return 0
    fi
    for interface in $interfaces; do
        if ! state="$(_wifi_power "$interface")"; then
            unavailable=true
        elif [[ "$state" == On ]]; then
            if [[ "${PROFILE:-recommended}" == recommended ]]; then
                info "→ Opsek - Wi-Fi is on (optional, turn off only if using Ethernet)"
                return 0
            fi
            warn "✗ Opsek - Wi-Fi is not disabled"
            return 1
        fi
    done
    if [[ "$unavailable" == true ]]; then
        info "→ Opsek - Wi-Fi state unavailable"
    elif [[ "${PROFILE:-recommended}" == recommended ]]; then
        info "→ Opsek - Wi-Fi is off (optional)"
    else
        success "✓ Opsek - Wi-Fi is disabled"
    fi
}

# Read the login user's live state (sharingd DiscoverableMode, useractivityd,
# controlcenter) instead of Opsek's own markers, so a change made in System
# Settings shows in the scan.
opsek_check_airdrop_handoff() {
    info "Checking Opsek AirDrop, Handoff and AirPlay compliance"

    local issues=0

    # AirDrop
    local mode
    mode="$(user_defaults_read com.apple.sharingd DiscoverableMode 2>/dev/null)"
    if [[ -n "$mode" ]]; then
        case "$mode" in
            Off)
                success "✓ Opsek - AirDrop receiving is off"
                ;;
            "Contacts Only")
                warn "✗ Opsek - AirDrop is discoverable by Contacts Only; set it to No One when not in use"
                issues=$((issues+1))
                ;;
            *)
                # Strip control bytes: log_message uses echo -e and $mode is
                # user-controlled.
                local mode_safe
                mode_safe="$(printf '%s' "$mode" | LC_ALL=C tr -d '[:cntrl:]')"
                warn "✗ Opsek - AirDrop is discoverable ($mode_safe); set it to No One"
                issues=$((issues+1))
                ;;
        esac
    elif user_defaults_read com.apple.NetworkBrowser DisableAirDrop 2>/dev/null | grep -q "^1$"; then
        success "✓ Opsek - AirDrop is disabled"
    else
        warn "✗ Opsek - AirDrop is not disabled"
        issues=$((issues+1))
    fi

    # Handoff. An absent key means enabled, so Handoff counts as off only when
    # both keys read an explicit 0.
    local handoff_off=true key val
    for key in ActivityReceivingAllowed ActivityAdvertisingAllowed; do
        val="$(user_defaults_read_currenthost com.apple.coreservices.useractivityd "$key" 2>/dev/null)"
        [[ -z "$val" ]] && val="$(user_defaults_read com.apple.coreservices.useractivityd "$key" 2>/dev/null)"
        [[ "$val" != "0" ]] && handoff_off=false
    done
    if [[ "$handoff_off" == true ]]; then
        success "✓ Opsek - Handoff is disabled"
    else
        warn "✗ Opsek - Handoff is not disabled"
        issues=$((issues+1))
    fi

    # AirPlay receiver
    local airplay
    airplay="$(user_defaults_read_currenthost com.apple.controlcenter AirPlayReceiverEnabled 2>/dev/null)"
    if [[ "$airplay" == "0" ]]; then
        success "✓ Opsek - AirPlay receiver is off"
    else
        warn "✗ Opsek - AirPlay receiver is enabled"
        issues=$((issues+1))
    fi

    return $issues
}

opsek_check_keyboard_security() {
    info "Checking Opsek keyboard security compliance"
    
    local issues=0
    
    # Read the login user's domain, where secure_keyboard_settings writes
    # through user_execute. Under the GUI's elevated run, a bare `defaults read`
    # reads /var/root, and the warning would never clear.
    if user_defaults_read NSGlobalDomain NSAutomaticSpellingCorrectionEnabled 2>/dev/null | grep -q "0"; then
        success "✓ Opsek - Automatic spelling correction disabled"
    else
        warn "✗ Opsek - Automatic spelling correction enabled"
        issues=$((issues+1))
    fi

    if user_defaults_read NSGlobalDomain NSAutomaticCapitalizationEnabled 2>/dev/null | grep -q "0"; then
        success "✓ Opsek - Automatic capitalization disabled"
    else
        warn "✗ Opsek - Automatic capitalization enabled"
        issues=$((issues+1))
    fi
    
    return $issues
}
