#!/usr/bin/env bash
#
# Opsek Hardening: macOS GUI distribution pipeline.
#
# End-to-end build of a notarized, ready-to-ship `OpsekHardening.dmg`.
# Designed to run identically on a developer machine and on a GitHub Actions
# macOS runner. Every privileged step is gated on env vars: missing
# credentials produce a warning and stop short rather than failing the
# whole build with a cryptic error.
#
# Required tools:
#   - xcodebuild (Xcode 15+)
#   - xcrun notarytool (ships with Xcode)
#   - xcodegen (brew install xcodegen)
#   - create-dmg (brew install create-dmg)
#
# Required env vars for a full signed + notarized build:
#   DEVELOPER_ID_APPLICATION  - "Developer ID Application: Name (TEAMID)"
#   DEVELOPMENT_TEAM          - Apple team identifier
#   NOTARY_APPLE_ID           - Apple ID used for notarization
#   NOTARY_TEAM_ID            - same as DEVELOPMENT_TEAM most of the time
#   NOTARY_PASSWORD           - app-specific password from appleid.apple.com
#
# Optional:
#   PROVISIONING_PROFILE_SPECIFIER - for manual signing
#   APP_VERSION                    - overrides MARKETING_VERSION
#   ALLOW_DIRTY_BUILD=1            - skip the clean-tree guard
#
# Without notarization credentials the script still produces an unsigned
# .app and a non-notarized .dmg for local inspection. It refuses to call
# notarytool or stapler in that mode.
#
# It refuses to run while no release signing key is pinned in
# Packages/Data/Sources/Data/Updates/ReleaseSigningKey.swift: an app built
# that way refuses every update download (docs/RELEASING.md).

set -euo pipefail

# ─── Paths ────────────────────────────────────────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUI_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="$GUI_DIR/build"
DIST_DIR="$GUI_DIR/dist"
ARCHIVE_PATH="$BUILD_DIR/OpsekHardening.xcarchive"
EXPORT_DIR="$BUILD_DIR/export"
APP_PATH="$EXPORT_DIR/Opsek Hardening.app"
DMG_PATH="$DIST_DIR/OpsekHardening.dmg"
EXPORT_OPTIONS="$SCRIPT_DIR/exportOptions.plist"

