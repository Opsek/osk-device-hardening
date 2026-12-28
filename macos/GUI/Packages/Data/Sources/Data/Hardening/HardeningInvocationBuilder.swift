import Foundation
import Domain

/// Builds the `main.sh` arguments and the bash wrapper text for a hardening
/// run. Stateless and testable without touching the filesystem.
///
/// `DefaultHardeningService` builds the `ScriptInvocation` from these parts:
///   1. `.createSnapshot` → run `main.sh` directly.
///   2. `.skipSnapshot`  → run a wrapper that no-ops backup helpers and exec's `main.sh`.
public enum HardeningInvocationBuilder {
    /// Builds the script arguments without considering backup behavior.
    /// Returns the argv that should follow the executable path.
    public static func arguments(for request: HardeningRequest) -> [String] {
        // --checks runs audits in the same elevated process to avoid a second password prompt.
        var args: [String] = ["--yes", "--checks"]
        if let flag = request.profile.cliFlag {
            args.append(flag)
        }
        if request.dryRun {
            args.append("--dry-run")
        }
        return args
    }

    /// Renders a bash wrapper for snapshot-skipped runs.
    /// Neutralises backup helpers and exports OSSEC_GUI_SKIP_BACKUP=1 before exec'ing main.sh.
    public static func renderSkipBackupWrapper(
        scriptTreeRoot: URL,
        arguments: [String]
    ) -> String {
        let mainScriptPath = scriptTreeRoot.appendingPathComponent("main.sh").path
        let argsLine = arguments.map { posixQuote($0) }.joined(separator: " ")
        return """
        #!/usr/bin/env bash
        # Auto-generated wrapper.
        # Redefines backup helpers as no-ops before sourcing main.sh.
        set -euo pipefail
        export OSSEC_GUI_SKIP_BACKUP=1
        backup_file() { :; }
        user_backup_file() { :; }
        snapshot_system_state() { :; }
        generate_rollback_script() { :; }
        write_snapshot_metadata() { :; }
        export -f backup_file user_backup_file snapshot_system_state generate_rollback_script write_snapshot_metadata
        exec \(posixQuote(mainScriptPath)) \(argsLine)
        """
    }

