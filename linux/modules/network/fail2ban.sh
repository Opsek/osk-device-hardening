#!/usr/bin/env bash

install_fail2ban() {
    # Check if fail2ban is enabled in current profile
    local fail2ban_enabled
    fail2ban_enabled=$(get_profile_setting "FAIL2BAN_ENABLED")
    if [[ "$fail2ban_enabled" != "yes" ]]; then
        log_info "Fail2ban installation skipped - disabled in current profile"
        return 0
    fi

    log_info "Installing Fail2ban intrusion prevention system (paranoid mode)"

    # Install fail2ban based on distribution
    case "$PLATFORM_FAMILY" in
        debian)
            # python3-systemd is needed by "backend = systemd" in jail.local
            # (Debian 12 and Ubuntu 24.04 have no /var/log/auth.log by default).
            pkg_install fail2ban python3-pyinotify python3-systemd || {
                log_error "Failed to install fail2ban packages"
                return 1
            }
            ;;
        rhel|fedora)
            # EPEL repository might be needed for RHEL/CentOS
            if [[ "$PLATFORM_FAMILY" == "rhel" ]]; then
                pkg_install epel-release || {
                    log_error "Failed to install EPEL repository"
                    return 1
                }
            fi
            pkg_install fail2ban fail2ban-systemd || {
                log_error "Failed to install fail2ban packages"
                return 1
            }
            ;;
        *)
            log_error "Unsupported platform family for fail2ban: $PLATFORM_FAMILY"
            return 1
            ;;
    esac

    # In dry-run nothing was installed: there is no binary to verify yet.
    if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
        log_info "[dry-run] would verify fail2ban-client and create /etc/fail2ban/jail.d"
        return 0
    fi

    # Verify installation
    if ! command -v fail2ban-client >/dev/null 2>&1; then
        log_error "fail2ban-client command not found after installation"
        return 1
    fi

    # Create required directories
    mkdir -p /etc/fail2ban/jail.d || {
        log_error "Failed to create fail2ban configuration directories"
        return 1
    }

    log_info "Fail2ban installation completed successfully"
}

configure_fail2ban() {
    # Check if fail2ban is enabled in current profile
    local fail2ban_enabled
    fail2ban_enabled=$(get_profile_setting "FAIL2BAN_ENABLED")
    if [[ "$fail2ban_enabled" != "yes" ]]; then
        log_info "Fail2ban configuration skipped - disabled in current profile"
        return 0
    fi

    log_info "Configuring Fail2ban security policies (paranoid mode)"
    log_info "Setting up strict intrusion detection rules and ban policies"
    
    # Ensure fail2ban configuration directory exists
    if [[ ! -d /etc/fail2ban ]]; then
        log_info "Creating fail2ban configuration directory"
        if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
            log_info "[dry-run] mkdir -p /etc/fail2ban"
        else
            mkdir -p /etc/fail2ban || {
                log_error "Failed to create /etc/fail2ban directory"
                return 1
            }
        fi
    fi

    local jail=/etc/fail2ban/jail.local
    if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
        log_info "[dry-run] write jail.local and enable fail2ban"
        return
    fi
    backup_file "$jail"
    

    log_info "Writing fail2ban jail configuration"
    mkdir -p "$(dirname "$jail")" || {
        log_error "Failed to create jail.local parent directory"
        return 1
    }
    
    # Watch every port sshd listens on (a drop-in can add one, and the firewall
    # opens them all). The profile port when sshd's own view is not available.
    local ssh_port
    ssh_port=$(get_profile_setting "SSH_PORT")
    if declare -F sshd_config_ports >/dev/null; then
        local ports
        ports=$(sshd_config_ports)
        if [[ -n "$ports" ]]; then
            ssh_port=$(paste -sd, - <<<"$ports")
        fi
    fi
    
    # fail2ban does not strip trailing "# ..." comments from values: keep
    # every comment on its own line or the value (maxretry, port) is invalid
    # and fail2ban-server exits at startup.
    cat > "$jail" <<JAIL
[DEFAULT]
# More aggressive settings for paranoid mode
# Ban for 24 hours
bantime = 24h
# Look back time reduced to 5 minutes
findtime = 5m
# Less retries allowed
maxretry = 3
backend = systemd
banaction = iptables-multiport
chain = INPUT

[sshd]
enabled = true
# Every port sshd listens on
port = $ssh_port
filter = sshd
logpath = %(sshd_log)s
# Even stricter for SSH
maxretry = 2
# Longer ban time for SSH attempts
bantime = 48h
JAIL
}

enable_fail2ban_service() {
    # Check profile setting
    local fail2ban_enabled
    fail2ban_enabled=$(get_profile_setting "FAIL2BAN_ENABLED")
    
    if [[ "$fail2ban_enabled" == "no" ]]; then
        log_info "Fail2ban is disabled in current profile - skipping activation"
        return 0
    fi

    if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
        log_info "[dry-run] would enable and restart fail2ban service"
        return 0
    fi
    
    log_info "Enabling and restarting Fail2ban service"

    # Copy default configuration if it doesn't exist
    if [[ ! -f /etc/fail2ban/jail.local ]]; then
        cp /etc/fail2ban/jail.conf /etc/fail2ban/jail.local 2>/dev/null || {
            log_error "Failed to create initial jail.local configuration"
            return 1
        }
    fi

    # Enable the service and restart it so it loads jail.local
    systemctl enable fail2ban.service || {
        log_error "Failed to enable fail2ban.service"
        return 1
    }

    systemctl restart fail2ban.service || {
        log_error "Failed to restart fail2ban.service"
        systemctl status fail2ban.service
        return 1
    }

    # Verify service is running
    if ! systemctl is-active fail2ban.service >/dev/null 2>&1; then
        log_error "fail2ban service is not running after restart attempt"
        return 1
    fi

    # Test configuration. The server needs a moment after "systemctl restart"
    # to load the jails and open its socket: retry before giving up.
    local tries=0
    until fail2ban-client ping >/dev/null 2>&1; do
        tries=$((tries + 1))
        if (( tries >= 15 )); then
            log_error "fail2ban service is not responding to client ping"
            return 1
        fi
        sleep 1
    done

    log_info "Fail2ban is now active and monitoring for suspicious activities"
}




