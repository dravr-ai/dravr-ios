# Dravr iOS — agent directives

The native Swift companion app for Dravr: an iOS app, a widget extension, a notification service
extension, a notification content extension and a watchOS app. It talks to the Dravr server
(`dravr-ai/dravr-platform`); nothing is ported from the retired React Native app.

Address the owner as **ChefFamille**. We are coworkers: push back with evidence when you think you
are right, and say so when you do not know.

## Facts already decided

These are decisions, not suggestions. Change one only when ChefFamille says so.

| Fact | Value |
|---|---|
| Language | Swift 6 language mode, complete strict concurrency, `swift-tools-version: 6.4` on every package |
| Toolchain | Xcode 27.2 (Swift 6.4), iOS 27.2 SDK |
| Deployment targets | iOS 26.0, watchOS 26.0 |
| Project file | `project.yml` (XcodeGen) is the source of truth. `Dravr.xcodeproj` is generated and git-ignored |
| Code location | Local Swift packages under `Packages/`, one package per layer. App and extension targets stay thin |
| Display name | Dravr |
| App bundle id | `ai.dravr.app` (the App Store record and the server's first-party client pin it) |
| Extension ids | `ai.dravr.app.widgets`, `ai.dravr.app.notification-service`, `ai.dravr.app.notification-content` |
| Watch app id | `ai.dravr.app.watch` |
| App Group | `group.ai.dravr.app` |
| Apple team | `RGDD7MLAK7` |
| URL scheme | `dravr` |
| Servers | Debug builds: `http://127.0.0.1:8081` (a local Pierre server). Release builds: `https://app.dravr.ai` |
| Signing | None on developer Macs or in CI. Every build passes `CODE_SIGNING_ALLOWED=NO` and targets a simulator |
| Distribution | Blocked on the Apple team's App Store Connect key (carnet#1647). There is no TestFlight lane |
| Hooks | `.build` submodule (`dravr-ai/dravr-build-config`), `core.hooksPath=.build/hooks` |
| Local gate | `scripts/ci/pre-push-validate.sh`, the same script CI runs |

## Setup after clone

```bash
git submodule update --init --recursive    # .build: hooks and the limitation register gates
git config core.hooksPath .build/hooks     # never .githooks
brew install xcodegen swiftlint ripgrep jq
xcodegen generate                          # writes Dravr.xcodeproj
```

Port 8081 belongs to the local Pierre server. Never start anything else on it.

## Package manager: Swift Package Manager

SwiftPM is the only package manager. No CocoaPods, no Carthage.

| Task | Command |
|---|---|
| Generate the project | `xcodegen generate` |
| Test one package on the host | `swift test --package-path Packages/<Name> --scratch-path .derived/spm/<Name> --disable-xctest` |
| Build a target for the simulator | `xcodebuild build -project Dravr.xcodeproj -scheme <Scheme> -destination 'generic/platform=iOS Simulator' -derivedDataPath .derived/xcode CODE_SIGNING_ALLOWED=NO` |
| Build the watch app | the same with `-scheme DravrWatch -sdk watchsimulator` in place of `-destination` |
| Everything | `scripts/ci/pre-push-validate.sh` |

- Always pass `-derivedDataPath .derived/xcode` and `--scratch-path .derived/spm/<Name>`. Disk is
  tight; `.derived/` is git-ignored and is the only place build output goes.
- Never download a simulator runtime to make a command pass. The watch app is compiled with
  `-sdk watchsimulator` and is not launched locally.
- A new package is one directory under `Packages/` with its own `Package.swift`, added to
  `packages:` in `project.yml`. Every manifest declares `swift-tools-version: 6.4`,
  `swiftLanguageModes: [.v6]`, `.treatAllWarnings(as: .error)` and the upcoming features
  `DravrFoundation` enables.
- Never add a third-party dependency without discussing it with ChefFamille first.

## File conventions

- Every Swift file starts with exactly these five lines (a `Package.swift` puts them on lines 2-6,
  after the `swift-tools-version` line SwiftPM requires first):

  ```swift
  // ABOUTME: <what this file does>
  // ABOUTME: <the second half of that sentence, or why it exists>
  //
  // SPDX-License-Identifier: MIT OR Apache-2.0
  // Copyright (c) 2026 dravr.ai
  ```

  `scripts/ci/check-file-headers.sh` enforces it. Shell scripts, YAML and xcconfig files carry the
  same ABOUTME and SPDX lines in their own comment syntax.
- No file exceeds **500 lines**, tests included (`scripts/ci/check-file-size.sh`). Past **400**
  lines, extract a focused type before adding more.
- Imports go at the top of the file. Packages use `public import` only for modules whose types
  appear in their public API.
- Comments are evergreen: they describe the code as it is, never how it changed.
- Never name anything `new`, `improved`, `enhanced`, `v2` or similar.

## Swift and Apple platform standards

Follow Apple's current guidance. Where two APIs do the same job, use the newer one.

**SwiftUI and state**

- SwiftUI first. UIKit appears only where the system offers no SwiftUI form (a notification content
  extension's view controller), and then it hosts SwiftUI.
- State uses the Observation framework: `@Observable` models with `@State`, `@Environment` and
  `@Bindable`. No `ObservableObject`, `@Published`, `@StateObject`, `@ObservedObject`,
  `@EnvironmentObject` or Combine.
- Views are small and composable. A view that needs a second screenful of `body` is two views.
- Every view that can render on its own has a `#Preview`.
- Navigation uses `NavigationStack` with value-based destinations. Modals use `.sheet`,
  `.fullScreenCover`, `.confirmationDialog` and `.alert` with system presentation; no custom
  presentation controllers.

**Concurrency**

- Structured concurrency only: `async`/`await`, actors, task groups, `AsyncSequence`. No completion
  handlers in our own API and no `DispatchQueue`, `DispatchGroup`, semaphores or `OperationQueue`.
- App and extension targets are main-actor by default (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`),
  so UI code needs no annotation. Packages are nonisolated by default: annotate UI types
  `@MainActor` and move shared mutable state into an actor.
- Model types are `Sendable` values (structs and enums). A class is `@Observable` UI state or an
  actor-protected resource, never a model.
- A system protocol that exists only in completion-handler form (`TimelineProvider`,
  `UNNotificationServiceExtension`) is implemented as the system declares it, at the boundary, and
  hands off to `async` code immediately.
- Never silence a concurrency diagnostic with `@unchecked Sendable`, `nonisolated(unsafe)` or
  `@preconcurrency` on our own types. Fix the isolation.

**Design: Liquid Glass and system materials**

- Glass is the system's: `glassEffect`, `GlassEffectContainer`, `.buttonStyle(.glass)`, system
  bars, tab bars and sheets. Never a hand-rolled blur, `UIVisualEffectView`, a `Material` background
  standing in for glass, or a custom translucent layer. Reduce Transparency and Increase Contrast
  must fall back by themselves, which only the system implementations do.
- Glass belongs to the navigation and control layer that floats above content, never to the content
  itself.
- Icons are SF Symbols.
- Text uses text styles (`.body`, `.headline`, `.title2`, …) so Dynamic Type applies. No fixed font
  sizes. The one documented exception to the 12 pt floor is the 11 pt size, used only for a time
  inside a message bubble and for watch legends, and written as `.caption2`, which is still a text
  style.
- Layouts must hold at the largest accessibility text sizes.

**Strings, colours, assets**

- Every user-facing string lives in a String Catalog (`.xcstrings`) and is referenced by key. No
  user-facing literal in Swift; `Text(verbatim:)` is for text that arrives from the server or the
  system. Keys are dotted and semantic (`launch.misconfigured.title`), each with a translator
  comment.
- The product ships in `fr` (default), `en`, `es`, `de` and `pt`.
- Colours come from an Asset Catalog. No hex value, `Color(red:green:blue:)` or `UIColor(red:…)`
  in Swift.
- Generated tokens and generated strings are the only source of colours and copy once their
  generators land (carnet#1853). Until then the scaffold's few strings and its one accent colour
  are authored by hand in the targets' catalogs.

**Accessibility**

- Every control has an accessibility label and the right traits. An image-only button always has a
  label; decorative images are hidden from accessibility.
- Headings carry `.isHeader`. Related elements are grouped with `accessibilityElement(children:)`.
- Minimum hit target is 44 × 44 pt.

**System integration**

- System surfaces (widgets with actions, controls, Shortcuts, Siri, Spotlight) are built with App
  Intents. Intents live in a package so the app and the extensions share them.
- Networking uses `URLSession`'s async APIs (`data(for:)`, `bytes(for:)`). No third-party HTTP
  client.
- Secrets (access tokens, refresh tokens) live in the Keychain, never in `UserDefaults`, a file or
  the App Group container in clear.
- Logging uses `OSLog` through `DravrFoundation.Log`. Interpolations are private by default; mark a
  value `.public` only when it can never hold a secret or personal data, and pass URLs through
  `Redaction.url(_:)` first.

**Dependency injection**

- Every system boundary (network, Keychain, HealthKit, notifications, the clock, the bundle) is a
  protocol with a live implementation. Models receive their dependencies through their initializer;
  views receive them through the SwiftUI environment.
- No singletons of our own, and no global mutable state.

**Testing**

- Unit tests use Swift Testing: `import Testing`, `@Test`, `@Suite`, `#expect`, `#require`,
  parameterized `arguments:`. XCTest is used only for UI tests, which have no Swift Testing form.

## Architecture

### Layout

```
project.yml              XcodeGen specification (source of truth for targets and settings)
Config/                  Debug.xcconfig (local server), Release.xcconfig (deployed), Base.xcconfig
App/                     iOS app target: @main, launch wiring, root view, Info.plist, entitlements
Widgets/                 widget extension
NotificationService/     notification service extension
NotificationContent/     notification content extension
Watch/                   watchOS app
UITests/                 end-to-end UI tests (XCTest)
Packages/
  DravrFoundation/       build configuration resolution, logging entry points
scripts/ci/              the gate and its checks
.build/                  submodule: shared hooks and the limitation register gates
```

Each layer added later is its own package under `Packages/`. A package never imports an app or
extension target, and a lower layer never imports a higher one. Extensions link only the packages
they need, which keeps them inside extension memory limits.

### Pattern catalog

Apply the pattern whose trigger matches. Do not invent a new structural idiom.

| Trigger | Pattern | Example |
|---|---|---|
| A screen or a self-contained piece of UI with state | **Feature view + `@Observable` model**: a `View` struct that renders, and an `@Observable` `@MainActor` model that owns state and async work. The view holds the model in `@State`; the model receives its dependencies in `init` | the pattern every feature package follows |
| A view with no state of its own | **Plain view**: a `View` struct with `let` inputs and a `#Preview` | `WordmarkView`, `MisconfiguredView` |
| Code crosses a system boundary (network, Keychain, bundle, HealthKit, clock) | **Boundary protocol + live implementation**: a protocol named for the capability, one live conformance, injected by initializer or environment | `ConfigurationSource` with the `Bundle` conformance |
| A pure transformation (parse, validate, format, redact, map) | **Caseless enum namespace**: an `enum` with only `static func`, no cases, no stored state | `Redaction`, `Log`, `AppLaunch` |
| A value that crosses actors or the network | **Sendable value model**: a `struct` or `enum`, `Sendable`, `Equatable`, validated in its initializer | `AppConfiguration`, `AppEnvironment` |
| An operation that can fail | **Typed error enum**: one `Error` enum per domain with a case per cause carrying the offending value; `throws(DomainError)` where one type covers the function | `ConfigurationError` |
| A colour or a user-facing string | **Generated tokens and strings**: asset catalog colours and String Catalog keys are the only source. Swift never holds a hex value or a sentence | `AccentColor`, `Localizable.xcstrings` |
| Shared mutable state used from several tasks | **Actor**: an `actor` that owns the state; callers `await` it | token storage, caches |
| A widget, a notification extension, the watch app | **Thin target**: the target holds the entry point and the system protocol conformances, and calls a package for everything else | `DravrWidgetBundle`, `NotificationService` |
| A system action (widget button, control, Shortcut) | **App Intent in a package**: the `AppIntent` lives in a package both the app and the extension link | intents added with the first interactive widget |

### Decision sequence for new code

Walk this list in order when creating a type or a file.

1. **Does something with this purpose already exist?** Search first. Extend it, or replace it and
   delete it in the same commit.
2. **Does it cross a system boundary?** Protocol + live implementation, injected.
3. **Is it a pure transformation?** Caseless enum with `static` functions.
4. **Is it data?** `Sendable` struct or enum, validated on construction.
5. **Is it UI with state?** View + `@Observable` model. Without state: a plain view.
6. **Is it shared mutable state?** An actor.
7. **Which package owns it?** The lowest layer that needs it. If it is in an app or extension
   target and holds logic, it belongs in a package.
8. **Does it show text or colour?** Add the String Catalog key or the asset first.
9. **Is the file past 400 lines?** Stop and extract.

### Prohibited structural choices

- Never put business logic in an app or extension target. The target wires; a package decides.
- Never add a target to `project.yml` or a new package without discussing it with ChefFamille first.
- Never commit `Dravr.xcodeproj`, and never edit it by hand: change `project.yml` and regenerate.
- Never define a boundary protocol in a view file. It lives next to its live implementation.
- Never import a feature package into an extension to reach one helper. Move the helper down a layer.

## Architectural discipline

Completing the requested task is the default. These principles override it when they fire.

**No backward compatibility, no legacy.** Nothing outside this repository consumes its code, and
there is no deprecation window. Every rename, move or replacement is a single-commit cutover. If
you want to keep "the old path around for now", STOP and ask; the answer is almost always "finish
the migration in this branch".

**Single source of truth.** Before adding an abstraction, search for one with a similar purpose. If
one exists, use it, or delete it in the same commit that replaces it. Never leave two systems doing
one job. In particular: training science, plan logic and copy are the server's. The app displays
what the server sends and never re-derives it.

**When adding, remove.** A commit that adds an abstraction names what it replaces and deletes that
in the same commit.

**Use the dependency you add (no phantom integrations).** If a package or framework is linked, its
real API is called. A dependency whose removal would break nothing is phantom: finish the
integration or remove it. Use a framework's own types, not primitives that mirror them.

**Forbidden patterns (junk disguised as discipline).** These freeze debt by making it testable
instead of fixed. Delete them when found; never add them.

- `KNOWN_OFFENDERS`, `PENDING_*`, `EXEMPT_*` lists in tests or lint configuration that enumerate
  files violating a rule. Fix the offenders in the same branch, or change the rule.
- An adapter that bridges an old protocol to a new one. Port the body and delete the old protocol.
- A test that polices drift between two systems. Delete one of them.
- A fallback path ("if the new one fails, try the old one").
- A feature flag that selects "old mode" or "new mode".

Test: am I making a parallel system acceptable, or replacing it? If "acceptable", stop.

**Complete deletion, not deprecation.** No `@available(*, deprecated)` on our own code and no
"remove later" comment. Delete it. If deletion is blocked, register the limitation and link it from
the code.

**No stubs.** No placeholder return value, fabricated data, mock mode or comment that admits the
code is unfinished. Implement it, register a `LIMITATION(registre#n):`, or STOP and tell
ChefFamille. The limitation register gates (`.build/vendor/llm-registre`, configured by
`registre.toml`) fail on deferral prose such as "for now", "not yet wired" or "in a real
implementation" unless the line carries a marker that points at an issue in the private register.
Use the `register-limitation` skill to file one.

## Pushback triggers — when to stop and ask

STOP and tell ChefFamille before proceeding when you find:

1. **Duplication** — two types or modules doing similar things.
2. **Stale state** — `TODO`, `FIXME`, `for compat`, `temporary`, `v2` in code you are touching.
3. **Red CI** — a workflow failing on `main`.
4. **Version drift** — two versions of one dependency in a `Package.resolved`.
5. **A request that conflicts with the architecture** — asked to add X when X exists differently.
   Surface the existing thing.
6. **A half-finished migration** — both the old and the new path are live.
7. **An adapter or wrapper added without deleting what it wraps.**
8. **An invariant test or lint rule with an exception list.**
9. **A phantom dependency** — a linked package or framework whose API is not called.

## Git workflow: no pull requests

All merges happen locally by squash merge. Do not open a pull request (`gh pr create` or any other
way) and do not suggest one.

- **Bug fixes** go directly to `main`: commit, then `git push origin main`.
- **Features** use a branch named `feature/<name>` or `claude/<name>` (the prefixes CI runs on):

  ```bash
  git checkout -b feature/my-feature
  # commit, then:
  git push -u origin feature/my-feature
  # once the branch's CI is green, from main:
  git checkout main && git fetch origin
  git merge --squash origin/feature/my-feature
  git commit
  git push
  ```

- **Delete the spent branch in the same session**, local and remote. A squash merge leaves no merge
  parent, so verify with an empty diff and use `-D`:

  ```bash
  git diff --stat main origin/feature/my-feature   # must be empty
  git branch -D feature/my-feature
  git push origin --delete feature/my-feature
  git worktree remove <path>                       # if a worktree was used
  ```

- The merge is a documented procedure, not an approval gate. Whoever holds a validated branch
  performs it; do not park a green branch waiting for someone to authorize the merge.
- Never commit with `--no-verify`, and never bypass commit signing.
- Never rewrite commit authorship; keep the configured git identity.
- Commit messages use conventional commit format, `type(scope): description`, with the types
  `feat`, `fix`, `chore`, `docs`, `test`, `refactor`, `ci`, `style`, `perf`, `build`, `revert`.
  Subject of at most 72 characters; at most two lines of text.
- No AI attribution in commit messages, code comments or documentation.

### After pushing

A push starts validation; it does not end it. Watch CI for the pushed commit until it reaches a
terminal status, and fix a failure in the same session. Do not poll more often than once a minute,
and do not push commits one at a time to get a run per commit.

## Writing code

- Prefer simple, clean, maintainable solutions over clever ones. Readability comes first.
- Make the smallest reasonable change that reaches the outcome. Ask before reimplementing a feature
  or a system from scratch instead of updating it.
- When fixing a bug or a compile error, do not throw the existing implementation away and rewrite
  it; get explicit permission first.
- Match the style of the surrounding code. Consistency within a file matters more than an external
  style guide.
- Do not make changes unrelated to the task. File what you notice as an issue.
- Do not remove a comment unless you can prove it is false.
- No placeholder code, no dead code, no mock in production code, no name starting with `_`.
- No magic values: name every constant.
- Never leave "in a future version", "implement this" or "fall back" in code. Implement the real
  thing.
- Features start on a branch; bug fixes go to `main`.

## Security

- **Never log** an access token, a refresh token, an API key, a password, a client secret, an OAuth
  code or a push token, whatever the privacy annotation. Log a redacted form or nothing.
- URLs are logged only through `Redaction.url(_:)`, which drops user info, the query and the
  fragment.
- Secrets are stored only in the Keychain. Never commit a secret, a token, a certificate, a
  provisioning profile or a `.p8` key.
- Clear-text HTTP is accepted only towards a loopback host in the `local` environment;
  `AppConfiguration` rejects everything else.
- Personal and health data is logged only with OSLog's default private interpolation.

## Command permissions

Run any command without asking, except:

- commands that delete or overwrite files (`rm`, `mv` over an existing file),
- commands that change system state (`chmod`, `chown`, `sudo`),
- commands with a `--force` flag,
- writing outside this repository.

Read-only commands, builds, tests and edits inside the repository need no permission.

## Validation

### Tier 1: quick iteration (during development)

```bash
swift test --package-path Packages/<Name> --scratch-path .derived/spm/<Name> --disable-xctest \
    --filter <SuiteOrTestName>
```

Add a simulator build of the scheme you touched when the change is in a target, `project.yml` or a
resource.

### Tier 2: before committing

```bash
xcrun swift-format lint --strict --recursive --configuration .swift-format App Widgets \
    NotificationService NotificationContent Watch UITests Packages/*/Sources Packages/*/Tests
swiftlint lint --strict
swift test --package-path Packages/<Name> --scratch-path .derived/spm/<Name> --disable-xctest
```

### Tier 3: before pushing — the gate

```bash
scripts/ci/pre-push-validate.sh
```

It is the one local gate and exactly what CI runs: the header and size checks (after their own
self-test), the limitation register gates, `swift-format` and SwiftLint in strict mode,
`xcodegen generate`, `swift test` for every package, unsigned simulator builds of every target,
and the simulator tests. When every tier passes on a clean working tree it writes
`.git/validation-passed` for the exact commit; `.build/hooks/pre-push` admits a push only when that
marker names `HEAD` and is under 15 minutes old. A commit or an amend after the gate invalidates
the marker: run the gate again. Never create or edit the marker by hand.

### Test output verification — mandatory

After any test command, verify that tests actually ran. An exit status of 0 is not enough: `swift
test` exits 0 when no test matched.

- Confirm the summary shows a test count greater than zero and that every test passed.
- `Test run with 0 tests`, `Executed 0 tests`, or every test filtered out is a FAILED verification.
- Never say "tests pass" when zero tests ran.

## Error handling

**Use**

- `throws`, `try` and `do`/`catch`, with typed throws (`throws(DomainError)`) where one error type
  covers the function.
- A custom `Error` enum per domain, one case per cause, carrying the offending value.
- `guard let` and optional chaining for absent values.
- A state the UI can show for every failure a person can meet. A misconfigured build shows
  `MisconfiguredView`; it does not crash.

**Never**

- `try!`, including on data believed valid.
- `fatalError()`, `preconditionFailure()` or `assertionFailure()` as an error path.
- Force unwrapping (`!`) or implicitly unwrapped optionals. In tests use `try #require(...)`.
- `try?` that discards an error the caller needs. Discarding is acceptable only when absence is the
  correct result, and the line says why.

## Mock policy

- Production code never has a mock mode, fake data or a demo path.
- Test doubles exist only in test targets, and only to reach a condition that is hard to produce
  with the real thing: an error path, a network failure, a timeout, a rate-limited or paid API.
- Every test double carries a comment saying why it exists, and behaves like the real thing.
- A boundary covered through a double also has a test that exercises the live implementation.

## Documentation

- Every `public` declaration has a `///` comment; `swift-format` enforces it. Document thrown
  errors and give a usage example for an API that is not obvious.
- `//` comments explain why, not what.
- Every file has its ABOUTME header.
- `README.md` stays current with what the repository does, with setup steps that work from a clean
  clone.

## Task completion protocol

Before saying a task is complete:

1. **Run the gate** (`scripts/ci/pre-push-validate.sh`) and read its last lines: the test counts
   are greater than zero.
2. **Audit the patterns**: search the diff for each prohibited pattern in this file and remove
   every occurrence.
3. **Review the documentation**: public declarations documented, `README.md` updated when behaviour
   or setup changed, file headers present.
4. **Review the architecture**: every new file follows a pattern from the catalog; no file is over
   500 lines; no logic sits in an app or extension target; every system boundary has a protocol;
   every string is in a String Catalog and every colour in an Asset Catalog; every control has an
   accessibility label.
5. **Look at it**: a change to anything visible is run on a simulator and looked at, in light and
   dark appearance and at a large text size, before it is called done.

If any of these fails, the task is not complete, whatever the tests say.

## Getting help

- Ask when a requirement is ambiguous and neither the request nor the code settles it.
- It is fine to stop and ask for help, especially for something a person with a device in hand
  would resolve faster.

## Testing

- Tests cover the functionality being implemented.
- When a log line is part of the behaviour, capture it and test it.
- NO EXCEPTIONS POLICY: never mark a test type as "not applicable". The project has unit tests
  (Swift Testing, in each package), integration tests (a package's tests against live
  implementations of its boundaries) and end-to-end tests (`UITests/`, the built app on a
  simulator). To skip one, ChefFamille must say exactly "I AUTHORIZE YOU TO SKIP WRITING TESTS
  THIS TIME".

### Test integrity: no skipping, no ignoring

All tests run and pass.

- Never use `XCTSkip`, `.disabled(...)`, `.enabled(if:)` or `withKnownIssue` to make a run green.
- Never comment out or delete a test to make CI pass.
- Never put `continue-on-error: true` on a CI job or step.

When a test fails: fix the code. Fix the test only when the test itself is wrong. Ask for help when
stuck. A skipped test is forgotten debt, and a red CI that is ignored is worse than no CI.
