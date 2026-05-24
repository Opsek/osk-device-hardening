# Architecture

## Goal

Make adding a seventh feature take roughly the same effort as the
sixth — and not require touching any of the previous six. The
multi-package layout is what bought that property; this document is
why.

## Layers

```
              ┌────────────────────────────────┐
              │           App target           │   ← AppDelegate, RootView, AppDependencyContainer
              └───────────┬────────────────────┘
                          │ instantiates + injects
              ┌───────────┴────────────────────┐
              │           Features             │   ← per-feature SwiftUI + ViewModels
              ├────────────────────────────────┤
              │      DesignSystem │ Localization
              ├────────────────────────────────┤
              │            Domain              │   ← entities, use cases, repository protocols
              ├────────────────────────────────┤
              │     Data (concrete)            │   ← Process, FileManager, UserDefaults, URLSession
              ├────────────────────────────────┤
              │             Core               │   ← Logger, ANSI stripper
              └────────────────────────────────┘
```

Dependencies only flow downward. The graph is acyclic and enforced by
the Swift package boundaries themselves — a `DashboardFeature` source
file that imports `Data` would fail to compile, because
`Packages/Features/Package.swift` does not list `Data` as a dependency.

## Why packages, not folders

Three concrete benefits:

1. **Compile-time isolation.** A Modules-feature regression cannot
   reach into Dashboard. New contributors learn the layer rules by
   getting compiler errors, not by reading docs.
2. **Independent test cycles.** `cd Packages/Domain && swift test`
   runs in under a second. The full UI does not have to launch.
3. **Reusable test seams.** `Domain/DomainTesting` ships fake
   implementations of every repository protocol so feature tests do
   not stand up real `Process` / `UserDefaults`. Without a separate
   package this becomes a "TestSupport" folder no one trusts to import.

## Layer responsibilities

### Core

Tiny utility layer. Today it holds `AppLogger` (over `os.Logger`,
subsystem `io.opsek.ossecurity`) and `ANSIStripper`. Don't grow it
into a kitchen sink.

### Domain

Pure Swift. No `Foundation` types in public API beyond `URL` / `Date`,
no SwiftUI, no `Process`. Owns:

- **Entities**: `AppSettings`, `Snapshot`, `ScriptProfile`,
  `HardeningRequest`, `CustomHardeningRequest`, `SecurityAuditSummary`,
  `MDMProfile`, `AppRelease`, etc. All `Sendable`, most `Codable`.
- **Repository protocols**: `ShellExecuting`, `BackupServicing`,
  `PermissionChecking`, `SettingsStoring`, `HardeningApplying`,
  `SecurityAuditing`, `MDMGenerating`, `UpdateChecking`. These are the
  contract Data must implement.
- **Use cases**: thin pieces of orchestration that ViewModels call.
  `RunSecurityAuditUseCase`, `ApplyHardeningUseCase`,
  `CheckForUpdatesUseCase`, etc.
- **AppSettings.decodeWithMigration**: schema-versioned read path.
  Adding a non-additive field means bumping `currentSchemaVersion` and
  inserting a migration step in `migrationStep(from:)`.

### DomainTesting

Library target inside the Domain package. Exports shared fakes
(`InMemorySettingsStore`, `StubAuditor`, `StubPermissionService`,
`StubHardener`, `StubBackupService`, `StubMDMGenerator`). Tests in
every other package import `DomainTesting` instead of redeclaring
their own.

### Data

The only layer that may import `Foundation.Process`, `URLSession`,
`UserDefaults`, `FileManager`. Each protocol from Domain has one
concrete `Default…` implementation here:

- `DefaultShellExecutionService` — `Process` + serial-fenced
  `readabilityHandler` for streaming, `osascript` for elevation
- `DefaultBackupService` — parses `/var/backups/macos_hardening`,
  delegates restores via `BackupServicing.restoreStreaming`, refuses
  to purge paths outside the configured backup root
- `DefaultPermissionService` — checks admin group, FDA via a `/var/log`
  probe, script tree integrity
- `UserDefaultsSettingsStore` — single JSON blob under
  `io.opsek.ossecurity.gui.settings`, runs `AppSettings.decodeWithMigration`
  on load
- `DefaultSecurityAuditService` — parses `main.sh --checks` output
- `DefaultHardeningService` — drives `main.sh` for both profile-based
  and per-module applies
- `DefaultMDMGenerationService` — runs `main.sh --generate-mdm` and
  finds the resulting `.mobileconfig`
- `GitHubReleaseUpdateService` — hits `api.github.com` for the latest
  release

### DesignSystem

OPSEK brand: dark surface, red accent, three typography sizes, the
`PrimaryButton` / `DangerButton` / `LockedFeatureButton` /
`StatusBadge` / `LockedFeatureSheet` components. Nothing here depends
on anything except SwiftUI itself.

### Localization

String Catalog (`Localizable.xcstrings`) with English source language.
`L.*` provides type-safe access via `LocalizedStringResource`.
`LocalizedKeyRegistry` lists every key in code so a unit test guards
against the catalog drifting from the call sites.

### Features

One library per feature, all peer-equal — none imports another.
Shared UI (LiveLogView, ApplyConfirmationSheet) lives in
`SharedFeatureUI`. Each feature owns a `ViewModel` (MVVM,
`@MainActor`, `ObservableObject`) plus its SwiftUI views.

