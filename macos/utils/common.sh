#!/usr/bin/env bash

# ==============================================================================
# Common utility functions for macOS hardening script
# ==============================================================================

# Refuse to source, as root, a file a non-root user could change. main.sh checks
# its whole tree up front; this also covers callers that source utils directly
# (the app's custom module wrapper, for example).
require_trusted_file() {
    local file="$1" owner mode
    [[ $EUID -eq 0 ]] || return 0
    owner="$(/usr/bin/stat -f %u "$file")"
    mode="$(/usr/bin/stat -f %Lp "$file")"
    if [[ -L "$file" || "$owner" != 0 ]] || (( 8#$mode & 8#022 )); then
        echo "ERROR: refusing to source $file as root: it is not root-owned or others can write it. Run the copy install.sh puts in /Library/Opsek/macos." >&2
        exit 1
    fi
}

# Load configuration
load_config() {
    local config_dir="$(dirname "${BASH_SOURCE[0]}")/../config"
    
    if [[ -f "$config_dir/settings.conf" ]]; then
        require_trusted_file "$config_dir/settings.conf"
        source "$config_dir/settings.conf"
    else
        error "Configuration file not found: $config_dir/settings.conf"
        exit 1
    fi
}

# Check prerequisites
check_prereqs() {
    if [[ $EUID -ne 0 ]]; then
        error "This script must be run with sudo privileges"
        exit 1
    fi
    
    # Check macOS version
    local os_version="$(sw_vers -productVersion)"
    local major_version="$(echo "$os_version" | cut -d. -f1)"
    
    if [[ $major_version -lt 13 ]]; then
        warn "This script is optimized for macOS 13+ (current: $os_version)"
        if [[ "$FORCE_YES" != true ]]; then
            read -p "Continue anyway? (y/N): " -n 1 -r
            echo
            [[ ! $REPLY =~ ^[Yy]$ ]] && exit 1
        fi
    fi
    
    # Check required commands
    local required_commands=("defaults" "systemsetup" "networksetup" "spctl" "fdesetup")
    for cmd in "${required_commands[@]}"; do
        if ! command -v "$cmd" &> /dev/null; then
            error "Required command not found: $cmd"
            exit 1
        fi
    done
    
    success "Prerequisites check passed"
}

# Execute command with backup and dry-run support
execute() {
    local cmd="$1"
    debug "Execute: $cmd"
    
    if [[ "$DRY_RUN" == true ]]; then
        info "[DRY-RUN] Would execute: $cmd"
        return 0
    fi
    
    if eval "$cmd" 2>&1 | tee -a "$LOGFILE" > /dev/null; then
        success "Command succeeded : $cmd"
        return 0
    else
        warn "Command failed: $cmd"
        return 1
    fi
}

# --------------------------------------------------------------------------
# Per-user context
#
# Under sudo $HOME, ~ and bare defaults/security resolve to /var/root.
# Resolve the real console user and route per-user writes through
# user_execute / user_defaults so they land in the right account.
# --------------------------------------------------------------------------

# Globals populated by detect_target_user. Declared early for `set -u`.
TARGET_USER="${TARGET_USER:-}"
TARGET_UID="${TARGET_UID:-}"
TARGET_HOME="${TARGET_HOME:-}"

detect_target_user() {
    if [[ -n "${SUDO_USER:-}" && "$SUDO_USER" != "root" ]]; then
        TARGET_USER="$SUDO_USER"
    else
        TARGET_USER="$(/usr/bin/stat -f%Su /dev/console 2>/dev/null || true)"
    fi

    if [[ -z "$TARGET_USER" || "$TARGET_USER" == "root" || "$TARGET_USER" == "loginwindow" ]]; then
        TARGET_USER=""
        TARGET_UID=""
        TARGET_HOME=""
        warn "Could not determine a non-root login user. Per-user settings (screen lock, Finder, Safari, AirDrop) will be skipped."
        return 0
    fi

    TARGET_UID="$(id -u "$TARGET_USER" 2>/dev/null || true)"
    TARGET_HOME="$(/usr/bin/dscl . -read "/Users/$TARGET_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}')"
    [[ -z "$TARGET_HOME" ]] && TARGET_HOME="/Users/$TARGET_USER"
    info "Applying per-user settings as: $TARGET_USER (uid $TARGET_UID, home $TARGET_HOME)"
}

# Run a command as the target user inside their launchd context.
# DRY_RUN-aware; returns non-zero on failure without aborting the run.
user_execute() {
    local cmd="$1"
    debug "User execute ($TARGET_USER): $cmd"

    if [[ "$DRY_RUN" == true ]]; then
        info "[DRY-RUN] Would execute as ${TARGET_USER:-<no user>}: $cmd"
        return 0
    fi

    if [[ -z "$TARGET_USER" || -z "$TARGET_UID" ]]; then
        warn "No login user resolved, skipping per-user command: $cmd"
        return 1
    fi

    if launchctl asuser "$TARGET_UID" sudo -u "$TARGET_USER" /bin/bash -c 'eval "$1"' bash "$cmd" 2>&1 | tee -a "$LOGFILE" > /dev/null; then
        success "Command succeeded (user $TARGET_USER): $cmd"
        return 0
    else
        warn "Command failed (user $TARGET_USER): $cmd"
        return 1
    fi
}

# Convenience wrapper for a per-user `defaults` invocation.
user_defaults() {
    user_execute "defaults $*"
}

# Read a target-user defaults value. Returns 1 silently when no user resolved.
user_defaults_read() {
    [[ -z "$TARGET_USER" ]] && return 1
    sudo -u "$TARGET_USER" defaults read "$@" 2>/dev/null
}

# Same, for a per-user ByHost (-currentHost) value.
user_defaults_read_currenthost() {
    [[ -z "$TARGET_USER" ]] && return 1
    sudo -u "$TARGET_USER" defaults -currentHost read "$@" 2>/dev/null
}

# Screen-lock state via sysadminctl (com.apple.screensaver keys are inert on macOS 13+).
# sysadminctl writes to stderr, so capture 2>&1.
user_screenlock_status() {
    [[ -z "$TARGET_USER" || -z "$TARGET_UID" ]] && return 1
    launchctl asuser "$TARGET_UID" sudo -u "$TARGET_USER" sysadminctl -screenLock status 2>&1
}

# Backup a file under the target user's home. No-op if no user resolved.
user_backup_file() {
    local rel="$1"   # path relative to the user home, e.g. Library/Preferences/x.plist
    [[ -z "$TARGET_HOME" ]] && return 0
    backup_file "$TARGET_HOME/$rel"
}

# Backup a per-user ByHost preference domain. `defaults -currentHost` stores
# under ByHost/<domain>.<HardwareUUID>.plist, so a bare <domain>.plist path
# never matches and the backup silently captures nothing (leaving Restore
# unable to revert the setting). Resolve the real file(s) by globbing the
# UUID suffix (plus the legacy bare name) and back up each.
user_backup_byhost() {
    local domain="$1"   # e.g. com.apple.Bluetooth
    [[ -z "$TARGET_HOME" ]] && return 0
    local dir="$TARGET_HOME/Library/Preferences/ByHost"
    local f
    for f in "$dir/$domain".*.plist "$dir/$domain.plist"; do
        [[ -f "$f" ]] && backup_file "$f"
    done
    return 0
}

# Backup file before modification
backup_file() {
    local file="$1"

    # GUI skip-snapshot mode: no on-disk backups for this run.
    if [[ "${OSSEC_GUI_SKIP_BACKUP:-}" == "1" ]]; then
        debug "Skip-backup mode active, skipping backup of: $file"
        return 0
    fi

    if [[ ! -f "$file" ]]; then
        debug "File does not exist, skipping backup: $file"
        return 0
    fi

    if [[ "$DRY_RUN" == true ]]; then
        debug "[DRY-RUN] Would backup: $file"
        return 0
    fi

    local backup_path="$CURRENT_BACKUP$(dirname "$file")"
    local backup_file="$backup_path/$(basename "$file")"

    execute "mkdir -p '$backup_path'"

    # 🔐 Preserve original backup if it already exists
    if [[ -f "$backup_file" ]]; then
        debug "Backup already exists, preserving original: $backup_file"
        return 0
    fi

    execute "cp -p '$file' '$backup_file'"
    debug "Backed up: $file -> $backup_file"
}

# Check if a function exists
function_exists() {
    local func_name="$1"
    declare -f "$func_name" > /dev/null 2>&1
}

# Trim leading/trailing whitespace from a string
_trim() {
    local var="$1"
    # remove leading whitespace
    var="${var#${var%%[![:space:]]*}}"
    # remove trailing whitespace
    var="${var%${var##*[![:space:]]}}"
    printf '%s' "$var"
}

# Load a module
load_module() {
    local module_path="$1"
    
    if [[ -f "$module_path" ]]; then
        debug "Loading module: $module_path"
        require_trusted_file "$module_path"
        source "$module_path"
        return 0
    else
        warn "Module not found: $module_path"
        return 1
    fi
}

# Load all modules from a directory
load_modules() {
    local module_dir="$1"
    
    if [[ ! -d "$module_dir" ]]; then
        warn "Module directory not found: $module_dir"
        return 1
    fi
    
    for module_file in "$module_dir"/*.sh; do
        if [[ -f "$module_file" ]]; then
            load_module "$module_file"
        fi
    done
}

# Validate a profile
validate_profile() {
    local profile="$1"
    local profile_functions
    
    # Load profile functions
    case "$profile" in
        paranoid) profile_functions="$PROFILE_PARANOID" ;;
        recommended) profile_functions="$PROFILE_RECOMMENDED" ;;
        *) error "Unknown profile: $profile"; return 1 ;;
    esac

    # Normalize profile function list into an array (split on newlines, trim whitespace)
    local -a profile_array=()
    while IFS= read -r line; do
        profile_array+=("$line")
    done <<< "$profile_functions"

    # Check which functions exist (treat missing ones as warnings)
    local missing_count=0
    local missing_list=""
    for rawfunc in "${profile_array[@]}"; do
        func="$(_trim "$rawfunc")"
        # skip empty lines
        [[ -z "$func" ]] && continue

        if ! function_exists "$func"; then
            warn "Function not found: $func"
            missing_count=$((missing_count + 1))
            missing_list="$missing_list $func"
        fi
    done

    if [[ $missing_count -gt 0 ]]; then
        warn "Profile validation completed with $missing_count missing function(s):$missing_list"
    else
        success "Profile validation passed: $profile"
    fi

    # Return success to allow partial application of profiles (missing functions will be skipped)
    return 0
}

# Apply a profile
apply_profile() {
    local profile="$1"
    local profile_functions
    
    info "Applying profile: $profile"
    
    # Load profile functions
    case "$profile" in
        paranoid) profile_functions="$PROFILE_PARANOID" ;;
        recommended) profile_functions="$PROFILE_RECOMMENDED" ;;
        *) error "Unknown profile: $profile"; return 1 ;;
    esac
    
    # Snapshot toggle state before hardening so Restore can revert. No-op in dry-run.
    snapshot_system_state "$profile"

    # Execute each function from normalized array
    local -a profile_array=()
    while IFS= read -r line; do
        profile_array+=("$line")
    done <<< "$profile_functions"
    
    local apply_failures=0
    for rawfunc in "${profile_array[@]}"; do
        func="$(_trim "$rawfunc")"
        [[ -z "$func" ]] && continue

        if function_exists "$func"; then
            info "Executing: $func"
            if "$func"; then
                success "✓ $func completed"
            else
                warn "✗ $func failed"
                apply_failures=$((apply_failures + 1))
            fi
        else
            # A profile entry with no matching function is a real defect (a
            # typo in profiles.conf, or a function removed without updating the
            # list). Count it so the run is not reported as a clean success.
            warn "Function not found: $func - skipping"
            apply_failures=$((apply_failures + 1))
        fi
    done

    success "Profile applied: $profile"

    # Machine-checkable result for the GUI. OK only when nothing failed.
    if [[ "$apply_failures" -eq 0 ]]; then
        echo "OPSEK_APPLY_OK"
    else
        echo "OPSEK_APPLY_FAILED failures=$apply_failures"
    fi
}

# Remove snapshots (and their .meta sidecars) older than the retention window,
# so /var/backups does not grow without bound. DRY_RUN-aware.
cleanup_old_backups() {
    local retention="${BACKUP_RETENTION_DAYS:-30}"
    [[ -d "$BACKUP_ROOT" ]] || return 0
    if [[ "${DRY_RUN:-false}" == true ]]; then
        info "[DRY-RUN] Would remove backups older than $retention days in $BACKUP_ROOT"
        return 0
    fi
    find "$BACKUP_ROOT" -type d -name "backup_*" -mtime +"$retention" -exec rm -rf {} \; 2>/dev/null || true
    find "$BACKUP_ROOT" -type f -name "backup_*.meta" -mtime +"$retention" -exec rm -f {} \; 2>/dev/null || true
    info "Old backups cleaned up (older than $retention days)"
}

# Initialize environment
init_environment() {
    # Load configuration
    load_config

    # Resolve the real login user before per-user writes begin.
    detect_target_user

    # Initialize global variables
    readonly TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
    readonly HOSTNAME="$(hostname -s)"
    readonly CURRENT_BACKUP="$BACKUP_ROOT/backup_$TIMESTAMP"
    readonly REVERT_JOURNAL="$CURRENT_BACKUP/revert_state.sh"
    readonly LOGFILE="$LOG_ROOT/macos_hardening_$TIMESTAMP.log"
    
    # Create log directory and backup tree unless snapshot-less mode is active.
    if [[ "$DRY_RUN" == false ]]; then
        execute "mkdir -p '$(dirname "$LOGFILE")'"

        if [[ "${OSSEC_GUI_SKIP_BACKUP:-}" == "1" ]]; then
            info "Skip-backup mode: no snapshot directory will be created"
        else
            execute "mkdir -p '$CURRENT_BACKUP'"

            # /var/backups defaults to 700. Set parent 711 (traverse), root 755 (list),
            # backup_<ts> 700 (private) so the non-root GUI can list snapshots.
            execute "chmod 711 '$(dirname "$BACKUP_ROOT")'"
            execute "chmod 755 '$BACKUP_ROOT'"

            execute "chmod 700 '$CURRENT_BACKUP'"

            # Initialize the revert journal in the snapshot directory.
            init_revert_journal
        fi

        execute "chmod 600 '$LOGFILE'"
    fi
    
    # Load modules
    local script_dir="$(dirname "${BASH_SOURCE[0]}")"
    load_modules "$script_dir/../modules/cis"
    load_modules "$script_dir/../modules/internals"
    load_modules "$script_dir/../checks"
    
    # Load profiles
    if [[ -f "$script_dir/../config/profiles.conf" ]]; then
        require_trusted_file "$script_dir/../config/profiles.conf"
        source "$script_dir/../config/profiles.conf"
    fi
}
