#!/usr/bin/env bash
#
# OPSEK Security — macOS GUI distribution pipeline stub.
#
# This script is intentionally NOT functional yet. It documents the steps
# the Phase 5 packaging workflow will perform end-to-end. The goal once
# implemented is: run `./Tools/package-dmg.sh` from a clean checkout and
# get back a notarized, ready-to-ship `OSsSecurity.dmg`.
#
# Pipeline stages (to implement in Phase 5):
#
#   1. Pre-flight checks
#      - Required env vars: DEVELOPER_ID_APPLICATION, APPLE_ID, APPLE_TEAM_ID,
#        NOTARY_API_KEY / APP_SPECIFIC_PASSWORD (decide on auth method).
#      - Required tools: xcodebuild, xcrun, create-dmg (brew install create-dmg).
#      - Refuse to run with uncommitted changes (git diff --quiet && git diff --cached --quiet).
#
#   2. Clean build artefacts
#      - rm -rf build/ DerivedData/ dist/
#      - swift package --package-path Packages/<each> clean
#
#   3. Archive
#      - xcodebuild -project OSsSecurity.xcodeproj \
#                   -scheme OSsSecurity \
#                   -configuration Release \
#                   -archivePath build/OSsSecurity.xcarchive \
#                   archive
#
#   4. Export signed .app
#      - xcodebuild -exportArchive \
#                   -archivePath build/OSsSecurity.xcarchive \
#                   -exportOptionsPlist Tools/exportOptions.plist \
#                   -exportPath build/export
#      - exportOptions.plist must specify method=developer-id, signing style automatic
#        or manual with the Developer ID Application certificate.
#
#   5. Verify signature locally before notarization
#      - codesign --verify --deep --strict --verbose=2 build/export/OSsSecurity.app
#      - spctl --assess --type execute --verbose build/export/OSsSecurity.app   # may report 'unnotarized' until step 7
#
#   6. Build the DMG
#      - mkdir -p dist
#      - create-dmg \
#            --volname "OPSEK Security" \
#            --background "Tools/dmg-background.png" \
#            --window-size 540 380 \
#            --icon "OSsSecurity.app" 140 190 \
#            --app-drop-link 400 190 \
#            "dist/OSsSecurity.dmg" \
#            "build/export/"
#
#   7. Notarize the DMG
#      - xcrun notarytool submit dist/OSsSecurity.dmg \
#            --key-id "$NOTARY_KEY_ID" \
#            --issuer "$NOTARY_ISSUER" \
#            --key "$NOTARY_API_KEY" \
#            --wait
#      - xcrun stapler staple dist/OSsSecurity.dmg
#
#   8. Final verification
#      - spctl --assess --type install dist/OSsSecurity.dmg
#      - hdiutil verify dist/OSsSecurity.dmg
#      - shasum -a 256 dist/OSsSecurity.dmg > dist/OSsSecurity.dmg.sha256
#
# Once steps 1-8 are implemented this script will be safe to run from a CI
# runner (GitHub Actions macOS image). Secrets ride in via env vars; never
# commit signing material to the repo.

set -euo pipefail

echo "package-dmg.sh: stub. See header comments for the full Phase 5 pipeline."
echo "Aborting until each step has been wired and reviewed."
exit 1
