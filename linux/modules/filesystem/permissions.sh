#!/usr/bin/env bash

# /etc/shadow and /etc/gshadow hold the password hashes. Where a shadow group
# exists (Debian, Ubuntu), they belong to root:shadow 0640: unix_chkpwd is
# setgid shadow and reads /etc/shadow through that group when a process that
# is not root checks its user's password, as a screen locker does. Elsewhere
# (Fedora, RHEL) they are root:root 0000 and unix_chkpwd is setuid root.
# The mode is only ever tightened: bits outside the target are removed, and a
# file that is already stricter keeps its mode.
secure_shadow_file() {
    local path="$1" group mode current
    if [[ ! -e "$path" ]]; then
        log_info "Skipping $path: not present on this system"
        return 0
    fi
    if getent group shadow >/dev/null; then
        group=shadow
        mode=0640
    else
        group=root
        mode=0000
    fi
    current=$(stat -c %a "$path")
    mode=$(printf '%04o' $(( 8#$current & 8#$mode )))
    ensure_owner_perm "$path" root "$group" "$mode"
}

secure_authentication_files() {
    log_info "Securing authentication files with appropriate permissions"
    log_info "Setting restrictive access rights on password and group files"
    # Secure password and group files
    ensure_owner_perm /etc/passwd root root 0644
    ensure_owner_perm /etc/group root root 0644
    secure_shadow_file /etc/shadow
    secure_shadow_file /etc/gshadow
}

secure_sudo_configuration() {
    log_info "Securing sudo configuration file permissions"
    log_info "Ensuring sudo configuration is only readable by root"
    ensure_owner_perm /etc/sudoers root root 0440
}

# Not every paranoid target exists on every system (no /var/crash on
# Debian, no /boot or /etc/cron.* in minimal and container images). A
# missing path has nothing to restrict: log it and move on instead of
# letting ensure_owner_perm fail and stop the run under set -e.
secure_path_if_present() {
    local path="$1"; shift
    if [[ ! -e "$path" ]]; then
        log_info "Skipping $path: not present on this system"
        return 0
    fi
    ensure_owner_perm "$path" "$@"
}

secure_critical_directories() {
    log_info "Applying secure permissions to critical system directories"
    # Base directories security
    log_info "Setting base security permissions for root and log directories"
    ensure_owner_perm /root root root 0700
    ensure_owner_perm /var/log root root 0755

    # Additional paranoid mode restrictions
    local profile_name
    profile_name=$(get_profile_setting "PROFILE_NAME")
    if [[ "$profile_name" == "paranoid" ]]; then
        log_info "Applying paranoid-level directory restrictions"
        log_info "Setting strict permissions on system binaries and configuration directories"
        # Restrict access to system binaries
        secure_path_if_present /usr/local/bin root root 0755
        secure_path_if_present /usr/local/sbin root root 0755
        
        # Secure boot files
        secure_path_if_present /boot root root 0700
        
        # Restrict access to core dumps
        secure_path_if_present /var/crash root root 0700
        
        # Secure kernel module directory
        secure_path_if_present /lib/modules root root 0700
        
        # Restrict access to cron
        secure_path_if_present /etc/cron.d root root 0700
        secure_path_if_present /etc/cron.daily root root 0700
        secure_path_if_present /etc/cron.hourly root root 0700
        secure_path_if_present /etc/cron.weekly root root 0700
        secure_path_if_present /etc/cron.monthly root root 0700
    fi
}




