# OPSEK Security — macOS GUI

A native SwiftUI macOS app that drives the audit-reviewed `macos/main.sh`
hardening scripts behind a guided UI. Built so a non-technical user can
audit a Mac, apply a hardening profile, generate an MDM `.mobileconfig`
and roll a snapshot back without touching a terminal.

The GUI **never modifies** the hardening scripts — it shells out to
`macos/main.sh` over `osascript admin` for the privileged path. The
shell scripts remain the single source of truth for what hardening
actually does and remain governed by the Sigma Prime and Coinspect
audits whose reports live at the repository root.

## Quick start (development)

```bash
# Build everything once to make sure the toolchain is happy
cd macos/GUI
for pkg in Core Domain Data DesignSystem Localization Features; do
    (cd Packages/$pkg && swift build)
done

# Regenerate the .xcodeproj (xcodegen is the source of truth)
brew install xcodegen        # one-off
xcodegen generate            # consumes project.yml

# Open in Xcode
open OSsSecurity.xcodeproj
```

The app runs against the repository's `macos/` tree out of the box in
DEBUG builds (`ScriptLocator.devFallback` is only compiled in for
debug). Release builds expect `macos/` next to the `.app` bundle at
`Contents/Resources/macos`; the `Tools/package-dmg.sh` build pipeline
puts it there.

## Running tests

Every Swift package is independently testable.

```bash
# All packages in one go
for pkg in Core Domain Data DesignSystem Localization Features; do
    echo "--- $pkg ---"
    (cd Packages/$pkg && swift test)
done
```

CI runs the same loop on every push and PR (see
[`.github/workflows/build-dmg.yml`](../../.github/workflows/build-dmg.yml)).
A red test run blocks the build / DMG export, including for tagged
releases.

## Project layout

Clean Architecture, one Swift package per layer:

```
macos/GUI/
├── App/                                 # Composition root + @main target
├── Packages/
│   ├── Core/                            # Logger + ANSI stripper
│   ├── Domain/                          # Pure-Swift entities + use cases + repository protocols
│   │   └── DomainTesting/               # Shared test stubs (no XCTest dep, library product)
│   ├── Data/                            # Concrete repositories (Process, FileManager, UserDefaults, URLSession)
│   ├── DesignSystem/                    # OPSEK tokens + reusable SwiftUI components
│   ├── Localization/                    # String Catalog + type-safe key registry
│   └── Features/                        # One library per feature + shared UI
│       ├── SharedFeatureUI/             # LiveLogView, ApplyConfirmationSheet, LogLine, LogBuffer
│       ├── DashboardFeature/            # Audit + apply profile flow
│       ├── ModulesFeature/              # Per-module toggle flow
│       ├── SnapshotsFeature/            # List, restore, purge
│       ├── MDMFeature/                  # Generate .mobileconfig
│       ├── SettingsFeature/             # Preferences (5 tabs)
│       └── OnboardingFeature/           # First-run wizard
├── Tools/
│   ├── package-dmg.sh                   # End-to-end archive → sign → notarize → DMG
│   └── exportOptions.plist              # xcodebuild -exportArchive options
└── project.yml                          # xcodegen specification
```

Read [`ARCHITECTURE.md`](ARCHITECTURE.md) for the design rationale (layer
boundaries, dependency direction, why packages instead of one app
target).

## Building a DMG locally

```bash
brew install xcodegen create-dmg shellcheck
APP_VERSION=0.2.0-dev ./Tools/package-dmg.sh
```

Without `DEVELOPER_ID_APPLICATION` / `NOTARY_*` env vars set, the
script produces an unsigned, non-notarized DMG for local inspection.

For signed + notarized releases see `Tools/SECRETS.md` (the env vars
the script needs are documented inside `package-dmg.sh` itself; if you
have access to the OPSEK release keys, they are stored in 1Password
under "OPSEK / Apple notarization").

## Security model

This is a security tool that runs privileged code on the user's Mac.
Read [`SECURITY_MODEL.md`](SECURITY_MODEL.md) before changing anything
that touches the shell, the backup tree or the `osascript admin`
codepath.

## Contributing

See [`CONTRIBUTING.md`](CONTRIBUTING.md) for the commit format, the
test expectations, and the rules around modifying audit-reviewed shell
scripts.

## Repository convention

This subdirectory is independent of `linux/`, `windows/`, and the
top-level audit reports. The macOS shell scripts under
`../../macos/` are shared with the CLI workflow and **must not be
modified** for GUI reasons.
