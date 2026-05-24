# Security model

This is a security tool that asks the user to grant admin privileges
and then runs arbitrary shell commands. The code that crosses that
boundary is small but unforgiving. This document is the audit checklist
for anything that touches it.

## Trust boundaries

```
┌─────────────────────────────────────────────────────┐
│                User-facing UI                        │
│  (SwiftUI views, ViewModels, settings persistence)   │
│                                                      │
│  Trust level: untrusted-by-default                   │
│   • Setting values come from UserDefaults            │
│   • UI text comes from String Catalog                │
│   • Network responses come from api.github.com       │
└────────────────────┬────────────────────────────────┘
                     │ ScriptInvocation (Domain entity)
                     ▼
┌─────────────────────────────────────────────────────┐
│         DefaultShellExecutionService                 │
│                                                      │
│  Trust level: privileged execution                   │
│   • Wraps invocation in osascript admin elevation    │
│   • Bottom of the trust chain                        │
└────────────────────┬────────────────────────────────┘
                     │ /usr/bin/osascript -e <script>
                     ▼
┌─────────────────────────────────────────────────────┐
│              osascript / /bin/sh -c                  │
│                                                      │
│  Trust level: root after auth prompt                 │
└────────────────────┬────────────────────────────────┘
                     │
                     ▼
┌─────────────────────────────────────────────────────┐
│  macos/main.sh + utils/*.sh + modules/*.sh          │
│  (audit-reviewed by Sigma Prime + Coinspect)         │
└─────────────────────────────────────────────────────┘
```

The contract: the **only** thing that should ever cross the elevation
boundary is a `ScriptInvocation` whose `executable` and `arguments`
are constructed from a hardcoded set of script paths plus enums
defined in Domain. Strings coming from UI controls (text fields, file
pickers) are never legal here.

## The osascript chain

`OsascriptEscaper.buildAdminInvocation` is the bottom of the trust
chain. Its job is to take a posix shell command and wrap it for
`/usr/bin/osascript -e 'do shell script "..." with administrator privileges'`.

The wrap shape is:

```
/usr/bin/env PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin /bin/sh -c <posix-quoted-cmd>
```

Three layers of quoting:

1. `OsascriptEscaper.posixQuote` wraps each argv element in single
   quotes, escaping embedded single quotes via `'\''`.
2. `OsascriptEscaper.posixQuote(joinedShellCommand)` quotes the whole
   joined command as a single argument to `/bin/sh -c`. This is the
   line of defense that makes the chain safe: even if the joined
   command contained shell metacharacters, they live inside the sh -c
   argument and cannot influence the outer `env` / `sh` invocation.
3. `OsascriptEscaper.escape` doubles backslashes and quotes for the
   AppleScript string literal.

**Rules for changes**:

- Never use string concatenation to build a command. Always go through
  `joinShellCommand(executable:arguments:)`.
- Never let a raw user-supplied string (settings override URL, file
  picker result, etc.) into the chain without validation in Domain
  first. `scriptPathOverride` and `backupRootOverride` are the two
  fields most likely to violate this — both must be validated as
  existing files / directories before they reach `ScriptInvocation`.
- The `executable` of `ScriptInvocation` must be one of: a path inside
  `macos/`, `/bin/rm` (with `-rf --` argv only), `/bin/bash`, or
  `/usr/bin/id`. Adding a new privileged executable requires updating
  this document.
