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
| Signing | No certificate or profile in the repository or in CI. A Debug simulator build is ad-hoc signed (`CODE_SIGN_IDENTITY = "-"`, Sign to Run Locally, set in `project.yml`), so the Keychain works and a session survives a relaunch. The gate and CI pass `CODE_SIGNING_ALLOWED=NO`. A Release archive is signed by Xcode's automatic signing with the Apple team's account, on a Mac whose Xcode is signed in to it |
| Distribution | TestFlight, uploaded by hand from such a Mac with `just testflight` (README, "Publishing to TestFlight"). CI holds no App Store Connect API key and uploads nothing |
| Hooks | `.build` submodule (`dravr-ai/dravr-build-config`), `core.hooksPath=.build/hooks` |
| Local gate | `scripts/ci/pre-push-validate.sh`, the same script CI runs; locally it runs the `checks` part, and the UI tests run in CI only |
| Task runner | `just`: the `justfile` holds the project's commands as recipes, and `just` lists them |

## Setup after clone

```bash
brew install just
just setup    # .build (hooks, register gates), core.hooksPath=.build/hooks (never .githooks),
              # brew install xcodegen swiftlint ripgrep jq, xcodegen generate
```

Port 8081 belongs to the local Pierre server. Never start anything else on it.

## Package manager: Swift Package Manager

SwiftPM is the only package manager. No CocoaPods, no Carthage.

| Task | Recipe | Command it runs |
|---|---|---|
| Generate the project | `just generate` | `xcodegen generate` |
| Test one package on the host | `just test <Name> [args]` | `swift test --package-path Packages/<Name> --scratch-path .derived/spm/<Name> --disable-xctest` |
| Build a target for the simulator | `just build <Scheme>` | `xcodebuild build -project Dravr.xcodeproj -scheme <Scheme> -destination 'generic/platform=iOS Simulator' -derivedDataPath .derived/xcode CODE_SIGNING_ALLOWED=NO` |
| Build the watch app | `just build DravrWatch` | the same with `-scheme DravrWatch -sdk watchsimulator` in place of `-destination` |
| Everything | `just gate` | `scripts/ci/pre-push-validate.sh` |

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
  `@preconcurrency` on our own declarations. Fix the isolation. SwiftLint's
  `no_concurrency_escape_hatch` rule fails on all three; the one accepted form is
  `@preconcurrency import` of a module we do not own.

**Design: Liquid Glass and system materials**

- Glass is the system's: `glassEffect`, `GlassEffectContainer`, `.buttonStyle(.glass)`, system
  bars, tab bars and sheets. Never a hand-rolled blur, `UIVisualEffectView`, a `Material` background
  standing in for glass, or a custom translucent layer. Reduce Transparency and Increase Contrast
  must fall back by themselves, which only the system implementations do.
- Glass belongs to the navigation and control layer that floats above content, never to the content
  itself. The launch wordmark is content: it sits on the system background with no glass.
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
- The catalogs carry `en`, `fr`, `es`, `de` and `pt`. English is the development language
  (`developmentLanguage: en` in `project.yml`) and the `sourceLanguage` of every catalog, and the
  UI tests pin it. Which language a person sees is the system's choice among those five.
- Colours come from an Asset Catalog. No hex value, `Color(red:green:blue:)` or `UIColor(red:…)`
  in Swift.
- Generated tokens and generated strings are the only source of colours and copy: `BorealTokens`
  (`DravrDesign`, from `design/tokens`) and `L10n` (`DravrStrings`, from `design/strings`). Never
  edit a generated file; change the source, re-pin and regenerate (README, "Generators"). No target
  has a colour catalog: each scene root sets `.tint(BorealTokens.Colors.primary)`. A target's own
  catalog holds only the strings the shared catalogue does not carry (README lists them).
- A bundle links `DravrDesign` or `DravrStrings` itself once its code draws with them: an extension
  inherits nothing from the app. A bundle that draws a bundled face calls
  `BorealFonts.registerAtLaunch(reportingTo:)` once at launch.
- Widget content that should take the system's tint in the accented and tinted rendering modes is
  marked `.widgetAccentable()`.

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

