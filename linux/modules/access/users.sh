#!/usr/bin/env bash

LOCKED_SHELL="/usr/sbin/nologin"

# Prints the value of a key in /etc/login.defs when the value is a number. A
# commented line doesn't match, because its first field is "#KEY".
login_defs_number() {
    local value

    value=$(awk -v k="$1" '$1 == k { v = $2 } END { print v }' /etc/login.defs 2>/dev/null) || value=""
    if [[ "$value" =~ ^(0|[1-9][0-9]*)$ ]]; then
        echo "$value"
    fi
}

# Prints the highest UID of a system account: UID_MIN minus 1, or SYS_UID_MAX
# when it is lower. The limit is never above 999, so a high UID_MIN can't
# bring normal users into the range.
system_uid_max() {
    local uid_min sys_max max

    uid_min=$(login_defs_number UID_MIN)
    sys_max=$(login_defs_number SYS_UID_MAX)
    max=$(( ${uid_min:-1000} - 1 ))
    if [[ -n "$sys_max" ]] && (( sys_max < max )); then
        max="$sys_max"
    fi
    if (( max > 999 )); then
        max=999
    fi
    echo "$max"
}

# True when the account has a password hash. A hash that starts with "!" or
# "*" is locked. An empty field is no password.
account_has_password() {
    local hash

    hash=$(getent shadow "$1" 2>/dev/null | cut -d: -f2) || return 1
    [[ -n "$hash" && "$hash" != '!'* && "$hash" != '*'* ]]
}

account_in_admin_group() {
    local group names

    names=$(id -nG "$1" 2>/dev/null) || return 1
    for group in $names; do
        case "$group" in
            sudo|wheel|admin) return 0 ;;
        esac
    done
    return 1
}

# Prints why an account keeps its login shell, or fails when no reason
# applies. Each reason shows that a person or a remote job logs in to the
# account. Arguments: name, UID, home, the user who started the run, then the
# AuthorizedKeysFile patterns.
account_keep_reason() {
    local name="$1" uid="$2" home="$3" invoker="$4"
    shift 4

    if [[ -n "$invoker" && "$name" == "$invoker" ]]; then
        echo "it started this run"
    elif account_in_admin_group "$name"; then
        echo "it is in the sudo, wheel, or admin group"
    elif account_has_password "$name"; then
        echo "it has a password"
    elif account_has_ssh_key "$name" "$uid" "$home" "$@"; then
        echo "it has an SSH key"
    else
        return 1
    fi
}

# Sets the login shell of each system account to nologin, unless the account
# has a reason to keep it. Admin accounts below UID_MIN exist, for example on
# virtual machines that give the first user the UID of the host user.
lock_system_accounts() {
    log_info "Securing system accounts by restricting shell access"

    local limit invoker reason record entry
    local name uid home shell
    local failures=0 changed=0 kept=0
    local -a key_files=() entries=()

    limit=$(system_uid_max)
    record="$HARDEN_BACKUP_DIR_BASE/$RUN_STAMP/login-shells"
    invoker="${SUDO_USER:-}"
    if [[ -z "$invoker" ]]; then
        # "sudo su -" drops SUDO_USER. logname fails without a login session.
        invoker=$(logname 2>/dev/null) || invoker=""
    fi
    mapfile -t key_files < <(ssh_authorized_keys_patterns)
    log_info "Checking the accounts with a UID from 1 to $limit that have a login shell"

    # Read the list first. The loop then backs up and changes /etc/passwd.
    mapfile -t entries </etc/passwd
    for entry in "${entries[@]}"; do
        IFS=: read -r name _ uid _ _ home shell <<<"$entry"

        # A NIS line such as "+::::::" has no UID.
        [[ "$uid" =~ ^(0|[1-9][0-9]*)$ ]] || continue
        if (( uid == 0 || uid > limit )); then
            continue
        fi
        case "$shell" in
            */nologin|*/false) continue ;;
        esac

        if reason=$(account_keep_reason "$name" "$uid" "$home" "$invoker" "${key_files[@]}"); then
            log_warn "Kept the login shell of $name (UID $uid), because $reason"
            kept=$((kept + 1))
            continue
        fi

        if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
            log_info "[dry-run] usermod -s $LOCKED_SHELL $name (UID $uid, shell ${shell:-none})"
            changed=$((changed + 1))
            continue
        fi

        if ! command -v usermod >/dev/null 2>&1; then
            log_error "usermod command not found, cannot restrict shell for system account: $name"
            failures=$((failures + 1))
            continue
        fi

        # Copy /etc/passwd while it still holds the original shells.
        # backup_file keeps the first copy of a run.
        backup_file /etc/passwd || return 1
        # Record the old shell before the change, so an interrupted run can
        # still be undone.
        printf '%s:%s\n' "$name" "$shell" >>"$record" || return 1

        if usermod -s "$LOCKED_SHELL" "$name"; then
            log_info "Set the login shell of $name (UID $uid) to $LOCKED_SHELL, from ${shell:-none}"
            changed=$((changed + 1))
        else
            log_error "Failed to restrict shell for system account: $name"
            failures=$((failures + 1))
        fi
    done

    if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
        log_info "[dry-run] System accounts: $changed to change, $kept kept"
    else
        log_info "System accounts: $changed changed, $kept kept"
        if (( changed > 0 )); then
            log_info "The original login shells are in $record"
        fi
    fi

    if (( failures > 0 )); then
        log_error "Failed to restrict shell access for $failures system account(s)"
        return 1
    fi
}

# The aging values in login.defs apply to accounts created afterwards. Existing
# accounts are left alone: a maximum age set on an account whose password is
# older than that expires it at once, and SSH key logins to it then fail until
# the password is changed.
secure_login_defs() {
    log_info "Setting up system-wide password and login policies"
    log_info "Configuring password expiration and warning periods"
    
    local max_days
    local min_days
    local warn_age
    
    max_days=$(get_profile_setting "PASSWORD_MAX_DAYS")
    min_days=$(get_profile_setting "PASSWORD_MIN_DAYS")
    warn_age=$(get_profile_setting "PASSWORD_WARN_AGE")
    
    log_info "Setting password maximum age to $max_days days"
    apply_line /etc/login.defs "^PASS_MAX_DAYS" "PASS_MAX_DAYS   $max_days"
    
    log_info "Setting password minimum age to $min_days days"
    apply_line /etc/login.defs "^PASS_MIN_DAYS" "PASS_MIN_DAYS   $min_days"
    
    log_info "Setting password warning period to $warn_age days"
    apply_line /etc/login.defs "^PASS_WARN_AGE" "PASS_WARN_AGE   $warn_age"
    
    log_info "Setting secure default UMASK"
    apply_line /etc/login.defs "^UMASK" "UMASK           027"
    
    log_info "Login policies have been configured"
}
