#!/bin/bash

# ==============================================================================
# Installation script for macOS hardening project
#
# Copies the script tree to a root-owned location, /Library/Opsek/macos.
# main.sh refuses to run as root from a tree another user can change (a clone
# in a home directory, for example), so elevated runs use this copy:
#
#   sudo ./install.sh
#   sudo /Library/Opsek/macos/main.sh --dry-run
#
# Run it again after every update of the clone.
# ==============================================================================

set -euo pipefail
IFS=$'\n\t'

SCRIPT_DIR="$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)"
INSTALL_PARENT="/Library/Opsek"
INSTALL_DIR="$INSTALL_PARENT/macos"

# What main.sh sources, plus this installer so the copy can reinstall itself.
TREE_ENTRIES=(main.sh install.sh utils modules checks config)

# Self-contained output helpers: nothing from the tree is sourced as root.
info()    { echo "[INFO] $*"; }
success() { echo "[SUCCESS] $*"; }
warn()    { echo "[WARNING] $*"; }
error()   { echo "[ERROR] $*" >&2; }

# Check prerequisites
check_prereqs() {
    info "Checking prerequisites..."

    if [[ "$(/usr/bin/uname)" != "Darwin" ]]; then
        error "This script is designed for macOS only"
        exit 1
    fi

    if [[ $EUID -ne 0 ]]; then
        error "Run the installer with sudo: sudo $SCRIPT_DIR/install.sh"
        exit 1
    fi

    local os_version major_version
    os_version="$(/usr/bin/sw_vers -productVersion)"
    major_version="${os_version%%.*}"
    if [[ $major_version -lt 13 ]]; then
        warn "This script is optimized for macOS 13+ (current: $os_version)"
        read -p "Continue anyway? (y/N): " -n 1 -r
        echo
        [[ ! $REPLY =~ ^[Yy]$ ]] && exit 1
    fi

    local entry
    for entry in "${TREE_ENTRIES[@]}"; do
        if [[ ! -e "$SCRIPT_DIR/$entry" ]]; then
            error "Missing from $SCRIPT_DIR: $entry"
            exit 1
        fi
    done

    if [[ -n "$(/usr/bin/find "$SCRIPT_DIR/utils" "$SCRIPT_DIR/modules" "$SCRIPT_DIR/checks" "$SCRIPT_DIR/config" -type l)" ]]; then
        error "The tree contains symbolic links, refusing to install it"
        exit 1
    fi

    success "Prerequisites check passed"
}

# Copy the tree into a root-owned staging directory, then swap it into place.
# Ownership and modes are fixed before the copy becomes visible, so no other
# user can change the bytes main.sh later sources as root.
install_tree() {
    info "Installing the scripts to $INSTALL_DIR..."

    /bin/mkdir -p "$INSTALL_PARENT"
    /usr/sbin/chown root:wheel "$INSTALL_PARENT"
    /bin/chmod 755 "$INSTALL_PARENT"

    local stage entry
    stage="$(/usr/bin/mktemp -d "$INSTALL_PARENT/.stage.XXXXXX")"
    /bin/mkdir "$stage/tree"
    for entry in "${TREE_ENTRIES[@]}"; do
        /usr/bin/ditto --norsrc --noextattr --noqtn --noacl "$SCRIPT_DIR/$entry" "$stage/tree/$entry"
    done
    /usr/bin/find "$stage/tree" \( -name '.DS_Store' -o -name '._*' \) -delete

    /usr/sbin/chown -R root:wheel "$stage/tree"
    /usr/bin/find "$stage/tree" -type d -exec /bin/chmod 755 {} +
    /usr/bin/find "$stage/tree" -type f -exec /bin/chmod 644 {} +
    /usr/bin/find "$stage/tree" -type f -name '*.sh' -exec /bin/chmod 755 {} +

    if [[ -e "$INSTALL_DIR" ]]; then
        /bin/mv "$INSTALL_DIR" "$stage/previous"
    fi
    /bin/mv "$stage/tree" "$INSTALL_DIR"
    /bin/rm -rf "$stage"

    success "Scripts installed to $INSTALL_DIR (owner root:wheel, not writable by other users)"
}

# Create necessary directories
create_directories() {
    info "Creating necessary directories..."

    local dirs=(
        "/var/backups/macos_hardening"
        "/var/log"
    )

    for dir in "${dirs[@]}"; do
        if [[ ! -d "$dir" ]]; then
            /bin/mkdir -p "$dir"
            success "Created directory: $dir"
        else
            info "Directory already exists: $dir"
        fi
    done

    # Let the non-root GUI list snapshots: /var/backups ships 700 root:wheel.
    # 711 traverse-only on the parent, 755 on our root; backup_<ts> dirs stay 700.
    /bin/chmod 711 /var/backups
    /bin/chmod 755 /var/backups/macos_hardening
}

# Display post-installation information
show_post_install_info() {
    echo
    success "Installation completed successfully!"
    echo
    info "Next steps:"
    echo "1. Review the configuration files in $INSTALL_DIR/config/"
    echo "2. Run a dry-run test: sudo $INSTALL_DIR/main.sh --dry-run"
    echo "3. Apply hardening: sudo $INSTALL_DIR/main.sh"
    echo
    info "After updating your clone, run sudo ./install.sh again."
    echo
    info "Documentation:"
    echo "- README.md: General information"
    echo
    warn "IMPORTANT: Always test with --dry-run before applying changes!"
}

# Main function
main() {
    echo "╔══════════════════════════════════════════════════════════════════════════════╗"
    echo "║                                                                              ║"
    echo "║                       macOS Security Hardening Script                        ║"
    echo "║                              Opsek Integration                               ║"
    echo "║                                Installation                                  ║"
    echo "║                                                                              ║"
    echo "╚══════════════════════════════════════════════════════════════════════════════╝"
    echo

    check_prereqs
    install_tree
    create_directories
    show_post_install_info
}

# Run installation
main "$@"