# ─── Logging helpers ──────────────────────────────────────────────────────────
log()  { printf '\033[0;36m[package-dmg]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*"; }
fail() { printf '\033[0;31m[fail]\033[0m %s\n' "$*" >&2; exit 1; }

# ─── Stage 1: pre-flight ──────────────────────────────────────────────────────
log "Stage 1/8: pre-flight checks"

if [[ "$(uname -s)" != "Darwin" ]]; then
    fail "package-dmg.sh must run on macOS (uname is $(uname -s))."
fi

# Quoted entries of the publicKeysBase64 list literal, one "key:<entry>" line
# each, comment lines skipped.
RELEASE_KEY_FILE="$GUI_DIR/Packages/Data/Sources/Data/Updates/ReleaseSigningKey.swift"
pinned_release_keys() {
    awk '
        /static let publicKeysBase64/ { inlist = 1; sub(/^[^=]*=[[:space:]]*\[/, "") }
        inlist {
            if ($0 ~ /^[[:space:]]*\/\//) next
            end = index($0, "]")
            line = end ? substr($0, 1, end - 1) : $0
            while (match(line, /"[^"]*"/)) {
                print "key:" substr(line, RSTART + 1, RLENGTH - 2)
                line = substr(line, RSTART + RLENGTH)
            }
            if (end) exit
        }' "$RELEASE_KEY_FILE"
}

[[ -f "$RELEASE_KEY_FILE" ]] || fail "$RELEASE_KEY_FILE not found."
PINNED_KEYS="$(pinned_release_keys)"
if [[ -z "$PINNED_KEYS" ]]; then
    fail "No release signing key is pinned in $RELEASE_KEY_FILE. The app would refuse every update download. Pin the keys first (docs/RELEASING.md)."
fi
while IFS= read -r key; do
    key="${key#key:}"
    key_text="$(printf '%s' "$key" | openssl base64 -d -A 2>/dev/null \
        | openssl pkey -pubin -inform DER -noout -text 2>/dev/null || true)"
    if [[ "$key_text" != *prime256v1* ]]; then
        fail "Pinned release key is not a base64 P-256 public key: '$key' ($RELEASE_KEY_FILE)."
    fi
done <<< "$PINNED_KEYS"
log "Release signing keys pinned: $(printf '%s\n' "$PINNED_KEYS" | wc -l | tr -d ' ')"

command -v xcodebuild >/dev/null 2>&1 || fail "xcodebuild not found; install Xcode."
command -v xcrun       >/dev/null 2>&1 || fail "xcrun not found; install Xcode."

if ! command -v xcodegen >/dev/null 2>&1; then
    fail "xcodegen not found. Install with: brew install xcodegen"
fi
if ! command -v create-dmg >/dev/null 2>&1; then
    fail "create-dmg not found. Install with: brew install create-dmg"
fi

# Refuse to package over uncommitted changes ; releases must be reproducible
# from a known commit.
if [[ "${ALLOW_DIRTY_BUILD:-0}" != "1" ]]; then
    if ! git diff --quiet || ! git diff --cached --quiet; then
        fail "Working tree is dirty. Commit/stash, or re-run with ALLOW_DIRTY_BUILD=1."
    fi
fi

# Capture capability up front so we warn once.
SIGNING_AVAILABLE=0
if [[ -n "${DEVELOPER_ID_APPLICATION:-}" && -n "${DEVELOPMENT_TEAM:-}" ]]; then
    SIGNING_AVAILABLE=1
    log "Signing identity: $DEVELOPER_ID_APPLICATION (team $DEVELOPMENT_TEAM)"
else
    warn "DEVELOPER_ID_APPLICATION / DEVELOPMENT_TEAM not set: producing an unsigned build."
fi

NOTARY_AVAILABLE=0
if [[ -n "${NOTARY_APPLE_ID:-}" && -n "${NOTARY_TEAM_ID:-}" && -n "${NOTARY_PASSWORD:-}" ]]; then
    NOTARY_AVAILABLE=1
    log "Notarization credentials present: full pipeline enabled."
else
    warn "NOTARY_APPLE_ID / NOTARY_TEAM_ID / NOTARY_PASSWORD not set: notarization will be skipped."
fi

# ─── Stage 2: clean ───────────────────────────────────────────────────────────
log "Stage 2/8: clean previous build artefacts"
rm -rf "$BUILD_DIR" "$DIST_DIR"
mkdir -p "$BUILD_DIR" "$DIST_DIR"

# ─── Stage 3: regenerate xcodeproj ────────────────────────────────────────────
log "Stage 3/8: regenerate xcodeproj via xcodegen"
( cd "$GUI_DIR" && xcodegen generate )

# ─── Stage 4: archive ─────────────────────────────────────────────────────────
log "Stage 4/8: xcodebuild archive"
ARCHIVE_ARGS=(
    -project "$GUI_DIR/OpsekHardening.xcodeproj"
    -scheme OpsekHardening
    -configuration Release
    -destination 'generic/platform=macOS'
    -archivePath "$ARCHIVE_PATH"
    archive
)
if [[ "$SIGNING_AVAILABLE" == "1" ]]; then
    ARCHIVE_ARGS+=(
        CODE_SIGN_STYLE=Manual
        CODE_SIGN_IDENTITY="$DEVELOPER_ID_APPLICATION"
        DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM"
    )
    if [[ -n "${PROVISIONING_PROFILE_SPECIFIER:-}" ]]; then
        ARCHIVE_ARGS+=( PROVISIONING_PROFILE_SPECIFIER="$PROVISIONING_PROFILE_SPECIFIER" )
    fi
else
    ARCHIVE_ARGS+=( CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO )
fi
if [[ -n "${APP_VERSION:-}" ]]; then
    ARCHIVE_ARGS+=( MARKETING_VERSION="$APP_VERSION" )
fi
# Stamp the git short sha as the build number. AboutSettingsViewModel turns a
# hash-shaped CFBundleVersion into a link to the exact commit, and the update
# checker compares CFBundleShortVersionString, so both must reflect this build.
BUILD_SHA="$(git -C "$GUI_DIR" rev-parse --short HEAD 2>/dev/null || true)"
if [[ -n "$BUILD_SHA" ]]; then
    ARCHIVE_ARGS+=( CURRENT_PROJECT_VERSION="$BUILD_SHA" )
fi
xcodebuild "${ARCHIVE_ARGS[@]}"

# ─── Stage 5: export ──────────────────────────────────────────────────────────
log "Stage 5/8: extract .app from archive"
mkdir -p "$EXPORT_DIR"
if [[ "$SIGNING_AVAILABLE" == "1" ]]; then
    # Signed builds go through the official export pipeline so Xcode can
    # re-sign the .app with the chosen Developer ID identity and strip
    # provisioning bits that don't belong in a redistributable build.
    xcodebuild \
        -exportArchive \
        -archivePath "$ARCHIVE_PATH" \
        -exportOptionsPlist "$EXPORT_OPTIONS" \
        -exportPath "$EXPORT_DIR"
else
    # Unsigned dev builds: `xcodebuild -exportArchive` refuses without a
    # team identity, but the archive bundle already contains a complete
    # ad-hoc signed .app. Pull it straight out and skip the re-sign pass.
    BUILT_APP="$ARCHIVE_PATH/Products/Applications/Opsek Hardening.app"
    if [[ ! -d "$BUILT_APP" ]]; then
        fail "Expected $BUILT_APP inside the archive, not found."
    fi
    cp -R "$BUILT_APP" "$EXPORT_DIR/"
fi

if [[ ! -d "$APP_PATH" ]]; then
    fail "Export step finished but $APP_PATH was not produced."
fi

# ─── Stage 6: verify signature ────────────────────────────────────────────────
log "Stage 6/8: verify signature"
if [[ "$SIGNING_AVAILABLE" == "1" ]]; then
    codesign --verify --deep --strict --verbose=2 "$APP_PATH"
    # spctl is informational here : it will report "unnotarized" until stage 8 runs.
    spctl --assess --type execute --verbose "$APP_PATH" || true
else
    warn "Skipping codesign verification (no signing identity)."
fi

# ─── Stage 7: build DMG ───────────────────────────────────────────────────────
log "Stage 7/8: build DMG"
create-dmg \
    --volname "Opsek Hardening" \
    --window-size 540 380 \
    --icon-size 96 \
    --icon "Opsek Hardening.app" 140 190 \
    --hide-extension "Opsek Hardening.app" \
    --app-drop-link 400 190 \
    "$DMG_PATH" \
    "$EXPORT_DIR"

# ─── Stage 8: notarize + staple + checksum ────────────────────────────────────
log "Stage 8/8: notarize, staple, checksum"
if [[ "$NOTARY_AVAILABLE" == "1" ]]; then
    # Apple's notary service occasionally returns transient failures
    # ("Could not connect", 500s, intermittent timeouts). Retry up to
    # NOTARY_RETRIES times with exponential backoff before giving up.
    notary_attempts="${NOTARY_RETRIES:-3}"
    notary_sleep=20
    notary_ok=0
    for attempt in $(seq 1 "$notary_attempts"); do
        log "Submitting to Apple notary service… (attempt $attempt/$notary_attempts)"
        if xcrun notarytool submit "$DMG_PATH" \
            --apple-id "$NOTARY_APPLE_ID" \
            --team-id "$NOTARY_TEAM_ID" \
            --password "$NOTARY_PASSWORD" \
            --wait; then
            notary_ok=1
            break
        fi
        if [[ "$attempt" -lt "$notary_attempts" ]]; then
            warn "notarytool submit failed; retrying in ${notary_sleep}s"
            sleep "$notary_sleep"
            notary_sleep=$(( notary_sleep * 2 ))
        fi
    done
    if [[ "$notary_ok" -ne 1 ]]; then
        fail "notarytool submit failed after $notary_attempts attempts."
    fi

    log "Stapling notarization ticket"
    xcrun stapler staple "$DMG_PATH"

    log "Final Gatekeeper assessment"
    spctl --assess --type install --context context:primary-signature --verbose "$DMG_PATH"
else
    warn "Skipping notarization + stapling (no notary credentials)."
fi

log "DMG integrity check"
hdiutil verify "$DMG_PATH"

log "Computing SHA-256 checksum"
shasum -a 256 "$DMG_PATH" | tee "$DMG_PATH.sha256"

log "Done. Artefact: $DMG_PATH"