**Privacy manifest**

- `App/Resources/PrivacyInfo.xcprivacy` declares what the app collects and which required-reason
  APIs it calls: the email address and the user id sign-in collects, the device id push
  registration sends, the health answers of the check-in and of a coach's health check, and one
  required-reason API, `UserDefaults` (`CA92.1`), where the app keeps the
  coach's page it showed last.
- The first use of a required-reason API (`UserDefaults`, including `UserDefaults(suiteName:)` for
  the App Group, file timestamps, system boot time, disk space, the active keyboard list) adds its
  `NSPrivacyAccessedAPITypes` entry with an approved reason **in the same change**. So does any new
  collected data type (`NSPrivacyCollectedDataTypes`) and any tracking domain.
- A bundle is covered only by its own manifest. An extension or the watch app that calls a
  required-reason API gets a `PrivacyInfo.xcprivacy` in its own resources in that change, and a
  package that calls one declares it as a resource of its target.
- The gate fails when the manifest is missing from the built `Dravr.app`.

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
App/                     iOS app target: @main, AppModel wiring, session root, shell, screen entry views
Widgets/                 widget extension
NotificationService/     notification service extension
NotificationContent/     notification content extension
Watch/                   watchOS app
UITests/                 end-to-end UI tests (XCTest) against the scripted servers
LiveTests/               the live suite and the wire contract, against a real Pierre (scripts/e2e/live.sh)
Packages/
  DravrFoundation/       build configuration resolution, logging entry points
  DravrAPI/              HTTP transport, hosted sign-in, session, SSE, push routing (on DravrFoundation)
  DravrDesign/           generated Boreal tokens, bundled fonts, type rules, components, the scene renderer (no dependency)
  DravrStrings/          generated String Catalog and L10n accessors (no dependency)
  DravrAccount/          profile, data sources, coach relationship, settings, standing, deletion, APNs device (on DravrAPI, DravrFoundation)
  DravrChat/             thread models, chat routes, turn events, reply blocks and scenes, room thread, ThreadStore, HomeStore, the check-in outbox and store and its notification actions (on DravrAPI, DravrDesign, DravrPlan)
  DravrPlan/             the athlete's plan and calendar reads, their words, PlanStore (on DravrAPI, DravrFoundation, DravrStrings)
Tools/                   TokenGenerator and StringsGenerator: host-only packages, never linked
design/                  tokens/ and strings/: vendored generator inputs, each pinned by a lockfile
scripts/ci/              the gate and its checks
scripts/e2e/             live.sh: a seeded platform stack in a worktree, and the live suite against it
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
| An operation that can fail | **Typed error enum**: one `Error` enum per domain with a case per cause carrying the offending value, unless that value can hold a secret (a URL, a header); `throws(DomainError)` where one type covers the function | `ConfigurationError` |
| A colour or a user-facing string | **Generated tokens and strings**: the generated asset catalog colours and String Catalog keys are the only source. Swift never holds a hex value or a sentence | `BorealTokens.Colors.primary`, `L10n.Common.retry` |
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
  ```

- If the branch had a worktree, remove it in the same step, once `git status --porcelain` run in
  that worktree prints nothing:

  ```bash
  git -C <path> status --porcelain                 # must be empty
  git worktree remove --force <path>
  ```

  Git refuses a plain `git worktree remove` on a working tree that contains a submodule, and every
  worktree here has `.build`. This one command is pre-approved, so do not ask; every other
  `--force` still needs permission.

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
  fragment. A string that failed to parse as a URL cannot be redacted, so it is not logged at all:
  an error about a rejected URL names the key and the defect, never the value
  (`ConfigurationError`).
- Secrets are stored only in the Keychain. Never commit a secret, a token, a certificate, a
  provisioning profile or a `.p8` key.
- Clear-text HTTP is accepted only towards a loopback host in the `local` environment;
  `AppConfiguration` rejects everything else.
- Personal and health data is logged only with OSLog's default private interpolation.

## Command permissions

Run any command without asking, except:

- commands that delete or overwrite files (`rm`, `mv` over an existing file),
- commands that change system state (`chmod`, `chown`, `sudo`),
- commands with a `--force` flag (the one exception is the worktree removal described under
  "Git workflow"),
- commands that replace an existing file's content with `>`,
- appending with `>>` or editing in place (`sed -i` and the like) **outside** this repository.

Inside the repository or a worktree of it, appending with `>>` and editing in place are ordinary
edits, the same as an edit made with the editor, and need no permission. Read-only commands, builds
and tests need none either.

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
git ls-files --cached --others --exclude-standard -- '*.swift' \
    | xargs xcrun swift-format lint --strict --configuration .swift-format
swiftlint lint --strict
swift test --package-path Packages/<Name> --scratch-path .derived/spm/<Name> --disable-xctest
```