The Onboarding feature is the only one that ships without any
DesignSystem inheritance restrictions — it has to look like a
"system" experience.

### App target

The composition root. `AppDependencyContainer` instantiates concretes,
wires them into use cases, and exposes factories the views call.
`RootView` is a `NavigationSplitView` that hosts the six features +
the persistent permission banners.

## Streaming logs

Hot path. `Process.readabilityHandler` chunks flow through:

1. `DefaultShellExecutionService.stream(...)` — `AsyncThrowingStream`,
   serial-fenced so the termination drain cannot race with the last
   reads
2. `ApplyHardeningUseCase` / `RestoreSnapshotUseCase` /
   `ApplyCustomModulesUseCase` — Domain wrappers, no logic of their own
3. ViewModel — ingests each chunk into a `LogBuffer` (line-buffered,
   bounded at 5000 lines), republishes `applyLog: [LogLine]` only when
   complete lines flush
4. `LiveLogView` — `LazyVStack` over `[LogLine]` with stable
   monotonic IDs so SwiftUI actually reuses rows

Earlier iteration accumulated a `String` and re-rendered the whole log
on every chunk — that gave O(N²) string growth and defeated `LazyVStack`
reuse. The current shape keeps a 2000-line Paranoid run under
~50 ms total UI work end-to-end.

## Elevation

There is one elevation chokepoint:

```
ScriptInvocation(elevated: true)
        ↓
DefaultShellExecutionService.effectiveProcess
        ↓
OsascriptEscaper.buildAdminInvocation
        ↓
/usr/bin/osascript -e 'do shell script "/usr/bin/env PATH=... /bin/sh -c <posix-quoted>" with administrator privileges'
```

`OsascriptEscaper.posixQuote` is the bottom of the trust chain. Any
new code that injects user-controlled strings into a shell command
**must** go through `joinShellCommand` so each argument gets posix-quoted
individually. Direct string concatenation is forbidden — see
`SECURITY_MODEL.md`.

## Settings persistence

JSON blob under one UserDefaults key. The blob carries
`schemaVersion`. Reads go through `AppSettings.decodeWithMigration`:

- Missing `schemaVersion` → treated as v0, patched forward
- Equal to current → straight decode
- Older → apply each `migrationStep(from:)` in turn
- Newer than current → return defaults and **do not overwrite**
  the persisted blob (so downgrading does not lose the user's prefs)

All saves run through ViewModel `do/catch` blocks; failures are
logged via `AppLogger(category: .settings)` and surfaced to the user
through a `lastPersistError` banner on the Settings screen.

## Backups & snapshots

The shell scripts already produce snapshots under
`/var/backups/macos_hardening/backup_YYYYMMDD_HHMMSS/` and emit a
sibling `rollback_hardening_<ts>.sh`. The GUI only reads, restores
(by handing the rollback script back to `osascript admin`), and
purges. Purge invocation goes through `acceptablePurgeCandidates`,
which rejects:

- `/`
- Paths whose standardized form does not start with `<backupRoot>/`
- Prefix cousins (`<backupRoot>XYZ/...`)
- Parent escapes (`<backupRoot>/../../etc`)

## Concurrency

- All ViewModels are `@MainActor` `ObservableObject`. ViewModel
  methods are `async` and the SwiftUI body never blocks.
- `AsyncStream` / `AsyncThrowingStream` everywhere streaming is
  involved. No Combine outside of legacy bits flagged in the review.
- Long-running cross-feature state lives on `AppState`, hoisted into
  the composition root so feature ViewModels do not re-fetch.

## Adding a feature

1. Create `Packages/Features/Sources/NewFeature/`
2. Add the target + library product in `Packages/Features/Package.swift`
3. Define `NewFeatureViewModel` (Domain use cases via injection)
4. Define `NewFeatureView` (DesignSystem components, Localization keys)
5. Wire it into `AppDependencyContainer` and `RootView`
6. Add a `NewFeatureTests` target depending on
   `.product(name: "DomainTesting", package: "Domain")`

That's the whole flow. No existing feature has to change. If your
new feature needs a new repository protocol, add it in
`Packages/Domain/Sources/Domain/Repositories/` and the `Default…`
implementation in `Packages/Data/Sources/Data/…/`.

## What lives where (cheatsheet)

| If you're touching… | Look in… |
|---|---|
| The admin shell chain | `Packages/Data/Sources/Data/Shell/OsascriptEscaper.swift` |
| Snapshot parsing | `Packages/Data/Sources/Data/Backup/DefaultBackupService.swift` |
| Audit output parsing | `Packages/Data/Sources/Data/SecurityAudit/ChecksOutputParser.swift` |
| Settings shape | `Packages/Domain/Sources/Domain/Entities/AppSettings.swift` + `AppSettingsMigration.swift` |
| Log display | `Packages/Features/Sources/SharedFeatureUI/LogBuffer.swift` + `Components/LiveLogView.swift` |
| Apply modal | `Packages/Features/Sources/SharedFeatureUI/Components/ApplyConfirmationSheet.swift` |
| OPSEK colors / typography | `Packages/DesignSystem/Sources/DesignSystem/Tokens/` |
| UI strings | `Packages/Localization/Sources/Localization/Resources/Localizable.xcstrings` + `LocalizedKeys.swift` |
| DMG pipeline | `Tools/package-dmg.sh` |
| CI | `../../.github/workflows/build-dmg.yml` |