    /// Renders a bash wrapper for a custom module selection.
    /// Sets up the environment, optionally disables backups, runs selected functions, and emits the apply sentinel.
    public static func renderCustomModulesWrapper(
        scriptTreeRoot: URL,
        request: CustomHardeningRequest
    ) -> String {
        let scriptDir = scriptTreeRoot.path
        let dryRun = request.dryRun ? "true" : "false"
        let backupEnabled = request.backup == .createSnapshot ? "true" : "false"
        let skipBackupBlock = request.backup == .skipSnapshot
            ? """
              export OSSEC_GUI_SKIP_BACKUP=1
              backup_file() { :; }
              user_backup_file() { :; }
              snapshot_system_state() { :; }
              generate_rollback_script() { :; }
              write_snapshot_metadata() { :; }
              export -f backup_file user_backup_file snapshot_system_state generate_rollback_script write_snapshot_metadata
              """
            : "# Snapshot enabled. using script's native backup_file helper."

        let wifiProfile = request.selectedFunctionIDs.contains("disable_wifi") ? "paranoid" : "recommended"
        let functionCalls = request.selectedFunctionIDs
            .map { "__opsec_run_one \(posixQuote($0))" }
            .joined(separator: "\n")

        return """
        #!/usr/bin/env bash
        # Auto-generated wrapper for custom module selection.
        # Sources helpers and selected module functions.
        set -euo pipefail
        # System directories only: /usr/local/bin is user writable on Homebrew
        # Intel Macs, and a planted binary must never run in this root context.
        export PATH=/usr/bin:/bin:/usr/sbin:/sbin
        unset BASH_ENV ENV CDPATH TMPDIR

        SCRIPT_DIR=\(posixQuote(scriptDir))
        cd "$SCRIPT_DIR"

        # Match main.sh's environment so init_environment + helpers behave.
        DRY_RUN=\(dryRun)
        FORCE_YES=true
        VERBOSE=false
        PROFILE=custom
        BACKUP_ENABLED=\(backupEnabled)

        source "$SCRIPT_DIR/utils/common.sh"
        source "$SCRIPT_DIR/utils/logging.sh"
        source "$SCRIPT_DIR/utils/backup.sh"

        \(skipBackupBlock)

        init_environment

        # Snapshot current state when backups are enabled.
        if [[ "$BACKUP_ENABLED" == true ]]; then
            snapshot_system_state "$PROFILE"
        fi

        # Count failures for the apply sentinel.
        apply_failures=0

        # CIS/Opsek check runners (mirrors main.sh).
        run_cis_checks() {
            info "=== Running CIS Compliance Checks ==="
            local total_issues=0
            cis_check_filevault || total_issues=$((total_issues+1))
            cis_check_firewall || total_issues=$((total_issues+1))
            cis_check_gatekeeper || total_issues=$((total_issues+1))
            cis_check_software_updates || total_issues=$((total_issues+1))
            cis_check_admin_required || total_issues=$((total_issues+1))
            cis_check_file_extensions || total_issues=$((total_issues+1))
            local fw_issues=0
            cis_check_firewall_hardening || fw_issues=$?
            total_issues=$((total_issues + fw_issues))
            local lock_issues=0
            cis_check_lockscreen || lock_issues=$?
            total_issues=$((total_issues + lock_issues))
            local remote_issues=0
            cis_check_remote_services || remote_issues=$?
            total_issues=$((total_issues + remote_issues))
            local user_issues=0
            cis_check_user_settings || user_issues=$?
            total_issues=$((total_issues + user_issues))
            if [[ $total_issues -eq 0 ]]; then
                info "No CIS compliance issues detected"
            else
                info "$total_issues CIS compliance issues found"
            fi
            return $total_issues
        }

        run_opsek_checks() {
            info "=== Running Opsek Compliance Checks ==="
            local total_issues=0
            if function_exists "opsek_check_bluetooth"; then
                opsek_check_bluetooth || total_issues=$((total_issues+1))
            fi
            if function_exists "opsek_check_wifi"; then
                PROFILE=\(wifiProfile) opsek_check_wifi || total_issues=$((total_issues+1))
            fi
            if function_exists "opsek_check_keyboard_security"; then
                opsek_check_keyboard_security || total_issues=$((total_issues + $?))
            fi
            if function_exists "opsek_check_airdrop_handoff"; then
                local airdrop_issues=0
                opsek_check_airdrop_handoff || airdrop_issues=$?
                total_issues=$((total_issues + airdrop_issues))
            fi
            if [[ $total_issues -eq 0 ]]; then
                info "No Opsek compliance issues detected"
            else
                info "$total_issues Opsek compliance issues found"
            fi
            return $total_issues
        }

        __opsec_run_one() {
            local func="$1" outcome=FAILED
            # Bash dynamic scope lets check-only modules request manual action.
            local OPSEK_MANUAL_REQUIRED=false
            if function_exists "$func"; then
                info "Executing: $func"
                if "$func"; then
                    if [[ "$OPSEK_MANUAL_REQUIRED" == true ]]; then
                        outcome=MANUAL
                    else
                        outcome=OK
                        success "$func completed"
                    fi
                else
                    warn "$func failed"
                fi
            else
                warn "Function not found: $func"
            fi
            if [[ "$outcome" == FAILED ]]; then
                apply_failures=$((apply_failures + 1))
            fi
            echo "OPSEK_MODULE $func $outcome"
        }

        info "=== Applying custom module selection ==="
        \(functionCalls)
        info "=== Custom selection complete ==="

        # Re-run compliance checks after apply (matches main.sh --checks).
        if [[ "$DRY_RUN" == false ]]; then
            echo "OPSEK_CHECKS_BEGIN"
            run_cis_checks || true
            echo
            run_opsek_checks || true
            echo "OPSEK_CHECKS_END"
        fi

        # Generate rollback artifacts when backup is enabled and not dry-run.
        if [[ "$BACKUP_ENABLED" == true && "$DRY_RUN" == false ]]; then
            generate_rollback_script "$CURRENT_BACKUP" "$TIMESTAMP"
            write_snapshot_metadata "$CURRENT_BACKUP" "$TIMESTAMP"
            success "Snapshot stored in: $CURRENT_BACKUP"
            echo "OPSEK_SNAPSHOT $CURRENT_BACKUP"
        fi

        # Only confirm the run after checks and any rollback artifacts are complete.
        if [[ "$apply_failures" -eq 0 ]]; then
            echo "OPSEK_APPLY_OK"
        else
            echo "OPSEK_APPLY_FAILED failures=$apply_failures"
        fi
        """
    }

    /// POSIX single-quote wrapping. Matches `OsascriptEscaper.posixQuote`.
    static func posixQuote(_ raw: String) -> String {
        if raw.isEmpty { return "''" }
        if raw.allSatisfy({ $0.isLetter || $0.isNumber || "_-./".contains($0) }) {
            return raw
        }
        return "'" + raw.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
