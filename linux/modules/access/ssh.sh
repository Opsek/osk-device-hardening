#!/usr/bin/env bash

# Check if SSH server is installed
is_ssh_installed() {
    # Check for sshd binary
    if command -v sshd >/dev/null 2>&1; then
        return 0
    fi
    
    # Check for common SSH server packages based on distribution
    case "$PLATFORM_FAMILY" in
        debian)
            # dpkg -l also lists removed and purged packages ("rc", "un")
            [[ "$(dpkg-query -W -f='${Status}' openssh-server 2>/dev/null)" == "install ok installed" ]]
            return
            ;;
        rhel|fedora)
            rpm -q openssh-server >/dev/null 2>&1
            return $?
            ;;
        *)
            return 1
            ;;
    esac
}

configure_ssh_security() {
    # First check if SSH is installed
    if ! is_ssh_installed; then
        log_info "SSH server not detected - skipping SSH hardening"
        return 0
    fi
    
    log_info "SSH server detected - proceeding with security hardening"
    log_info "Configuring SSH security settings for enhanced protection"
    log_info "Setting up SSH protocol and authentication restrictions"
    
    # Get SSH configuration from profile
    local ssh_port
    local permit_root_login
    local password_auth
    
    ssh_port=$(get_profile_setting "SSH_PORT")
    permit_root_login=$(get_profile_setting "SSH_PERMIT_ROOT_LOGIN")
    password_auth=$(get_profile_setting "SSH_PASSWORD_AUTH")
    
    # Basic SSH protocol and authentication settings from profile
    ensure_sshd_conf Protocol 2
    ensure_sshd_conf Port "$ssh_port"
    ensure_sshd_conf PermitRootLogin "$permit_root_login"
    ensure_sshd_conf PasswordAuthentication "$password_auth"
    ensure_sshd_conf PubkeyAuthentication yes
    ensure_sshd_conf PermitEmptyPasswords no
    
    # Authentication and session settings
    ensure_sshd_conf ChallengeResponseAuthentication no
    ensure_sshd_conf UsePAM yes
    ensure_sshd_conf MaxAuthTries 3
    ensure_sshd_conf MaxSessions 5
    ensure_sshd_conf LoginGraceTime 30
    
    # Connection and forwarding settings
    ensure_sshd_conf X11Forwarding no
    ensure_sshd_conf AllowTcpForwarding no
    ensure_sshd_conf AllowAgentForwarding no
    ensure_sshd_conf ClientAliveInterval 300
    ensure_sshd_conf ClientAliveCountMax 2
}

# Print every Port sshd is configured with, one per line (a drop-in can add
# one). sshd -T resolves Include drop-ins; reading sshd_config is the fallback
# when sshd -T cannot run.
sshd_config_ports() {
    local ports=""
    ports=$(sshd -T 2>/dev/null | awk '$1 == "port" && !seen[$2]++ { print $2 }') || true
    if [[ -z "$ports" && -f /etc/ssh/sshd_config ]]; then
        ports=$(awk 'tolower($1) == "port" && !seen[$2]++ { print $2 }' /etc/ssh/sshd_config)
    fi
    echo "${ports:-22}"
}

# Print the first Port sshd is configured with
sshd_config_port() {
    local ports
    ports=$(sshd_config_ports)
    echo "${ports%%$'\n'*}"
}

# True when a TCP listener is bound to the port. Under socket activation the
# listener belongs to systemd, not sshd, so match the port and not the process.
ssh_listening_on() {
    ss -ltn | awk -v p=":$1" '$4 ~ p"$" { found = 1 } END { exit !found }'
}

# Give a restarted sshd a few seconds to bind before declaring it missing
wait_for_ssh_listener() {
    local port="$1"
    for _ in 1 2 3 4 5; do
        if ssh_listening_on "$port"; then
            return 0
        fi
        sleep 1
    done
    return 1
}

# True when sshd can accept connections. Ubuntu 22.10+ activates SSH through
# ssh.socket, so the service unit reads inactive until the first login.
ssh_is_present() {
    local unit
    is_ssh_installed || return 1
    for unit in ssh.socket sshd.socket ssh.service sshd.service; do
        if systemctl is-active --quiet "$unit" 2>/dev/null; then
            return 0
        fi
    done
    ssh_listening_on "$(sshd_config_port)"
}

# True when an SSH service or socket starts at boot, even if it is stopped now.
# Exact match: "static", "alias" and "indirect" units are not started on their own.
ssh_is_enabled() {
    local unit
    is_ssh_installed || return 1
    for unit in ssh.socket sshd.socket ssh.service sshd.service; do
        if [[ "$(systemctl is-enabled "$unit" 2>/dev/null)" == "enabled" ]]; then
            return 0
        fi
    done
    return 1
}

# Under socket activation the listener follows sshd_config only after the
# generator reruns (daemon-reload) and the socket restarts. A service reload
# keeps the old port.
restart_ssh_socket() {
    local ssh_socket="$1"
    local ssh_port
    ssh_port=$(sshd_config_port)

    if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
        log_info "[dry-run] systemctl daemon-reload && systemctl restart $ssh_socket"
        return 0
    fi

    if ! systemctl daemon-reload || ! systemctl restart "$ssh_socket"; then
        log_error "Failed to restart $ssh_socket, SSH may not be listening"
        return 1
    fi

    if ! wait_for_ssh_listener "$ssh_port"; then
        log_error "$ssh_socket is not listening on configured port $ssh_port"
        return 1
    fi

    log_info "SSH socket listening on port $ssh_port"
}

restart_ssh_service() {
    log_info "Checking SSH service state before applying configuration"

    local ssh_service=""
    local ssh_socket=""
    local was_running=false
    local unit

    # Detect service name
    if systemctl list-unit-files | grep '^sshd\.service'; then
        ssh_service="sshd"
    elif systemctl list-unit-files | grep '^ssh\.service'; then
        ssh_service="ssh"
    else
        log_info "SSH service not installed, skipping"
        return 0
    fi

    # Detect socket activation (Ubuntu 22.10+), where the service can read inactive while SSH is up
    for unit in ssh.socket sshd.socket; do
        if systemctl is-active --quiet "$unit"; then
            ssh_socket="$unit"
            break
        fi
    done

    # Check if it is currently active, directly or through its socket
    if systemctl is-active --quiet "$ssh_service" || [[ -n "$ssh_socket" ]]; then
        was_running=true
    fi

    if [[ "$was_running" != true ]]; then
        log_info "SSH service is not running, will not start it (attack surface preserved)"
        return 0
    fi

    log_info "SSH service is running, applying configuration safely"

    if [[ -n "$ssh_socket" ]]; then
        restart_ssh_socket "$ssh_socket"
        return
    fi

    if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
        log_info "[dry-run] systemctl reload $ssh_service || systemctl restart $ssh_service"
    else
        systemctl reload "$ssh_service" 2>/dev/null || systemctl restart "$ssh_service" 2>/dev/null || true
    fi

    log_info "SSH configuration applied without changing exposure"
}




