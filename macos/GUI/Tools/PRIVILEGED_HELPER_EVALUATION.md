# Privileged Helper (SMAppService) — evaluation

Phase 4 keeps the current `osascript "do shell script ... with administrator privileges"` model for every elevated call. This note captures the trade-offs of migrating to an `SMAppService`-installed XPC helper so the decision can be revisited with context rather than re-derived from scratch.

## Current model: osascript admin

- **One auth prompt per elevated call.** macOS caches the credential for ~5 minutes by default, so back-to-back calls (audit → apply → restore) usually only prompt once. Multi-minute sessions rarely prompt more than two or three times.
- **Zero extra build / packaging work.** No helper bundle to sign or notarize, no embedded plist, no XPC protocol to maintain.
- **No persistent privileged process.** Each elevated invocation is short-lived. Nothing keeps running as root between calls.
- **Native auth dialog.** Apple-supplied UI, Touch ID accepted on hardware that supports it. Users instantly understand what's happening.
- **Compatible with both dev and release builds.** Works identically when launched from Xcode and from a notarized DMG.

## Alternative: SMAppService-installed privileged helper

- **One auth event for the session.** The helper is registered once via System Settings > Login Items, then receives signed XPC messages from the app without further prompts.
- **Significantly more setup.** Required artefacts: a separate Mach-O helper binary, an `Info.plist` declaring `SMAuthorizedClients`, the app's `Info.plist` declaring the helper as a `SMPrivilegedExecutables`-style dependency, a Mach service name, a versioned XPC protocol, an entitlements file for the helper.
- **Code-signing constraints.** Both app and helper must be signed by the same Developer ID team and both must be notarized. Re-signing in CI requires propagating the cert + private key plus the notary credentials securely.
- **Long-lived root process.** A privileged daemon stays loaded between sessions. Any vulnerability in the helper or its XPC protocol becomes a permanent privilege-escalation surface — for an audit-reviewed security tool this changes the threat model.
- **Reversal is harder.** The user has to uninstall the helper via System Settings; we can't just delete the .app.

## Recommendation

**Keep `osascript admin`.** The single-prompt-per-cache-window UX has not been a complaint, and the extra surface area of a persistent privileged helper outweighs the convenience saved.

Revisit the decision when **any** of the following becomes true:
- Real-time monitoring (Phase 4+ "drift detection") requires a daemon running between sessions.
- The auth prompt frequency becomes a documented blocker (>2 prompts per workflow on average, from real user feedback, not assumption).
- A specific workflow requires holding root for longer than osascript's ~5-minute window (eg. a multi-step rollback that pauses for user input mid-flow).

Until then, the simpler model is the safer one for an audit-reviewed security tool.
