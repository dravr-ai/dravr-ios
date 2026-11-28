# Dravr iOS

The native Swift companion app for [Dravr](https://app.dravr.ai): an iOS app with a widget
extension, a notification service extension, a notification content extension and a watchOS app.
It is a fresh code track; nothing is ported from the React Native app.

This repository currently holds the scaffold: every target builds, the app launches to the Dravr
wordmark, and the gate and CI are in place. Product features are built on top of it, one local
Swift package per layer.

## Requirements

- macOS with **Xcode 27.2** (Swift 6.4)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen), [SwiftLint](https://github.com/realm/SwiftLint),
  [ripgrep](https://github.com/BurntSushi/ripgrep) and `jq`
- An installed iOS simulator runtime (any iOS 27 runtime; none is downloaded by the scripts)

## Setup

```bash
git clone --recurse-submodules https://github.com/dravr-ai/dravr-ios.git
cd dravr-ios
git config core.hooksPath .build/hooks
brew install xcodegen swiftlint ripgrep jq
xcodegen generate
open Dravr.xcodeproj
```

`Dravr.xcodeproj` is generated from `project.yml` and is git-ignored. Run `xcodegen generate` again
after pulling a change to `project.yml`, or after adding or removing a file outside Xcode.

## What is here

| Path | What it is |
|---|---|
| `project.yml` | XcodeGen specification: the source of truth for targets and build settings |
| `Config/` | `Debug.xcconfig` (local server), `Release.xcconfig` (deployed service), `Base.xcconfig` |
| `App/` | The iOS app target `Dravr` (`ai.dravr.app`) |
| `Widgets/` | Widget extension `DravrWidgets` (`ai.dravr.app.widgets`) |
| `NotificationService/` | Notification service extension (`ai.dravr.app.notification-service`) |
| `NotificationContent/` | Notification content extension (`ai.dravr.app.notification-content`) |
| `Watch/` | watchOS app `DravrWatch` (`ai.dravr.app.watch`) |
| `UITests/` | End-to-end UI tests: the built app on a simulator |
| `Packages/DravrFoundation/` | Build configuration resolution and logging entry points |
| `scripts/ci/` | The gate and its checks |
| `.build/` | Submodule `dravr-ai/dravr-build-config`: shared git hooks and the limitation register gates |
| `AGENTS.md` | The engineering standards of this repository |

App and extension targets stay thin. Code lives in local Swift packages under `Packages/`, one
package per layer.

### Identity

| | |
|---|---|
| Display name | Dravr |
| Apple team | `RGDD7MLAK7` |
| App Group | `group.ai.dravr.app` |
| URL scheme | `dravr` |
| Deployment targets | iOS 26.0, watchOS 26.0 |
| Swift | language mode 6, complete strict concurrency, `swift-tools-version: 6.4` |

## Configuration

Which server a build talks to is decided at build time by two xcconfig values, written into the
app's Info.plist and validated at launch by `DravrFoundation.AppConfiguration`.

| xcconfig setting | Info.plist key | Debug | Release |
|---|---|---|---|
| `DRAVR_ENVIRONMENT` | `DravrEnvironment` | `local` | `deployed` |
| `DRAVR_API_BASE_URL` | `DravrAPIBaseURL` | `http://127.0.0.1:8081` | `https://app.dravr.ai` |

- `local` is a Pierre server on your machine (port 8081). Clear-text HTTP is accepted only for a
  loopback host (`127.0.0.1`, `localhost`, `::1`) in this environment.
- `deployed` requires HTTPS.
- To point a build somewhere else, for example a development tunnel, create the git-ignored
  `Config/Local.xcconfig`:

  ```
  DRAVR_ENVIRONMENT = local
  DRAVR_API_BASE_URL = https:/$()/your-tunnel.example.com
  ```

  `/$()/` keeps xcconfig from reading `//` as the start of a comment.

No environment variable is read at run time.

A rejected base URL is never written to the log: a URL that carries `user:password@` or a query is
one of the rejections, so the log names the Info.plist key and the defect, not the value.

### Privacy manifest

`App/Resources/PrivacyInfo.xcprivacy` ships in the app bundle. It declares no tracking, no collected
data and no required-reason API, which is what the code does today. A change that starts using a
required-reason API (`UserDefaults`, file timestamps, …) or collecting a data type updates it in
the same change; see `AGENTS.md`, "Privacy manifest".

## Building and testing

Nothing is signed. Every build passes `CODE_SIGNING_ALLOWED=NO` and targets a simulator, and build
output goes to the git-ignored `.derived/` directory.

```bash
# Package tests on the Mac, no simulator
swift test --package-path Packages/DravrFoundation --scratch-path .derived/spm/DravrFoundation --disable-xctest

# The app, with its extensions and the embedded watch app
xcodebuild build -project Dravr.xcodeproj -scheme Dravr \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath .derived/xcode CODE_SIGNING_ALLOWED=NO

# The watch app alone
xcodebuild build -project Dravr.xcodeproj -scheme DravrWatch -sdk watchsimulator \
    -derivedDataPath .derived/xcode CODE_SIGNING_ALLOWED=NO
```

### The gate

```bash
scripts/ci/pre-push-validate.sh
```

One script, run locally before a push and by CI on every push:

| Tier | What it checks |
|---|---|
| 0 | Toolchain: Swift 6.4 or later, the tools, the `.build` submodule |
| 1 | The checks' own self-test, the five-line file header on every Swift file, the 500-line cap, no inline lint or format suppression |
| 2 | Limitation register gates (`registre.toml`, `feature-phases.yaml`), over every directory that holds a Swift file |
| 3 | `swift-format lint --strict` and `swiftlint lint --strict` over the same list of files, all of them linted |
| 4 | `xcodegen generate` |
| 5 | `swift test` on the host for every package, with a test count above zero |
| 6 | Simulator builds of all five targets (Debug), the app in Release, the embedded products, the app's privacy manifest and the widget's asset catalog |
| 7 | Simulator tests of the `Dravr` scheme: the UI launch test and the package tests on iOS |

The script records `HEAD` and the working tree state when it starts. When every tier passes, the
tree was clean at the start and neither has changed since, it writes `.git/validation-passed` for
that commit. A commit or an edit made while it runs fails the run, because what passed is no longer
what is checked out. The shared pre-push hook refuses a push whose `HEAD` has no marker younger
than 15 minutes. Logs are kept in `.derived/logs/`.

### CI

`.github/workflows/ci.yml` runs the same script on GitHub's `xcode-27` macOS runner with Xcode 27.2
selected explicitly, on pushes to `main`, `feature/**` and `claude/**`.

## What is not here

- **Signing and TestFlight.** No certificate, provisioning profile or App Store Connect API key
  exists on developer machines or in CI. Distribution is blocked on the Apple team's App Store
  Connect key (carnet#1647), so there is no archive, signing or upload lane.
- **An app icon.** No icon artwork is in the repository, so the targets build without one. The App
  Store requires it.
- **Product features.** Sign-in, the thread, check-ins, plans, push registration, widgets with
  server data and the watch experience are built by later work against the server.
- **Generated strings and design tokens.** The scaffold's few strings and its accent colour are
  authored by hand in the targets' catalogs until the generators exist (carnet#1853).

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `Dravr.xcodeproj` is missing or stale | It is generated. Run `xcodegen generate` |
| The app shows "Dravr can't start" | `DravrEnvironment` or `DravrAPIBaseURL` is invalid. The reason is in Console under subsystem `ai.dravr.app`, category `configuration`. Check `Config/Local.xcconfig` |
| A commit or push runs no hook | `git config core.hooksPath .build/hooks`, then `git submodule update --init --recursive` |
| `BLOCKED: No validation marker found` on push | Run `scripts/ci/pre-push-validate.sh` on the commit you are pushing |
| `BLOCKED: .build is not checked out` | `git submodule update --init --recursive` |
| `BLOCKED: HEAD or the working tree changed while the gate ran` | A commit or an edit landed during the run. Run the gate again and leave the tree alone until it ends |
| `BLOCKED: swiftlint linted N of M Swift files` | SwiftLint skipped a file, usually an `excluded` path in `.swiftlint.yml` that matches source. Narrow the exclusion |
| `BLOCKED: Swift sources outside the limitation register's scope` | A new top-level source directory. Add it to `scan_dirs` in `registre.toml` |
| `BLOCKED: a lint or format rule is switched off inline` | Remove the `swiftlint:` or `swift-format-ignore` directive and fix the code |
| The gate says no iPhone simulator is available | Install an iOS simulator runtime from Xcode, Settings, Components |
| The gate rejects the Swift version | Select Xcode 27.2: `sudo xcode-select -s /Applications/Xcode.app` |
| The disk fills up | Delete `.derived/`; everything in it is rebuilt |

## License

Dual-licensed under [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), at your option. See
[LICENSE.md](LICENSE.md).