- New adversarial cases land in `OsascriptEscaperTests` ("Adversarial
  argv tests" section). Every shell metacharacter introduced as an
  attack vector gets its own test.

## Snapshot deletion

`DefaultBackupService.deleteSnapshots` invokes `/bin/rm -rf --` on
snapshot directories. Two safety layers guard against deleting the
wrong thing:

1. **`acceptablePurgeCandidates`** — static helper, exhaustively
   tested. Rejects:
   - `/` and empty paths
   - Paths whose `standardizedFileURL.path` does not have
     `<backupRoot>/` as a strict prefix (with trailing slash, so
     `macos_hardeningXYZ/` does not match `macos_hardening/`)
   - Parent-escape sequences (`../../../etc`) that resolve outside
     the root
2. **Argv handoff** — paths are passed as separate argv elements to
   `/bin/rm`, never concatenated into a shell command string. The
   `--` sentinel guarantees a path starting with `-` is treated as a
   positional argument.

To purge a different tree (eg. user-configurable `backupRootOverride`),
construct the `DefaultBackupService` with that URL — the safety
filter recomputes against the new root on each call.

## Permissions probed at launch

- **Admin group membership**: parsed from `id -Gn`. Falls back
  conservatively to "denied" if parsing fails.
- **Full Disk Access**: probes `/var/log/install.log`. Today required
  for log reads; Sprint 2 plans to drop this requirement by routing
  log reads through the existing osascript admin chain instead.
- **Script tree integrity**: verifies `main.sh`, `utils/`,
  `modules/cis/`, `modules/internals/` exist where `ScriptLocator`
  expects them.

Each requirement maps to a `PermissionRemediation` that drives the
sheet copy and the `Open System Settings` deep link. **macOS 26**
deprecated several deep-link URL schemes used by the remediation copy;
the on-disk text says "click +" — this is stale on macOS 26 and is
tracked for Sprint 2.

## Settings persistence

UserDefaults under `io.opsek.ossecurity.gui.settings`. Schema versioned
via `AppSettings.schemaVersion`. Migration rules:

- Reads run through `AppSettings.decodeWithMigration`
- Future-version blobs are NOT overwritten on fallback — a downgrade
  must not lose preferences
- All saves are wrapped in `do/catch` with logged errors; the
  Settings screen surfaces failures via a red banner

What we **don't** persist: anything that could leak privileged state.
No script paths inside the JSON other than user-configured overrides,
no credentials, no captured shell output.

## Network

`GitHubReleaseUpdateService` is the only network call the app makes.
It hits `https://api.github.com/repos/Opsek/OSs-security/releases/latest`
over `URLSession.shared` with a default 60-second timeout. No POST,
no auth. Telemetry is OFF by default and has no remote endpoint.

## Logging

`AppLogger` wraps `os.Logger` (subsystem `io.opsek.ossecurity`).
**Every message is currently logged with `.public` privacy** — that
means user-controlled strings (script paths, error messages
containing user input) end up in the unified log readable by anyone
on the machine.

This is acceptable for the current release because:
- The app never logs settings values or pasted commands
- All logged strings come from in-app constants or system error
  descriptions

Sprint 2 will introduce `.private` privacy for fields known to contain
user input, but right now the bar is "audit every `logger.<level>(...)`
call site when adding new logged data".

## Codesigning + notarization

The release pipeline (`Tools/package-dmg.sh`) gates every privileged
step behind env vars:

- `DEVELOPER_ID_APPLICATION` / `DEVELOPMENT_TEAM` → codesign
- `NOTARY_APPLE_ID` / `NOTARY_TEAM_ID` / `NOTARY_PASSWORD` →
  `xcrun notarytool`

CI (`.github/workflows/build-dmg.yml`) verifies the imported
certificate's CN matches `APPLE_DEVELOPER_ID_APPLICATION` before any
build runs, and the artefact suffix changes to `-unsigned-UNTRUSTED`
when the signing keys are not available (eg. PR builds).

A `strings | grep '^/Users/<name>'` gate after export rejects any
release Mach-O that embeds a developer absolute path. With
`ScriptLocator.devFallback` guarded by `#if DEBUG`, this gate must
stay green for every release.

## Known limitations

These are explicit, ranked, and tracked:

1. **Temp-wrapper TOCTOU**: per-module applies write a temporary
   wrapper script under `/tmp/ossec-*.sh`, mode 0755, then exec it as
   root. A same-user attacker could in principle swap the content
   between write and exec. Mitigation under design — see Sprint 2.
2. **FDA still required**: ought to be eliminated by routing log reads
   through `osascript admin`. Tracked.
3. **macOS Settings deep links on macOS 26**: copy is stale (mentions
   "+" button). Visual only — copy needs updating, the URL scheme
   itself still works.
4. **No SHA-256 self-attestation of `main.sh`** at launch. We trust the
   script tree because it was audited; we do not yet verify the
   on-disk bytes match the audited version. Tracked for Sprint 2.

## How to report a vulnerability

Email `security@opsek.io`. Do NOT open a public GitHub issue.
