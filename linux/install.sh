#!/bin/bash
# ==============================================================================
# Installs the Linux hardening scripts to a root-owned location, /opt/opsek/linux.
#
# main.sh refuses to run as root from a tree another user can change (a clone in
# a home directory, for example), because it would then run, as root, any file a
# process running as that user dropped into modules/. Run it from this copy:
#
#   sudo ./install.sh
#   sudo /opt/opsek/linux/main.sh --profile recommended
#
# Run it again after every update of the clone.
# ==============================================================================
set -euo pipefail
IFS=$'\n\t'

# The environment is untrusted when this runs as root
unset BASH_ENV ENV CDPATH
export PATH=/usr/sbin:/usr/bin:/sbin:/bin

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
INSTALL_PARENT="/opt/opsek"
INSTALL_DIR="$INSTALL_PARENT/linux"
# What main.sh sources, plus this installer so the copy can reinstall itself
TREE_ENTRIES=(main.sh install.sh modules)

info()  { echo "[INFO] $*"; }
error() { echo "[ERROR] $*" >&2; }

if [[ $EUID -ne 0 ]]; then
    error "Run the installer as root: sudo $SCRIPT_DIR/install.sh"
    exit 1
fi

for entry in "${TREE_ENTRIES[@]}"; do
    if [[ ! -e "$SCRIPT_DIR/$entry" ]]; then
        error "Missing from $SCRIPT_DIR: $entry"
        exit 1
    fi
done

# Copy into a root-owned staging directory, fix ownership and modes and check
# the copy, then swap it into place. No other user can change the bytes main.sh
# later sources as root.
mkdir -p "$INSTALL_PARENT"
chown root:root "$INSTALL_PARENT"
chmod 755 "$INSTALL_PARENT"

stage="$(mktemp -d "$INSTALL_PARENT/.stage.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
mkdir "$stage/tree"
for entry in "${TREE_ENTRIES[@]}"; do
    cp -R --no-preserve=all -- "$SCRIPT_DIR/$entry" "$stage/tree/"
done

# A symlink in the copy would point back into a tree others can change
if [[ -n "$(find "$stage/tree" -type l)" ]]; then
    error "The tree contains symbolic links, refusing to install it"
    exit 1
fi

chown -R root:root "$stage/tree"
find "$stage/tree" -type d -exec chmod 755 {} +
find "$stage/tree" -type f -exec chmod 644 {} +
find "$stage/tree" -type f -name '*.sh' -exec chmod 755 {} +

if [[ -e "$INSTALL_DIR" ]]; then
    mv -- "$INSTALL_DIR" "$stage/previous"
fi
mv -- "$stage/tree" "$INSTALL_DIR"

info "Installed to $INSTALL_DIR (owned by root, not writable by other users)"
info "Run: sudo $INSTALL_DIR/main.sh --profile recommended"
