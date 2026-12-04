#!/usr/bin/env bash

install_sudo() {
    pkg_install sudo || true
}

configure_sudo_defaults() {
    local tmp_file="/etc/sudoers.d/.hardening.tmp"
    local final_file="/etc/sudoers.d/99-hardening"

    log_info "Configuring sudo using drop-in file"

    if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
        log_info "[dry-run] would write $final_file (0440, checked with visudo: logfile=/var/log/sudo.log, passwd_tries=3, requiretty, use_pty) and set /var/log/sudo.log to root:root 0600"
        return 0
    fi

    mkdir -p /etc/sudoers.d
    chmod 0750 /etc/sudoers.d

    cat > "$tmp_file" << 'EOF'
Defaults logfile=/var/log/sudo.log
Defaults passwd_tries=3
Defaults requiretty
Defaults use_pty
EOF

    chmod 0440 "$tmp_file"

    if ! visudo -cf "$tmp_file"; then
        log_error "Sudo configuration validation failed — aborting changes"
        rm -f "$tmp_file"
        return 1
    fi

    mv "$tmp_file" "$final_file"
    log_info "Sudo hardening rules safely installed at $final_file"

    # sudo creates its logfile only on first use: create it now so the
    # ownership and mode below apply to an existing file.
    if [[ ! -e /var/log/sudo.log ]]; then
        if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
            log_info "[dry-run] create /var/log/sudo.log (root:root 0600)"
        else
            install -m 0600 -o root -g root /dev/null /var/log/sudo.log
        fi
    fi
    ensure_owner_perm /var/log/sudo.log root root 0600
}



