# Changelog

All notable changes to the OPSEK macOS hardening toolkit are documented in this
file. The format is based on [Keep a Changelog](https://keepachangelog.com), and
this project follows [Semantic Versioning](https://semver.org).

## [1.0.0] - 2026-08-20

First release of the native macOS app alongside the hardening scripts. This
release covers macOS only. Linux and Windows are unchanged.

### Added

- Native macOS app (OPSEK), built with SwiftUI and a Clean Architecture split
  into Domain, Data, DesignSystem and Features packages.
  - Dashboard status board with a live security scan and an animated security
    score.
  - Audit results table grouped by category, with pass, warn and fail counts.
  - Hardening actions on the dashboard: Apply Recommended and Paranoid Mode,
    each with a confirmation step, a full screen applying overlay and a
    completion summary.
  - A system snapshot taken before every apply, plus a Restore points screen to
    list snapshots and roll back.
  - Modules screen for granular, per control selection.
  - MDM screen that generates a `.mobileconfig` configuration profile.
  - Settings organized into General, Behavior and About, with English and French
    localization and a System, Light or Dark theme picker.
  - Onboarding flow that surfaces "Run security check" before anything runs.
  - OPSEK design system: brand tokens mirrored from opsek.io, vector logo
    assets and a fixed typography scale.
- macOS test suite: 249 unit tests across 32 files, plus a shell round trip
  harness under `macos/tests/`.
- CI workflow that packages a signed and notarized DMG
  (`.github/workflows/build-dmg.yml`).

### Changed

- Hardening scripts simplified and hardened: dead functions removed, the sealed
  system volume is no longer scanned, MDM policy and profile generation reworked,
  and backup and restore behavior centralized.
- Backup and snapshot retention now actually runs. It was configured before but
  never invoked.
- macOS README refreshed for the toolkit.

### Fixed

- Accurate audit checks on modern macOS, safe password policy handling and a
  reliable rollback path.
- Per user settings applied correctly, including ByHost (`-currentHost`) plists
  on restore.
- Firewall revert made reliable, with faithful snapshot restore and exhaustive
  revert coverage.
- Boot arguments are no longer clobbered, and the sudo timeout check no longer
  reports a false failure under dry run.
- Correctness fixes for Full Disk Access, MDM over SSH, install and apply status.
- GUI: security score accuracy, applied state tracking, the language picker now
  takes effect, version and commit link stamping, and audit reentrancy with
  stale result marking.

### Security

- Closed a root TOCTOU and a PATH hijack in the elevated apply path.
- Destructive actions use the reserved danger color only. Primary actions are
  never red.
- Accessibility: WCAG AA contrast on primary buttons, VoiceOver labels and
  Dynamic Type support.

### Removed

- The Lockdown Mode script option and its toggle. macOS handles this natively.
- Committed AppleDouble (`._*`) artifacts and the MDM output directory.
- Dead design system, Core and Domain code.

[1.0.0]: https://github.com/Opsek/opsek-hardening/releases/tag/v1.0.0
