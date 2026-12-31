# AGENTS.md

Rules for AI coding agents (and people) changing this repo. CI runs SwiftLint (`.swiftlint.yml`) and CodeQL on every PR; see `.github/security/BASELINE.md`.

## Naming

- **Names are at least 3 characters.** No `x`, `y`, `a`, `b`, `i`, `s`, `t`, `p`, `vc`, `ts`, `cn`, … — not for variables, parameters, loop variables, closure parameters or enum cases. This includes test code.
- **Names say what the value is.** `xPosition`, `lhsSnapshot`, `intervalStart`, `viewController`, `timestampMillis`, `frameIndex`, `purchase`, `customNumbers`.
  - Loop variables: name the item (`for timer in timers`, `for (index, frame) in frames.enumerated()`), not `i` / `t`.
  - Comparisons: `lhsSnapshot` / `rhsSnapshot`, or `first` / `second` — not `a` / `b`.
- **At most 40 characters**, lowerCamelCase for variables, functions and enum cases, UpperCamelCase for types.
- Only `id` and `os` are allowed short names (excluded in `.swiftlint.yml`).

### Don't break the API or the payload when renaming

- **Public API** (`public`/`open`, `@objc`, anything React Native or Obj-C calls): don't rename. To get a better internal name, keep the external label: `func unregisterObserver(o observing: Observing)`.
- **Never change what the server receives.** Keys in `Codable` types, `CodingKey` enums, breadcrumb keys (`BreadcrumbKeys`) and crash payload fields (`CrashStackTraceReport`, `sig_code`, …) must keep the exact same JSON key.
  - Give it a clear Swift name and keep the server value as the raw value or `CodingKey`: `case xPosition = "x"`, `case toVersion = "to"`, `case nativeAppCrash = "NativeAppCrash"`, `case sigCode = "sig_code"`.
  - A case without a raw value sends its own name — add the old name as the raw value before renaming it.
  - Check the JSON before and after: the encoded keys and values must be identical.

## Source code

- **Never let the SDK crash the host app.** Public entry points handle errors (`do/catch`, optional returns); log through the SDK logger instead of `assert`/`fatalError` in production paths.
- **Closures:** always use an explicit capture list when capturing `self`; for closures the SDK stores or runs later, use `[weak self]` + `guard let self`.
- **Access:** default to `internal`; make something `public` only on purpose. Prefer `private` over `fileprivate`. Mark classes `final` unless they are meant to be subclassed.
- **Public API:** don't remove or rename public symbols (or `@objc` names) without deprecating them first with a migration note. New public API that Obj-C / React Native uses needs `@objc`, and `ObjcCompatibilityTests` must keep passing.
- **Thread safety:** assume public methods are called from any queue. Shared state is guarded by `NSLock`, which is not reentrant — never call a method that takes the same lock from inside `lock.sync`.
- **Main thread:** never do synchronous work on the main thread in production paths. Callbacks to the host app / React Native are delivered with `DispatchQueue.main.async`.
- **Comments** explain *why* (workarounds, gotchas), not what the code visibly does. Public API has doc comments.

## Tests

- Tests live in `Tests/BlueTriangleTests/`; reuse the mocks in `Tests/BlueTriangleTests/Mocks/` instead of ad hoc stubs.
- Name new tests `test<Function>_when<Condition>_should<Expected>()`.
- Structure each test with Arrange / Act / Assert sections:
  ```swift
  func testEndTimer_whenTimerStarted_shouldSendRequest() {
      // -- Arrange --
      var sentRequests: [Request] = []
      BlueTriangle.reconfigure(uploader: UploaderMock(onSend: { sentRequests.append($0) }))
      let timer = BlueTriangle.startTimer(page: Page(pageName: "Home"))

      // -- Act --
      BlueTriangle.endTimer(timer)

      // -- Assert --
      XCTAssertEqual(sentRequests.count, 1)
  }
  ```
- Use specific assertions (`XCTAssertEqual`, `XCTAssertNil`, `XCTAssertTrue`) instead of a bare `XCTAssert`, and `XCTUnwrap` instead of force-unwrapping or `if let` around assertions.
- To reproduce a bug, write the narrowest failing test first, confirm it fails for the expected reason, then fix the code.

## Security (these fail CI)

- No `print`, `debugPrint` or `NSLog` in `Sources/` — use the SDK logger (`logger.debug(...)`), which follows the SDK's logging settings. Debug-only output such as the session ID goes inside `#if DEBUG` so it never ships in a release build; never log user data, passwords or secrets.
- No `http://` URLs — `https://` only.
- No MD5 / SHA-1 (`Insecure.MD5`, `CC_MD5`, …) — SHA-256 or better.
- No force cast (`as!`) or force try (`try!`) — use `as?` / `try?` / `do-catch`.
- Don't store sensitive values in `UserDefaults` in plain text, and don't send them over plain HTTP (CodeQL flags both).

## CI workflows

- Use external GitHub Actions only by **full commit ID** with the version as a comment, never by tag: `uses: actions/checkout@fbc6f3992d24b796d5a048ff273f7fcc4a7b6c09 # v5.1.0`. Dependabot (`.github/dependabot.yml`) updates them.
- Check the SHA-256 of any tool the workflow downloads before running it (see `SWIFTLINT_SHA256` in `security.yml`).
- **Untrusted input** (PR titles, branch names, `workflow_dispatch` inputs, issue text): pass it through the step's `env:` and read it as `"$VAR"` in `run:` — never put `${{ ... }}` straight into a `run:` script.
  ```yaml
  - run: echo "Title: $PR_TITLE"
    env:
      PR_TITLE: ${{ github.event.pull_request.title }}
  ```
- **Concurrency:** cancel in-progress runs only for pull requests, so runs on `master` and scheduled runs always finish:
  ```yaml
  concurrency:
    group: ${{ github.workflow }}-${{ github.ref }}
    cancel-in-progress: ${{ github.event_name == 'pull_request' }}
  ```
- Give jobs only the `permissions:` they need (default `contents: read`).
- Known exception: the release actions in `.github/actions/` put `${{ inputs.* }}` directly in `run:`. Their inputs are a fixed choice (patch/minor/major) and paths set in `release.yml`, and only maintainers can start a release. Move them to `env:` when those scripts are next changed.

## Lint baseline

- Run before pushing: `swiftlint lint --baseline .github/security/swiftlint-baseline.json` — it must report nothing.
- Don't regenerate the baseline to make a new violation pass; fix the code. Regenerate only when a finding is deliberately accepted, and add the reason to `.github/security/BASELINE.md`.
