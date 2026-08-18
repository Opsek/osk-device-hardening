#!/usr/bin/env bash

# ==============================================================================
# macOS Security Hardening Script - OPSEK (Modular Version)
# ==============================================================================
# Version: 0.1.0
# Compatible with: macOS 13+ (Ventura, Sonoma, Sequoia)
# 
# FEATURES:
#   - CIS Benchmark compliance
#   - NIST 800-53 controls
#   - OPSEK project recommendations
#   - Multi-profile hardening (recommended paranoid)
#   - Automated backup and rollback capabilities
#   - Comprehensive logging and audit trail
#   - Modular architecture for collaborative development
# ==============================================================================


set -euo pipefail
IFS=$'\n\t'

# ==============================================================================
# GLOBAL VARIABLES AND CONSTANTS
# ==============================================================================

readonly SCRIPT_VERSION="0.1.0"
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Configuration
PROFILE="recommended"
DRY_RUN=false
FORCE_YES=false
VERBOSE=false
ENABLE_CHECKS=false
CHECKS_ONLY=false
SNAPSHOT_ONLY=false
GENERATE_MDM=false
MDM_PROFILE="recommended"
MDM_OUTPUT_DIR="$SCRIPT_DIR/mdm_profiles"

# ==============================================================================
# INITIALIZATION
# ==============================================================================

# Load utilities
source "$SCRIPT_DIR/utils/common.sh"
source "$SCRIPT_DIR/utils/logging.sh"
source "$SCRIPT_DIR/utils/backup.sh"
source "$SCRIPT_DIR/modules/mdm/profile_generator.sh"



# ==============================================================================
# COMPLIANCE CHECKING FUNCTIONS
# ==============================================================================

# Run CIS compliance checks
run_cis_checks() {
    info "=== Running CIS Compliance Checks ==="
    
    local total_issues=0
    
    # CIS compliance checks
    cis_check_filevault || total_issues=$((total_issues+1))
    cis_check_firewall || total_issues=$((total_issues+1))
    cis_check_gatekeeper || total_issues=$((total_issues+1))
    cis_check_software_updates || total_issues=$((total_issues+1))
    cis_check_admin_required || total_issues=$((total_issues+1))
    cis_check_file_extensions || total_issues=$((total_issues+1))

    # Collect issue counts without tripping set -e.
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
    
    # Emit as info so the GUI does not count the summary as a check result.
    if [[ $total_issues -eq 0 ]]; then
        info "All CIS compliance checks passed"
    else
        info "$total_issues CIS compliance issues found"
    fi

    return $total_issues
}

# Run OPSEK compliance checks
run_opsek_checks() {
    info "=== Running OPSEK Compliance Checks ==="
    
    local total_issues=0
    
    # OPSEK specific checks
    if function_exists "opsek_check_bluetooth"; then
        opsek_check_bluetooth || total_issues=$((total_issues+1))
    fi
    
    if function_exists "opsek_check_wifi"; then
        opsek_check_wifi || total_issues=$((total_issues+1))
    fi
    
    if function_exists "opsek_check_keyboard_security"; then
        opsek_check_keyboard_security || total_issues=$((total_issues+1))
    fi

    if function_exists "opsek_check_airdrop_handoff"; then
        local airdrop_issues=0
        opsek_check_airdrop_handoff || airdrop_issues=$?
        total_issues=$((total_issues + airdrop_issues))
    fi

    # Same as CIS: emit as info to avoid GUI double-counting.
    if [[ $total_issues -eq 0 ]]; then
        info "All OPSEK compliance checks passed"
    else
        info "$total_issues OPSEK compliance issues found"
    fi

    return $total_issues
}

# ==============================================================================
# COMMAND LINE PARSING
# ==============================================================================

while [[ ${#} -gt 0 ]]; do
    case "$1" in
        --paranoid) PROFILE="paranoid"; shift ;;
        --checks) ENABLE_CHECKS=true; shift ;;
        --checks-only) CHECKS_ONLY=true; ENABLE_CHECKS=true; shift ;;
        --snapshot-only) SNAPSHOT_ONLY=true; FORCE_YES=true; shift ;;
        --dry-run) DRY_RUN=true; shift ;;
        --yes) FORCE_YES=true; shift ;;
        --verbose) VERBOSE=true; shift ;;
        --generate-mdm) GENERATE_MDM=true; shift ;;
        --mdm-profile) MDM_PROFILE="$2"; shift 2 ;;
        --help) show_help; exit 0 ;;
        -h) show_help; exit 0 ;;
        *) error "Unknown option: $1"; show_help; exit 1 ;;
    esac
done

# Validate profile
case "$PROFILE" in
    paranoid|recommended) ;;
    *) error "Unknown profile: $PROFILE"; show_help; exit 1 ;;
esac