### Tier 3: before pushing — the gate

```bash
scripts/ci/pre-push-validate.sh
```

It is the one local gate and exactly what CI runs, which splits it into parts on runners of their
own (`DRAVR_GATE_PART`, README "CI"; locally it runs `checks`, and CI runs the UI tests): the header, size and suppression checks
(after their own self-test), the limitation register gates, `swift-format` and SwiftLint in strict
mode, `xcodegen generate`, the generators' tests and both drift checks, the Mac-only Keychain suite
with `swift test`, unsigned simulator builds of every target, and the simulator tests. One list of Swift files
(every file git knows that is not ignored) drives the checks, the formatter and SwiftLint, and the
gate fails unless SwiftLint linted all of them and `registre.toml` scans every directory that holds
one.

The gate records `HEAD` and the working tree state when it starts. It writes
`.git/validation-passed` only when the tree was clean then, `HEAD` has not moved and the tree is
still clean at the end, so the marker names the commit whose tree was validated. A commit or an
edit made while it runs fails the run; leave the tree alone until it ends. `.build/hooks/pre-push`
admits a push only when that marker names `HEAD` and is under 15 minutes old. A commit or an amend
after the gate invalidates the marker: run the gate again. Never create or edit the marker by hand.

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
- A custom `Error` enum per domain, one case per cause, carrying the offending value unless that
  value can hold a secret.
- `guard let` and optional chaining for absent values.
- A state the UI can show for every failure a person can meet. A misconfigured build shows
  `MisconfiguredView`; it does not crash.

**Never**

- `try!`, including on data believed valid.
- `fatalError()`, `preconditionFailure()` or `assertionFailure()` as an error path.
- Force unwrapping (`!`) or implicitly unwrapped optionals. In tests use `try #require(...)`.
- `try?` that discards an error the caller needs. Discarding is acceptable only when absence is the
  correct result, and the line says why.

## Lint and format suppressions

No rule is switched off inline. Fix the code.

- Never write a SwiftLint directive (`swiftlint:disable`, `:disable:next`, `:disable:this`,
  `:disable:previous`, `:enable`) or a swift-format one (`swift-format-ignore`,
  `swift-format-ignore-file`) in a Swift file. `scripts/ci/check-suppressions.sh` fails on any of
  them. It is a script and not a SwiftLint rule because a lint rule can be disabled by the
  directive it bans.
- A rule that is wrong for the whole repository is changed once, in `.swiftlint.yml` or
  `.swift-format`, with a comment saying why, after discussing it with ChefFamille. There is no
  per-file and no per-line exception.
- The concurrency escape hatches (`@unchecked Sendable`, `nonisolated(unsafe)`, `@preconcurrency`
  on our own declarations) are suppressions too, and SwiftLint fails on them.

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
- Document how modules relate: a package's entry type says which layer it is, what it depends on
  and what depends on it, and the Layout section above is updated when a package is added.
- Explain design decisions and trade-offs where they are made: a `///` or `//` comment says why
  this shape was chosen over the obvious alternative.
- `README.md` stays current with what the repository does, with setup steps that work from a clean
  clone.
- `README.md` documents every configuration option: each xcconfig setting, each Info.plist key it
  fills, and every environment variable a script or the app reads. Adding one updates the README in
  the same change.
- `README.md` keeps a troubleshooting section for the failures a person actually meets, and a new
  gate failure mode gets its row there.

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
