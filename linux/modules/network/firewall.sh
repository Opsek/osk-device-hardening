#!/usr/bin/env bash


# firewall_ssh_ports: print the ports the firewall must keep open for SSH, space
# separated, empty when SSH neither runs nor starts at boot. An enabled but stopped SSH
# keeps its rules, or the next boot would start it behind a deny-incoming firewall.
# A real run reads sshd's configuration (already rewritten by the SSH module), every port
# it listens on; a dry-run left it untouched, so it reports the profile port the real
# run would write.
firewall_ssh_ports() {
    if ! ssh_is_present && ! ssh_is_enabled; then
        return 0
    fi
    if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
        get_profile_setting "SSH_PORT"
    else
        local ports
        ports=$(sshd_config_ports)
        echo ${ports}
    fi
}

# ssh_not_listening: true when SSH runs but nothing listens on one of the ports its allow
# rules point to. An enabled but stopped SSH has no listener to check until it starts.
ssh_not_listening() {
    local port
    ssh_is_present || return 1
    for port in "$@"; do
        if ! wait_for_ssh_listener "$port"; then
            return 0
        fi
    done
    return 1
}

# detect_active_services: detect running web services along with their listening ports
# returns a list of services in the format "name:port"
detect_active_services() {
    local services=()

    # Check for HTTP/HTTPS (Apache or Nginx)
    local web_services=("apache2" "httpd" "nginx")
    for svc in "${web_services[@]}"; do
        if systemctl is-active "$svc" >/dev/null 2>&1; then
            # Detect actual listening TCP ports for this service
            local ports=($(ss -tlnp | grep -E "$svc" | awk '{gsub(/.*:/,"",$4); print $4}' | sort -u))
            
            if [[ ${#ports[@]} -eq 0 ]]; then
                log_warn "$svc is active but no listening TCP ports detected, skipping"
                continue
            fi

            # Ask user for explicit consent for each port
            for p in "${ports[@]}"; do
                read -r -p "Allow incoming TCP traffic on port $p for $svc? [y/N]: " consent
                if [[ "$consent" =~ ^[Yy]$ ]]; then
                    services+=("$svc:$p")
                    log_info "User approved $svc on port $p"
                else
                    log_info "User declined $svc on port $p"
                fi
            done
        fi
    done

    echo "${services[*]}"
}


configure_ufw_firewall() {
    log_info "Setting up UFW for network security"
    
    # Install UFW if not present
    if ! command -v ufw >/dev/null 2>&1; then
        if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
            log_info "[dry-run] Would install UFW"
            return
        fi
        pkg_install ufw || {
            log_error "Failed to install UFW"
            return 1
        }
    fi

    # Resolve SSH before touching the current rules, so an abort leaves them in place
    local ssh_ports port
    ssh_ports=$(firewall_ssh_ports)

    if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
        log_info "[dry-run] Would configure UFW (SSH allowed on port: ${ssh_ports:-none, SSH neither running nor enabled})"
        return
    fi

    # Never deny incoming while SSH is up but not listening where the allow rules point
    # shellcheck disable=SC2086 # one port per word
    if ssh_not_listening $ssh_ports; then
        log_error "SSH is running but nothing listens on configured port(s) $ssh_ports, not enabling UFW"
        return 1
    fi

    log_info "Resetting firewall to default state"
    ufw --force reset

    log_info "Setting default deny policies"
    ufw default deny incoming
    ufw default allow outgoing

    if [[ -n "$ssh_ports" ]]; then
        for port in $ssh_ports; do
            ufw allow "$port/tcp" comment 'SSH access'
        done
    else
        log_info "SSH is neither running nor enabled, no inbound SSH rule added"
    fi

    # Get active services that need firewall rules
    local active_services
    active_services=$(detect_active_services)

    # Configure rules based on active services
    for service in $active_services; do
        local name="${service%%:*}"
        local port="${service#*:}"

        case "$name" in
            apache2|httpd|nginx)
                ufw allow "$port/tcp" comment "$name access"
                ;;
        esac
    done

    # Apply paranoid mode restrictions if enabled
    local profile_name
    profile_name=$(get_profile_setting "PROFILE_NAME")
    if [[ "$profile_name" == "paranoid" ]]; then
        log_info "Applying paranoid mode restrictions"

        if [[ -n "$ssh_ports" ]]; then
            # Block the default SSH port unless sshd is configured to listen on it
            if [[ " $ssh_ports " != *" 22 "* ]]; then
                ufw deny 22/tcp comment 'Block default SSH'
            fi

            # Allow and rate-limit the ports sshd listens on
            for port in $ssh_ports; do
                ufw allow "$port/tcp" comment 'Allow hardened SSH port'
                ufw limit "$port/tcp" comment 'Rate limit hardened SSH'
            done
        fi

        ufw logging high
    else
        ufw logging low
    fi

    log_info "Enabling UFW firewall"
    ufw --force enable

    # Verify UFW is active and configured
    if ! ufw status | grep -q "^Status: active"; then
        log_error "UFW failed to enable properly"
        return 1
    fi

    log_info "UFW configuration completed successfully"
}


configure_firewalld() {
    log_info "Setting up FirewallD for network protection"
    pkg_install firewalld || true

    # Resolve SSH before starting FirewallD, so an abort leaves the host reachable
    local ssh_ports port
    ssh_ports=$(firewall_ssh_ports)

    # shellcheck disable=SC2086 # one port per word
    if [[ "${HARDEN_DRY_RUN:-false}" != "true" ]] && ssh_not_listening $ssh_ports; then
        log_error "SSH is running but nothing listens on configured port(s) $ssh_ports, not configuring FirewallD"
        return 1
    fi

    log_info "Enabling and starting FirewallD service"
    service_enable_start firewalld

    if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
        log_info "[dry-run] Would configure FirewallD (SSH allowed on port: ${ssh_ports:-none, SSH neither running nor enabled})"
        return
    fi

    log_info "Setting default zone to public"
    firewall-cmd --set-default-zone=public || true

    if [[ -n "$ssh_ports" ]]; then
        log_info "SSH is running or enabled, keeping it reachable"

        for port in $ssh_ports; do
            if [[ "$port" != "22" ]]; then
                log_info "Allowing SSH on hardened port $port"
                firewall-cmd --permanent --add-port="$port/tcp" || true
            else
                log_info "Allowing standard SSH service"
                firewall-cmd --permanent --add-service=ssh || true
            fi
        done
    else
        log_warn "SSH is neither running nor enabled, not opening inbound SSH ports"
    fi

    firewall-cmd --reload || log_warn "Firewall reload failed"
    
    log_info "FirewallD configuration completed"
}