# ==============================================================================
# MAIN FUNCTION
# ==============================================================================

main() {
    # Display the banner    
    show_banner

    # Get macOS major version
    OS_VERSION=$(sw_vers -productVersion)
    OS_MAJOR=$(echo "$OS_VERSION" | cut -d. -f1)

    info "macOS Hardening Script started (profile: $PROFILE)"
    info "Hostname: $HOSTNAME"
    info "macOS Version: $(sw_vers -productVersion)"
    info "Dry Run: $DRY_RUN"
    info "Force Yes: $FORCE_YES"
    echo
    
    # Handle MDM profile generation
    if [[ "$GENERATE_MDM" == true ]]; then
        info "Generating MDM hardening profiles..."
        echo

        # Validate MDM profile
        case "$MDM_PROFILE" in
            recommended|paranoid) ;;
            *) error "Invalid MDM profile: $MDM_PROFILE (use: recommended, paranoid)"; exit 1 ;;
        esac
        
        generate_mdm_profile "$MDM_PROFILE" "$MDM_OUTPUT_DIR"
        
        exit 0
    fi
    

    # List of EOL macOS versions
    local EOL_VERSIONS=()

    # EOL version check.
    if [[ ${#EOL_VERSIONS[@]} -gt 0 ]] && [[ " ${EOL_VERSIONS[*]} " =~ " ${OS_MAJOR} " ]]; then
        echo "⚠️ WARNING: Your macOS version ($OS_VERSION) is no longer receiving security updates from Apple."
        echo "⚠️ Consider upgrading to a supported version (macOS 14 or newer) for continued security."
    fi
    
    # Initialize environment
    init_environment

    # Check prerequisites
    check_prereqs
    
    # Backup directory is prepared during init_environment
    if [[ "$DRY_RUN" == true ]]; then
        info "Dry-run mode: no backups will be written"
    else
        info "Backup directory: $CURRENT_BACKUP"
    fi

    # Snapshot-only path: save system state and exit without hardening.
    if [[ "$SNAPSHOT_ONLY" == true ]]; then
        if [[ "$DRY_RUN" == false ]]; then
            snapshot_system_state paranoid
            generate_rollback_script "$CURRENT_BACKUP" "$TIMESTAMP"
            write_snapshot_metadata "$CURRENT_BACKUP" "$TIMESTAMP"
            cleanup_old_backups
            success "Restore point saved in: $CURRENT_BACKUP"
        else
            info "Dry-run: no restore point created."
        fi
        exit 0
    fi

    # Skip hardening in checks-only mode so the audit reflects the live system.
    if [[ "$CHECKS_ONLY" != true ]]; then
        # Display warning and get confirmation if interactive
        if [[ "$FORCE_YES" != true ]] && [[ "$DRY_RUN" != true ]]; then
            echo
            warn "WARNING: This script will modify system security settings."
            warn "Profile: $PROFILE"
            warn "A backup will be created at: $CURRENT_BACKUP"
            echo
            read -p "Continue with hardening? (y/N): " -n 1 -r
            echo
            [[ ! $REPLY =~ ^[Yy]$ ]] && { info "Hardening cancelled by user"; exit 0; }
        fi

        # Validate profile
        if ! validate_profile "$PROFILE"; then
            error "Profile validation failed"
            exit 1
        fi

        # Apply selected profile
        echo
        if ! apply_profile "$PROFILE"; then
            error "Failed to apply profile: $PROFILE"
            exit 1
        fi

        # Create rollback script if not dry-run
        if [[ "$DRY_RUN" == false ]]; then
            generate_rollback_script "$CURRENT_BACKUP" "$TIMESTAMP"
            write_snapshot_metadata "$CURRENT_BACKUP" "$TIMESTAMP"
            cleanup_old_backups
            success "Hardening applied and backup stored in: $CURRENT_BACKUP"
        else
            info "Dry-run finished. No changes were applied."
        fi
    fi

    # Run compliance checks if requested
    local compliance_issues=0

    if [[ "$ENABLE_CHECKS" == true ]]; then
        echo
        # Avoid set -e abort when checks report issues.
        # Markers for GUI log parsing.
        echo "OPSEK_CHECKS_BEGIN"
        local cis_issues=0
        run_cis_checks || cis_issues=$?

        echo
        local opsek_issues=0
        run_opsek_checks || opsek_issues=$?
        echo "OPSEK_CHECKS_END"

        compliance_issues=$((cis_issues + opsek_issues))

        # Show summary only after an actual hardening run.
        if [[ "$CHECKS_ONLY" != true ]]; then
            show_summary "$PROFILE" "$compliance_issues"
        fi
    fi

    # Exit with issue count in checks-only mode.
    if [[ "$CHECKS_ONLY" == true ]]; then
        exit ${compliance_issues:-0}
    fi
}

# Run main script
main "$@"
