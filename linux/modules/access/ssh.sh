#!/usr/bin/env bash

is_ssh_installed() {
    if command -v sshd >/dev/null 2>&1; then
        return 0
    fi
    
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

selinux_enabled() {
    if command -v selinuxenabled >/dev/null 2>&1; then
        selinuxenabled
    else
        [[ -r /sys/fs/selinux/enforce ]]
    fi
}

# With SELinux enabled, sshd may only bind ports labeled ssh_port_t
# (only 22 by default): label a non default port before sshd reloads.
label_ssh_port_selinux() {
    local port="$1"
    local pkg="policycoreutils-python-utils"

    if [[ "$port" == "22" ]]; then
        return 0
    fi
    if ! selinux_enabled; then
        log_info "SELinux not enabled - no port label needed for SSH port $port"
        return 0
    fi

    log_info "SELinux enabled - labeling TCP port $port as ssh_port_t"
    if ! command -v semanage >/dev/null 2>&1; then
        case "$PLATFORM_FAMILY" in
            rhel)
                # RHEL 7 and CentOS 7 ship semanage in policycoreutils-python
                if [[ "${PLATFORM_VERSION%%.*}" == "7" ]]; then
                    pkg="policycoreutils-python"
                fi
                ;;
            debian|fedora)
                ;;
            *)
                log_warn "Unknown family $PLATFORM_FAMILY; cannot install semanage"
                ;;
        esac
        pkg_install "$pkg" || {
            log_error "Failed to install $pkg (needed for semanage)"
            return 1
        }
    fi

    if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
        log_info "[dry-run] semanage port -a -t ssh_port_t -p tcp $port (or -m if already defined)"
        return 0
    fi

    # -a fails when the port already has a label: modify it instead
    if ! semanage port -a -t ssh_port_t -p tcp "$port" 2>/dev/null &&
       ! semanage port -m -t ssh_port_t -p tcp "$port"; then
        log_error "Failed to label TCP port $port as ssh_port_t; sshd cannot bind it"
        return 1
    fi
    log_info "TCP port $port labeled ssh_port_t"
}

