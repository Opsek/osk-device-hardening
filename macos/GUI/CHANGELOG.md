# Changelog

All notable changes to the OPSEK Security macOS GUI live here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## Unreleased

### Added
- `AppSettings.decodeWithMigration` — schema-versioned read path with
  forward migration framework. Payloads predating `schemaVersion` are
  treated as v0 and patched forward; future-version payloads fall
  back to defaults without overwriting the persisted blob so a
  downgrade does not lose preferences.
- `LogLine` model + `LogBuffer` line-buffered ingester in
  `SharedFeatureUI`. Replaces the previous `applyLog: String`
  accumulator, bounds the log at 5000 lines, and ships monotonic
  identifiers so `LazyVStack` actually reuses rows.
- `SharedFeatureUI` library target consolidates `LiveLogView` and
  `ApplyConfirmationSheet`; Dashboard, Modules and Snapshots features
  all share the same components.
- `DomainTesting` library target ships shared fakes
  (`InMemorySettingsStore`, `StubAuditor`, `StubPermissionService`,
  `StubHardener`, `StubBackupService`, `StubMDMGenerator`). Test
  targets across packages now import these instead of carrying
  private copies.
- View-model tests for `ModulesViewModel`, `SnapshotsViewModel` and
  `MDMViewModel`. The destructive restore flow and the per-module
  apply flow are now under behaviour-level coverage.
- Adversarial-argv test matrix for `OsascriptEscaper`
  (semicolon / backtick / `$()` / pipe / closing-quote-breakout / end-to-end).
- `acceptablePurgeCandidates` safety filter for snapshot deletion +
  exhaustive rejection tests.
- `package-dmg.sh`: notarytool retry with exponential backoff for
  transient Apple notary outages.
- `README.md`, `ARCHITECTURE.md`, `SECURITY_MODEL.md`,
  `CONTRIBUTING.md`, `CHANGELOG.md` — first-class onboarding docs.

### Changed
- `OsascriptEscaper.buildAdminInvocation` now wraps the user command
  through `/usr/bin/env PATH=... /bin/sh -c <posix-quoted-cmd>`. The
  previous `&&` chaining concatenated the supplied command into the
  outer shell string and would have exposed any future caller-provided
  input to shell metacharacter interpretation.
- `DefaultBackupService.deleteSnapshots` hands argv directly to
  `/bin/rm -rf --` (one path per argv element). The previous form
  built a shell command string and joined quoted paths.
- `DefaultShellExecutionService.stream` serialises reads and the
  termination drain on a single pipe queue, and reads any remaining
  buffered bytes before calling `continuation.finish()`. The previous
  shape silently dropped the last 1–2 lines on short runs.
- `DashboardViewModel`, `ModulesViewModel`, `OnboardingViewModel`,
  `SettingsViewModel` now wrap every `settingsStore.save` call in
  `do/catch`. `SettingsViewModel` additionally publishes
  `lastPersistError`, surfaced as a red banner on the Settings screen.
- `ScriptLocator.devFallback` is now guarded by `#if DEBUG`. Release
  builds no longer embed the developer's absolute `#filePath` in the
  Mach-O.
- `.github/workflows/build-dmg.yml` rewritten:
  - New `tests` job runs `swift test` on every package and gates the
    build job. No DMG ships from a red test run.
  - `pull_request` trigger added so PRs get full feedback (minus
    notarization).
  - Artefact suffix becomes `-unsigned-UNTRUSTED` when the signing
    secrets are not available (fork PRs, missing config).
  - Post-export gate fails the build if any release Mach-O embeds a
    `/Users/<name>/...` developer path.
  - Imported signing certificate's CN is verified against the
    declared `APPLE_DEVELOPER_ID_APPLICATION` before any build runs.
  - `shellcheck` runs against `Tools/package-dmg.sh` on every CI build.

### Removed
- `DashboardFeature/Components/LiveLogView.swift` and
  `Components/ApplyConfirmationSheet.swift` — moved to
  `SharedFeatureUI`.
- `ModulesFeature/Components/LocalLiveLogView.swift` and
  `ModulesApplyConfirmationSheet.swift` — same.
- Private `InMemorySettingsStore` / `StubAuditor` /
  `StubPermissionService` copies inside `SettingsFeatureTests`,
  `OnboardingFeatureTests`, `DashboardFeatureTests` and
  `DomainTests` — replaced by `DomainTesting` imports.

### Security
- Closed the latent osascript escape-chain vulnerability that would
  have triggered once an Advanced Settings UI shipped script-path
  overrides to untrusted strings.
- Hardened snapshot deletion against shell injection and path-escape
  attempts. The privileged rm call now also rejects `/`, paths
  outside the configured backup root, parent-escape sequences and
  prefix-cousin paths (`<root>XYZ/...`).
- Eliminated the developer-absolute-path leak in release Mach-O
  binaries (CI gate enforces).
- Settings persistence errors no longer silently swallow — users see
  a banner when their last preference change failed to save.

## 0.1.0 — initial walking skeleton

Initial commit history that built the SwiftUI workspace, Domain
entities, Data services, Design System, Localization, all six
features and the App composition root. See `git log` for the
per-commit breakdown.
