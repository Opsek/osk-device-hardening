#!/usr/bin/env bash

secure_temp_directories() {
    local targets=(/tmp /var/tmp)
    local options="nodev,nosuid,noexec"
    local fstab_changed=false

    for t in "${targets[@]}"; do
        log_info "Securing $t"

        if ! grep -Eq "^[^#].*\s+$t\s+" /etc/fstab; then
            log_warn "$t not found in /etc/fstab — skipping persistence"
            continue
        fi

        backup_file /etc/fstab

        if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
            log_info "[dry-run] would update /etc/fstab for $t"
        else
            # Keep the existing options in their order and append the missing
            # ones. mount reads options left to right and the last one wins,
            # so drop exec, suid and dev, which would cancel the new ones.
            local tmp
            tmp=$(mktemp /etc/fstab.XXXXXX)
            if ! awk -v target="$t" -v opts="$options" '
                $1 !~ /^#/ && $2 == target {
                    split("", have)
                    out = ""
                    n = split($4, cur, ",")
                    for (i = 1; i <= n; i++) {
                        o = cur[i]
                        if (o == "exec" || o == "suid" || o == "dev" || o in have) continue
                        have[o] = 1
                        out = out (out == "" ? "" : ",") o
                    }
                    n = split(opts, add, ",")
                    for (i = 1; i <= n; i++) {
                        if (add[i] in have) continue
                        have[add[i]] = 1
                        out = out (out == "" ? "" : ",") add[i]
                    }
                    if (out != $4) $4 = out
                }
                { print }
            ' /etc/fstab > "$tmp"; then
                rm -f "$tmp"
                log_error "Could not update /etc/fstab for $t - skipping"
                continue
            fi
            # Write through the existing file: keeps its owner, mode and SELinux label
            cat "$tmp" > /etc/fstab
            rm -f "$tmp"
            fstab_changed=true
        fi

        if [[ "${HARDEN_DRY_RUN:-false}" == "true" ]]; then
            log_info "[dry-run] mount -o remount,$options $t"
        else
            mount -o remount,"$options" "$t" || log_warn "Remount failed for $t"
        fi
    done

    # systemd builds mount units from /etc/fstab. Reload them so a later
    # remount by systemd uses the new options.
    if [[ "$fstab_changed" == "true" && -d /run/systemd/system ]]; then
        systemctl daemon-reload || log_warn "systemctl daemon-reload failed"
    fi
}

check_partition_entries() {
    for t in /home /var /var/tmp /tmp; do
        if grep -Eqs "\s$t\s" /etc/fstab; then
            :
        else
            log_warn "No fstab entry for $t; consider configuring separate partition with secure options"
        fi
    done
}