# True when an account other than root can log in with an SSH key: one of
# its AuthorizedKeysFile files holds a line that is not blank or a comment.
# Root does not count, because every profile sets PermitRootLogin no. An
# AuthorizedKeysCommand or TrustedUserCAKeys setting also counts, because
# the keys then come from a source that this check cannot read.
ssh_key_login_available() {
    local settings value user uid home shell f path
    local -a key_files=()

    settings=$(sshd -T 2>/dev/null) || settings=""
    for value in authorizedkeyscommand trustedusercakeys; do
        value=$(awk -v k="$value" '$1 == k { print $2; exit }' <<<"$settings")
        if [[ -n "$value" && "$value" != "none" ]]; then
            return 0
        fi
    done
    read -r -a key_files <<<"$(awk '$1 == "authorizedkeysfile" { $1 = ""; print; exit }' <<<"$settings")"
    if [[ ${#key_files[@]} -eq 0 ]]; then
        key_files=(.ssh/authorized_keys .ssh/authorized_keys2)
    fi

    while IFS=: read -r user _ uid _ _ home shell; do
        [[ "$uid" == "0" ]] && continue
        case "$shell" in
            ""|*/nologin|*/false) continue ;;
        esac
        for f in "${key_files[@]}"; do
            [[ "$f" == "none" ]] && continue
            path="${f//%h/$home}"
            path="${path//%u/$user}"
            path="${path//%U/$uid}"
            [[ "$path" == /* ]] || path="$home/$path"
            if [[ -f "$path" ]] && grep -Eq '^[[:space:]]*[^#[:space:]]' "$path"; then
                return 0
            fi
        done
    done < <(getent passwd)
    return 1
}

configure_ssh_security() {
    if ! is_ssh_installed; then
        log_info "SSH server not detected - skipping SSH hardening"
        return 0
    fi
    
    log_info "SSH server detected - proceeding with security hardening"
    log_info "Configuring SSH security settings for enhanced protection"
    log_info "Setting up SSH protocol and authentication restrictions"
    
    local ssh_port
    local permit_root_login
    local password_auth
    
    ssh_port=$(get_profile_setting "SSH_PORT")
    permit_root_login=$(get_profile_setting "SSH_PERMIT_ROOT_LOGIN")
    password_auth=$(get_profile_setting "SSH_PASSWORD_AUTH")
    
    ensure_sshd_conf Protocol 2
    # Label first: if labeling fails the run stops before sshd_config names a
    # port that SELinux would not let sshd bind.
    label_ssh_port_selinux "$ssh_port"
    ensure_sshd_conf Port "$ssh_port"
    ensure_sshd_conf PermitRootLogin "$permit_root_login"
    # Without a key, turning password login off locks every user out of
    # SSH. Leave the setting as it is, and never write yes: a host that
    # already has password login off keeps it off.
    if [[ "$password_auth" == "no" ]] && ! ssh_key_login_available; then
        log_warn "No account other than root has an SSH key: PasswordAuthentication is left unchanged"
        log_warn "Add a key to ~/.ssh/authorized_keys of a normal user, test it, and run the script again to turn password login off"
    else
        ensure_sshd_conf PasswordAuthentication "$password_auth"
    fi
    ensure_sshd_conf PubkeyAuthentication yes
    ensure_sshd_conf PermitEmptyPasswords no
    
    ensure_sshd_conf ChallengeResponseAuthentication no
    ensure_sshd_conf UsePAM yes
    ensure_sshd_conf MaxAuthTries 3
    ensure_sshd_conf MaxSessions 5
    ensure_sshd_conf LoginGraceTime 30
    
    ensure_sshd_conf X11Forwarding no
    ensure_sshd_conf AllowTcpForwarding no
    ensure_sshd_conf AllowAgentForwarding no
    ensure_sshd_conf ClientAliveInterval 300
    ensure_sshd_conf ClientAliveCountMax 2
}

# Print every Port sshd is configured with, one per line (a drop-in can add
# one). sshd -T resolves Include drop-ins. When sshd -T cannot run, read
# sshd_config instead. Print 22 when no Port is set.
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

# Print the addresses sshd would listen on when none of them can be bound on
# this host: sshd -t accepts that, a reload then exits with "Cannot bind any
# address", and a FreeBind socket "listens" where nothing can reach it.
# Wildcards, loopback and the host's own addresses can be bound. Prints
# nothing when at least one can, as sshd then still serves on it.
sshd_unbindable_listen_addresses() {
    local entry addr host_addrs unbindable=""
    host_addrs=$(ip -o addr show 2>/dev/null | awk '{ sub(/\/.*/, "", $4); print $4 }')
    # Read line by line: "[addr]:port" in an unquoted list would be a glob
    while read -r entry; do
        addr="${entry%:*}"
        addr="${addr#[}"
        addr="${addr%]}"
        addr="${addr%%\%*}"
        case "$addr" in
            0.0.0.0|::|127.*) return 0 ;;
        esac
        if grep -qxF -- "$addr" <<<"$host_addrs"; then
            return 0
        fi
        unbindable+="${unbindable:+ }$entry"
    done < <(sshd -T "$@" 2>/dev/null | awk '$1 == "listenaddress" { print $2 }')
    echo "$unbindable"
}

# Check the config sshd is about to load before touching the running daemon.
# On failure, put the previous sshd_config back so the next start or reboot
# does not pick up the rejected file.
validate_sshd_config() {
    local output unbindable keydir="" valid=false
    local backup="$HARDEN_BACKUP_DIR_BASE/$RUN_STAMP/etc/ssh/sshd_config"
    local -a keyarg=()

    # Debian's sshd -t needs its privilege separation directory, which only the
    # service creates, and a socket activated host may never have started it.
    if [[ "$PLATFORM_FAMILY" == "debian" && ! -d /run/sshd ]]; then
        install -d -m 0755 /run/sshd
    fi

    # An sshd that never started has no host keys yet (its first start makes
    # them), and sshd -t stops on that before judging the config: check the
    # config with a throwaway key instead
    if ! compgen -G '/etc/ssh/ssh_host_*_key' >/dev/null; then
        keydir=$(mktemp -d)
        ssh-keygen -q -t ecdsa -N '' -f "$keydir/key"
        keyarg=(-h "$keydir/key")
    fi

    if output=$(sshd -t ${keyarg[@]+"${keyarg[@]}"} 2>&1); then
        unbindable=$(sshd_unbindable_listen_addresses ${keyarg[@]+"${keyarg[@]}"})
        if [[ -z "$unbindable" ]]; then
            valid=true
        else
            output="sshd could not listen on any of its addresses ($unbindable): none is an address of this host"
        fi
    fi
    if [[ -n "$keydir" ]]; then
        rm -f "$keydir/key" "$keydir/key.pub"
        rmdir "$keydir"
    fi
    if [[ "$valid" == true ]]; then
        return 0
    fi

    log_error "sshd_config cannot be applied, sshd was not reloaded or restarted: $output"
    if [[ -f "$backup" ]] && cp -a "$backup" /etc/ssh/sshd_config; then
        log_error "Restored the previous sshd_config from $backup"
    fi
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
        log_info "[dry-run] sshd -t && systemctl daemon-reload && systemctl restart $ssh_socket"
        return 0
    fi

    validate_sshd_config || return 1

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

    if systemctl is-active --quiet "$ssh_service" || [[ -n "$ssh_socket" ]]; then
        was_running=true
    fi

    if [[ "$was_running" != true ]]; then
        # Not started now, but an enabled sshd starts at the next boot: check
        # the config it would load, so a rejected value cannot surface after
        # a reboot. A disabled sshd starts only if someone enables it later:
        # put back a config it would reject, warn, and carry on.
        if [[ "${HARDEN_DRY_RUN:-false}" != "true" ]]; then
            if ssh_is_enabled; then
                validate_sshd_config || return 1
            elif ! validate_sshd_config; then
                log_warn "sshd is disabled, so the run continues without the SSH settings"
            fi
        fi
        log_info "SSH service is not running, will not start it (attack surface preserved)"
        return 0
    fi

    log_info "SSH service is running, applying configuration safely"

    if [[ -n "$ssh_socket" ]]; then
        restart_ssh_socket "$ssh_socket"
        return
    fi

    if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
        log_info "[dry-run] sshd -t && (systemctl reload $ssh_service || systemctl restart $ssh_service)"
        return 0
    fi

    validate_sshd_config || return 1

    if ! systemctl reload "$ssh_service" && ! systemctl restart "$ssh_service"; then
        log_error "Failed to reload or restart $ssh_service"
        return 1
    fi

    # A reload returns before sshd has re-read its config, and an sshd that
    # cannot bind its address exits right after. Wait, then require a listener.
    sleep 1
    if ! systemctl is-active --quiet "$ssh_service" || ! wait_for_ssh_listener "$(sshd_config_port)"; then
        log_error "$ssh_service is not running or not listening after applying the configuration"
        return 1
    fi

    log_info "SSH configuration applied without changing exposure"
}




