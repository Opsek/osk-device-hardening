# Contributing

This document is the working agreement for the `macos/GUI/` subtree.
The repository's `linux/`, `windows/` and `macos/` (top-level) areas
have their own conventions — this file only applies here.

## Hard rules

1. **Never modify the shell scripts under `../../macos/`** (other
   than the GUI subtree itself). Those scripts are audited by Sigma
   Prime and Coinspect. The GUI drives them via subprocess and is
   not permitted to alter their behaviour. If you need a new
   behaviour from a script, propose the change against the script
   first as its own PR, get it audited or at least reviewed, and
   only then update the GUI to call the new flag/function.
2. **Comments and code identifiers are English-only.** Localized
   text lives in `Localizable.xcstrings`.
3. **Commits must be authored by `lepotekil <…@users.noreply.github.com>`**
   (the GitHub noreply email; no real address). No mention of LLMs,
   Claude or any AI in commit messages, code, or docs.
4. **No `git push --force` on shared branches.** No `git rebase -i`
   on commits already pushed.
5. **Never write strings literally in SwiftUI views.** Use `L.*` from
   the Localization package. A grep-based build step is planned to
   enforce this; until then, code review is the gate.

## Commit format

```
type(scope): short imperative title

- Bullet body explaining the why
- Reference the review finding ID when fixing one (S-C1, F1, …)
- One bullet per logical change inside the commit
```

`type` is one of: `feat`, `fix`, `refactor`, `test`, `docs`, `chore`,
`ci`, `perf`, `style`. `scope` matches the package or area (`domain`,
`data`, `features`, `app`, `tools`, `build-dmg`, etc.). Titles stay
under ~70 chars; the bullets carry the detail.

Example:

```
fix(data): drain readabilityHandler tail before finishing stream

- stream(_:) used to call continuation.finish() directly from
  terminationHandler, racing with whichever readabilityHandler chunk
  Foundation's internal queue still had pending. Short runs (~50
  lines) reliably lost the final 1-2 lines because those chunks
  landed after finish()
- New serial pipeQueue serialises every yield and the final drain.
- StreamFinishFlag class wraps the boolean so the queue-local read
  in each readabilityHandler bail-out is unambiguous
- New testStreamShortRunDoesNotTruncateTail runs 20 short cycles of
  50 echoed lines and asserts every line is delivered; reliably
  surfaces the race before the fix and stays green after
```

## Tests

Adding code without a test is allowed for UI tweaks and renames.
Anything that changes behaviour requires either a new test or a
modified one. The bar for the security-critical layers is higher:

- **`Packages/Data/Sources/Data/Shell/`** — any change must add
  adversarial-argv coverage if it affects how commands are built.
- **`Packages/Data/Sources/Data/Backup/`** — any change to
  `deleteSnapshots` requires extending the `acceptablePurgeCandidates`
  matrix or the streaming/restore behaviour tests.
- **`Packages/Domain/Sources/Domain/Entities/AppSettings*.swift`** —
  any new field bumps `currentSchemaVersion` and adds a migration
  step + the corresponding test.

Run the full suite before opening a PR:

```bash
cd macos/GUI
for pkg in Core Domain Data DesignSystem Localization Features; do
    (cd Packages/$pkg && swift test) || exit 1
done
```

CI runs the same on every push and PR.

## Test fakes

If you need a new fake (`Stub…`, `InMemory…`) for a Domain
repository protocol, add it to
`Packages/Domain/Sources/DomainTesting/Stubs.swift` (or a sibling
file). Do **not** add a private copy to a test file — that's the
duplication we just deleted.

## Branching

- Active development happens on `dev-lepotekil`.
- `main` carries shippable commits.
- Tags `v*.*.*` on `main` trigger the signed + notarized DMG build.

## Reviewing

The current review baseline is the report at `.full-review/`
(present in the working tree, not committed). When in doubt about
whether a change needs review, ask: "would this affect anything in
the Critical or High lists?" If yes, slow down and pair-review.

## What not to do

These are direct failures from prior iterations; don't repeat them:

- Adding feature flags or backwards-compat shims for code paths that
  ship in the same release. Just change the code.
- Catching errors only to log them away with `try?`. Either propagate
  the error so the UI can surface it, or document inline why losing it
  is acceptable.
- Writing AppLogger calls with user-input substitution while every
  message still uses `.public` privacy. Until Sprint 2 lands the
  `.private` audit, every new log line you add needs to be reviewed
  for content that could leak.
- Hardcoding paths under `/Users/<name>/...` anywhere that compiles
  into the release binary. The CI gate will catch it, but it slows
  the build pipeline for everyone.
- Adding `#if DEBUG` blocks to silence warnings or skip work in
  release. The only legitimate use today is `ScriptLocator.devFallback`
  — see why in `SECURITY_MODEL.md`.

## Documentation

If you change shape (new public type, new flag, new file the build
pipeline produces) and it does not fit naturally inside a code
comment, update one of:

- `README.md` — onboarding, build commands, layout overview
- `ARCHITECTURE.md` — layer rules, dependency graph, log pipeline,
  elevation chokepoint
- `SECURITY_MODEL.md` — anything that touches trust boundaries
- `CHANGELOG.md` — every user-visible change in a release goes here

PR descriptions should reference the doc updates ("doc updated to
mention X").
