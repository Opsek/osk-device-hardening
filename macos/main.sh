#!/bin/bash

# ==============================================================================
# macOS Security Hardening Script - Opsek (Modular Version)
# ==============================================================================
# Version: 0.1.0
# Compatible with: macOS 13+ (Ventura, Sonoma, Sequoia)
# 
# FEATURES:
#   - CIS Benchmark compliance
#   - NIST 800-53 controls
#   - Opsek project recommendations
#   - Multi-profile hardening (recommended paranoid)
#   - Automated backup and rollback capabilities
#   - Comprehensive logging and audit trail
#   - Modular architecture for collaborative development
# ==============================================================================


set -euo pipefail
IFS=$'\n\t'

# The inherited environment is untrusted when this runs as root. Drop the
# variables that make bash or its tools read caller-chosen files (BASH_ENV and
# ENV are sourced by every bash this script starts, CDPATH redirects cd, TMPDIR
# points mktemp at a user directory), drop the test seam for socketfilterfw,
# and pin PATH to system directories.
unset BASH_ENV ENV CDPATH OPSEK_SOCKETFILTERFW
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
if [[ $EUID -eq 0 ]]; then
    unset TMPDIR
fi

# ==============================================================================
# GLOBAL VARIABLES AND CONSTANTS
# ==============================================================================

readonly SCRIPT_VERSION="0.1.0"
readonly SCRIPT_DIR="$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# Root-owned copy of this tree, written by install.sh and by the app.
readonly OPSEK_INSTALL_DIR="/Library/Opsek/macos"

# ==============================================================================
# TRUSTED TREE CHECK
# ==============================================================================
# As root, this script sources every file under utils/, modules/, checks/ and
# config/. Refuse to do that from a tree another user can change (a clone in a
# home directory, for example). This runs before anything is sourced and only
# calls tools by absolute path.

# Prints each path a non-root user could change: every ancestor of the tree
# root that is not owned by root (or by the expected uid) or that is writable
# by group or others, then every entry in the tree that is a symlink, is not
# owned by the expected uid, or is writable by group or others.
opsek_untrusted_paths() {
    local root="$1" uid="${2:-0}" dir owner mode
    dir="$root"
    while [[ "$dir" != "/" ]]; do
        dir="$(/usr/bin/dirname "$dir")"
        owner="$(/usr/bin/stat -f %u "$dir")"
        mode="$(/usr/bin/stat -f %Lp "$dir")"
        if [[ "$owner" != 0 && "$owner" != "$uid" ]] || (( 8#$mode & 8#022 )); then
            echo "$dir"
        fi
    done
    /usr/bin/find "$root" \( -type l -o ! -user "$uid" -o -perm -g+w -o -perm -o+w \) -print
}

if [[ $EUID -eq 0 ]]; then
    untrusted="$(opsek_untrusted_paths "$SCRIPT_DIR")"
    if [[ -n "$untrusted" ]]; then
        {
            echo "ERROR: refusing to run as root from $SCRIPT_DIR."
            echo "A non-root user can change these paths, and this script would run them as root:"
            echo "$untrusted" | /usr/bin/head -n 10 | /usr/bin/sed 's/^/  /' || true
            echo "Install a root-owned copy, then run that copy:"
            echo "  sudo $SCRIPT_DIR/install.sh"
            echo "  sudo $OPSEK_INSTALL_DIR/main.sh"
        } >&2
        exit 1
    fi
    unset untrusted
fi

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
MDM_STDOUT=false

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

# Run Opsek compliance checks
run_opsek_checks() {
    info "=== Running Opsek Compliance Checks ==="
    
    local total_issues=0
    
    # Opsek specific checks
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
        info "All Opsek compliance checks passed"
    else
        info "$total_issues Opsek compliance issues found"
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
        --mdm-stdout) MDM_STDOUT=true; shift ;;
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
        
        if [[ "$MDM_STDOUT" == true ]]; then
            generate_mdm_profile_stdout "$MDM_PROFILE"
            exit 0
        fi
        generate_mdm_profile "$MDM_PROFILE" "$MDM_OUTPUT_DIR"
        
        exit 0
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
