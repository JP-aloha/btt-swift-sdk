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
| `no_print_in_sdk` | `print` / `debugPrint` / `NSLog` in SDK code (session IDs and screen names leaking to the host app's console) |
| `weak_hash` | MD5 / SHA-1 |

Other rules are style warnings: shown on the PR, don't fail it.

## SwiftLint baseline

`swiftlint-baseline.json` holds the violations that existed when scanning was added (2,773: 111 errors, 2,662 warnings). They are not reported; only new ones are. SwiftLint matches by file, rule and line text, so moving code doesn't re-report it, but editing a baselined line does — fix it when you touch it.

### Fixed instead of baselined

- `force_cast` in `Offline/PayloadCache.swift` (could crash the host app while reading the offline cache size).
- 6 `print`/`NSLog` calls in SDK code (two printed the session ID to the host app's console).

### Baselined, with reasons

| Rule | Count | Where | Reason |
|---|---:|---|---|
| `identifier_name` | 84 | Sources, Tests | Style, not security. Many are **public API** (`NetworkType.Wifi`, `_5G`, `ScreenType.SwiftUI`, `BT_ErrorType` cases, `Constants.*`) or keys mirrored in the C/Obj-C crash payload (`sig_code`, `btt_session_id`, ...). Renaming breaks host apps, Obj-C/React Native callers and the crash payload format. The rest are short math names (`x`, `y`, `a`, `b`). |
| `type_name` | 1 | `Models/CrashReport.swift` (`BT_ErrorType`) | Same: public type used by the crash payload. |
| `force_cast` | 12 | Tests only | Test code; a failed cast fails the test, never ships. |
| `force_try` | 1 | Tests only | Same. |
| `empty_count` | 6 | Sources | Style/perf (`count == 0` vs `isEmpty`). No security impact. |
| `shorthand_operator` | 3 | Sources | Style (`a = a + b`). No security impact. |
| `file_length`, `type_body_length` | 1 each | `BlueTriangle.swift` | The static facade is large by design. Splitting it is a refactor, out of scope. |
| `cyclomatic_complexity` | 1 | `Models/NativeAppProperties.swift` | Encoding switch; complex but not risky. Refactor separately. |
| `function_parameter_count` | 1 | `MetricKitWatchDog+Upload.swift` | Internal upload helper. Refactor separately. |
| Warnings (47 rules) | 2,662 | Sources, Tests | Style only (whitespace, colons, line length, ...). Fix opportunistically. |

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
