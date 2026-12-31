# Security scanning baseline

How the iOS SDK is scanned, and why existing findings are accepted. Workflow: `.github/workflows/security.yml`.

## What runs

| Check | When | Fails the PR on |
|---|---|---|
| **SwiftLint** 0.65.1 (`.swiftlint.yml`) | Every PR to `master`, push to `master`, weekly (Mon 06:00 UTC), manual | Any **new** error-severity violation |
| **CodeQL** Swift, `security-extended` queries | Same | New **high or critical** alerts (via repo ruleset, see below). Results are in **Security → Code scanning**. |

Lint covers `Sources/` and `Tests/`. `Examples/` (demo apps, not shipped) is excluded.

### Security lint rules (errors)

| Rule | Catches |
|---|---|
| `force_cast`, `force_try` | Crashes inside the host app |
| `insecure_http_url` | `"http://` URLs in SDK code (unencrypted traffic) |
| `no_print_in_sdk` | `print` / `debugPrint` / `NSLog` in SDK code (writes straight to the host app's console, bypassing the SDK's logging settings) |
| `weak_hash` | MD5 / SHA-1 |

Other rules are style warnings: shown on the PR, don't fail it. `type_body_length` is turned off: the `BlueTriangle` facade is one large class by design, and class length is not a security check. `file_length` is off for `BlueTriangle.swift` only (`swiftlint:disable file_length` at the top), for the same reason; otherwise every line added to the facade would fail lint.

Naming rules for new code (minimum 3 characters, descriptive names) are in `AGENTS.md` at the repo root.

### Supply chain

- SwiftLint is downloaded at a pinned version and checked against its SHA-256 (`SWIFTLINT_SHA256`); the job stops if it doesn't match. When bumping `SWIFTLINT_VERSION`, take the new checksum from the release's `portable_swiftlint.zip` and regenerate the baseline.
- Every external GitHub Action in every workflow is pinned to a full commit ID, not a tag, so a moved or hijacked tag can't change what runs. Dependabot (`.github/dependabot.yml`) opens weekly PRs to update them.

## SwiftLint baseline

`swiftlint-baseline.json` holds the violations that existed when scanning was added (2,662: 31 errors, 2,631 warnings). They are not reported; only new ones are. SwiftLint matches by file, rule and line text, so moving code doesn't re-report it, but editing a baselined line does — fix it when you touch it.

### Fixed instead of baselined

- `force_cast` in `Offline/PayloadCache.swift` (could crash the host app while reading the offline cache size).
- 6 `print`/`NSLog` calls in SDK code. The two that print the session ID (`LaunchTimeReporter`, `AppInstallReporter`) are kept for debugging: they go through the SDK logger instead of `print`, inside `#if DEBUG`, so they appear in Debug builds only and are not compiled into release builds.
- Short and non-Swift-style names renamed to descriptive lowerCamelCase names (`a`, `vc`, `ts`, `x`/`y`, `to`, `i`, `_5G`, `Wifi`, `sig_code`, `BT_ErrorType`, `LAUNCH_TIME_PAGE_GROUP`, …).
- **What the server receives is unchanged.** Where the name was also the value sent, the old value is kept as the raw value or `CodingKey` (`case xPosition = "x"`, `case toVersion = "to"`, `case index = "i"`, `case nativeAppCrash = "NativeAppCrash"`, `case sigCode = "sig_code"`, …). Strings built from `description` (network type, app type) were not touched. Verified by encoding each payload before and after.

### Baselined, with reasons

| Rule | Count | Where | Reason |
|---|---:|---|---|
| `identifier_name` | 7 | Sources | **Public API only**: `ScreenType.SwiftUI`, `.Manual`, `.ReactNative`, `RunLoopEvent.TaskStart`, `.TaskFinish` and `_stdlib_demangleName` (public, named after the Swift runtime symbol). Renaming them breaks host apps and Obj-C/React Native callers. Every other name was renamed; see "Fixed" above. |
| `type_name` | 1 | `Models/CrashReport.swift` (`BT_ErrorType`) | Same: public type used by the crash payload. |
| `force_cast` | 12 | Tests only | Test code; a failed cast fails the test, never ships. |
| `force_try` | 1 | Tests only | Same. |
| `empty_count` | 6 | Sources | Style/perf (`count == 0` vs `isEmpty`). No security impact. |
| `shorthand_operator` | 3 | Sources | Style (`a = a + b`). No security impact. |
| `cyclomatic_complexity` | 1 | `Models/NativeAppProperties.swift` | Encoding switch; complex but not risky. Refactor separately. |
| `function_parameter_count` | 1 | `MetricKitWatchDog+Upload.swift` | Internal upload helper. Refactor separately. |
| Warnings (46 rules) | 2,634 | Sources, Tests | Style only (whitespace, colons, line length, ...). Fix opportunistically. |

### Regenerating the baseline

Only when bumping SwiftLint or deliberately accepting a finding (add a row above with the reason):

```bash
swiftlint lint --quiet --write-baseline .github/security/swiftlint-baseline.json
```

Use the version in `SWIFTLINT_VERSION` in the workflow. Never regenerate just to make a PR pass.

## CodeQL baseline

Existing CodeQL alerts are triaged in **Security → Code scanning**. An alert that is not fixed is dismissed there ("False positive" / "Used in tests" / "Won't fix") **with a comment giving the reason**; that dismissal is the baseline record. List any won't-fix alerts below:

| Alert | Reason |
|---|---|
| _(none yet — fill in after the first run on `master`)_ | |

## Repo settings (admin, one-time)

These can't be set from code. On the upstream repo, **Settings → Rules → Rulesets** → ruleset for `master`:

1. **Require status checks to pass** → add `SwiftLint` and `CodeQL (Swift)`.
2. **Require code scanning results** → tool `CodeQL`, alerts threshold **Errors**, security alerts threshold **High or higher**. New high/critical alerts then block the merge.
3. Make sure **Code security → Code scanning** is enabled (default setup must be **off**, since this workflow is the advanced setup).
