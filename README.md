# Dravr iOS

The native Swift companion app for [Dravr](https://app.dravr.ai): an iOS app with a widget
extension, a notification service extension, a notification content extension and a watchOS app.
It is a fresh code track; nothing is ported from the React Native app.

This repository holds the scaffold, the layers under the screens and the app's spine: every target
builds; the app restores the session, signs in on the server's hosted page, shows the waiting,
suspended and Terms-and-Privacy accept screens of an account that may not use the product yet, and
opens the signed-in shell.
An athlete's shell has three tabs and opens on Today: Today and Plan, whose sessions open to be
changed, and Dravr, which is their thread, or the list when they are in several, and whose badge
counts what they have not read. Profile and settings open from the avatar. The gate and CI are in place. Screens are built on top
of it, one local Swift package per layer.

## The app's spine

| Piece | Where | What it does |
|---|---|---|
| `AppModel` | `App/Sources/AppModel.swift` | Wires the session (`SessionManager`, `SessionModel`) over the live boundaries and makes every store a screen holds (`HomeStore`, `PersonalThreadStore`, `PlanStore`, `TodayStore`, `ThreadStore`, `CheckInStore`, `StandingCheckModel`, `LegalAcceptanceModel`); registers the check-in's notification category and carries out its actions. Views read it from the environment |
| Session root | `App/Sources/Session/` | Shows the screen `AccountGate` (DravrAccount) picks from the session's state: the wordmark while it restores, sign-in, the waiting, suspended or legal accept screen, or the shell. Restores at launch, checks again when the app returns to the foreground. During a notice period for new Terms or Privacy versions (`user.legal` outstanding, not `blocking`) the shell stays usable under a dismissible accept prompt that comes back at the next session check |
| Shell | `App/Sources/Shell/SignedInShell.swift` | Holds the person's `HomeStore`, `TodayStore`, `PlanStore` and `CheckInStore`; draws the tabs Today, Plan and Dravr (`AthleteTab`), the last one's root being what `HomeStore` decides (`HomeLayout`, DravrChat); a published plan's push and a plan card's later weeks show Plan, a message's push shows Dravr; presents settings and the check-in as sheets |
| Coach's shell | `App/Sources/Shell/CoachShell.swift` | Two pages a swipe apart for an account that coaches, named by the control at the bar's centre (`PagesControl`, DravrDesign): « Athlètes » (`CoachTodayScreen`), a strip of the athletes' faces with those who need the coach first, one athlete's card under it (what they reported, the proposal to decide, or the server's reasons to look at them, with « Traité » and its undo), then everyone who is fine and those whose training is not shown, with a dot on each athlete with unread words, and « Moi » (`CoachOwnPage`), the coach's own thread (`PersonalThreadStore`, DravrChat). « Athlètes » carries a red mark while the digest holds an alert or a decision. A coach who trains (`trains` of `GET /api/me/onboarding-status`) has the Today strip and the check-in on « Moi »; one who does not has the thread alone. An athlete's link in the morning brief (`AthleteRoomLink`) opens their room in the app. The page last shown is kept in `UserDefaults` (`CoachPageMemory`) and reopened |
| Screens | `App/Sources/Features/<Thread\|Rooms\|Today\|Settings>/` | One entry view per screen: `ThreadScreen`, `RoomsScreen`, `TodayContent` and `WeekContent` (an athlete's Today and Plan tabs, and the two views of a coach's own `TodaySheet`, which `TodayStripButton` opens), `SettingsScreen` |

## Requirements

- macOS with **Xcode 27.2** (Swift 6.4)
- [just](https://github.com/casey/just), which runs the project's commands (`justfile`)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen), [SwiftLint](https://github.com/realm/SwiftLint),
  [ripgrep](https://github.com/BurntSushi/ripgrep) and `jq` (`just setup` installs them)
- An installed iOS simulator runtime (any iOS 27 runtime; none is downloaded by the scripts)
- To upload to TestFlight only: [GitHub CLI](https://cli.github.com) signed in (`gh auth login`)

## Setup

```bash
git clone --recurse-submodules https://github.com/dravr-ai/dravr-ios.git
cd dravr-ios
brew install just
just setup      # checks out .build, arms its hooks, installs the tools, generates the project
open Dravr.xcodeproj
```

`Dravr.xcodeproj` is generated from `project.yml` and is git-ignored. Run `just generate` again
after pulling a change to `project.yml`, or after adding or removing a file outside Xcode.

## Commands

`just` with no argument lists the recipes. Each one runs the command or script this README
documents; the one check of the `justfile`'s own is the one `just testflight` makes before it
archives.

| Recipe | What it runs |
|---|---|
| `just setup` | `git submodule update --init --recursive`, `git config core.hooksPath .build/hooks`, `brew install xcodegen swiftlint ripgrep jq`, `xcodegen generate` |
| `just generate` | `xcodegen generate` |
| `just lint` | `swift-format lint --strict` and `swiftlint lint --strict` over every Swift file git knows |
| `just test <Package> [args…]` | `swift test` for one package under `Packages/` on the Mac; extra arguments go to it (`just test DravrAPI --filter Session`) |
| `just build [Scheme]` | An unsigned simulator build of one scheme, `Dravr` by default; `DravrWatch` builds with `-sdk watchsimulator` |
| `just gate` | `scripts/ci/pre-push-validate.sh` (see "The gate") |
| `just archive` | The Release archive for a device, `.derived/archives/Dravr.xcarchive` |
| `just ipa` | The archive, signed for distribution into `.derived/export/Dravr.ipa`; uploads nothing |
| `just testflight` | The archive, signed and uploaded to TestFlight (see "Publishing to TestFlight") |

## What is here

| Path | What it is |
|---|---|
| `project.yml` | XcodeGen specification: the source of truth for targets and build settings |
| `justfile` | The project's commands as `just` recipes (see "Commands") |
| `Config/` | `Debug.xcconfig` (local server), `Release.xcconfig` (deployed service), `Base.xcconfig` |
| `App/` | The iOS app target `Dravr` (`ai.dravr.app`) |
| `Widgets/` | Widget extension `DravrWidgets` (`ai.dravr.app.widgets`) |
| `NotificationService/` | Notification service extension (`ai.dravr.app.notification-service`) |
| `NotificationContent/` | Notification content extension (`ai.dravr.app.notification-content`) |
| `Watch/` | watchOS app `DravrWatch` (`ai.dravr.app.watch`) |
| `UITests/` | End-to-end UI tests: the built app on a simulator, signed in against a server the tests script (`ScriptedServer`) |
| `Packages/` | The layers, one local Swift package each (table below) |
| `Tools/` | The two generators, host-only Swift packages that no target links (see "Generators") |
| `design/tokens/`, `design/strings/` | What the generators read: vendored, pinned by a lockfile, never edited by hand |
| `scripts/ci/` | The gate and its checks |
| `.build/` | Submodule `dravr-ai/dravr-build-config`: shared git hooks and the limitation register gates |
| `AGENTS.md` | The engineering standards of this repository |

App and extension targets stay thin. Code lives in local Swift packages under `Packages/`, one
package per layer.

| Package | What it holds | Depends on | Linked by |
|---|---|---|---|
| `DravrFoundation` | Build configuration resolution, where support is reached (`SupportContact`: the support address, a new email to it, the help centre), logging entry points, URL redaction | nothing | the app, the widget, the watch app |
| `DravrAPI` | HTTP transport, hosted sign-in, App Attest evidence, the session and its Keychain store (and why it ended, a deleted account's receipt included), the Server-Sent-Events decoder, a push's routing fields and taps (`PushRouting`, `NotificationTap`) ([README](Packages/DravrAPI/README.md)) | `DravrFoundation` | the app |
| `DravrDesign` | Generated Boreal tokens (`BorealTokens`, 60 light and dark colours, spacing, radius), the bundled JetBrains Mono and Schibsted Grotesk faces, the type rules (`borealText`, `borealNumber`, `borealWordmark`), and the SwiftUI components the screens are built from (message bubbles, agent turns, session cards, the composer, the Today strip, room rows, content states, the start of an empty thread, the sheet scaffold, the pinned foot of a page or a sheet, the symbol row label of a settings row, the chart, table and route cards of a reply and the blocks of its plan card), the scene models and the `Canvas` renderer that draws a chart the server laid out, driven by plain values | nothing | the app, the widget, the watch app (tokens, faces, type rules); the notification content extension (type rules) |
| `DravrStrings` | Generated String Catalog (five locales) and typed `L10n` accessors; a namespace of plain strings with nothing below it also gets `named(_:)`, which resolves a full key the server sends (a turn step, a channel) or returns `nil` | nothing | the app |
| `DravrAccount` | The account layer, no UI: profile and onboarding facts, whether a coach trains too (`ProfileModel.setTrains`) and the health check that leaves to answer (`HealthCheckModel`), data sources (provider cards, the provider mark a card's tile draws (`ProviderMark`), connect plan and its fallbacks, the `dravr://connect/<provider>` link (`ConnectLink`), authorization, Intervals.icu key, the account sign-in in its order: credentials and their second factor (a number match or a phone approval whose answer the phone dropped stays on screen and is looked at again for six minutes), a provider's robot check answered on the platform's `/sign-in-check` page and how it ended (`TakeoverEnd`), then the provider's page and its hand-over, then the authorization; consents, disconnect), the athlete's human-coach relationship, what the coach and their AI tools get from it (`CoachSharingSummary`), and its writes (coach sharing, the AI tools, missed-session and routine detection consents, and the answers to the one-time notices: the writes the web's Group info → Sharing sends, with the line confirming each, and the refusal of a grant made outside the app, `CoachWriteRefusal`), notification preferences, check-in cadence, the coach's morning brief, the coach's desk (the morning digest and its Valider / Garder, the roster with each athlete's training, plan and reasons, « Traité » and its undo, who needs the coach first (`CoachQueue`), and whether an account coaches: `CoachTodayModel`, `CoachRosterModel`), the account's standing and the routes it may call, the screen a session state opens (`AccountGate`), the Terms and Privacy Policy acceptance and its notice-period prompt (`LegalAcceptanceModel`, `LegalNotice`), account deletion, and this install's APNs device (`PushRegistration`) | `DravrAPI`, `DravrFoundation` | the app |
| `DravrChat` | The thread domain, no UI: conversation, message, transcript and turn models, the chat routes (`ChatService`, `LiveChatService`), a send's typed turn events over the event stream or a single document, the room thread composition, where a coach's tap on an athlete leads (their room of one athlete with the coach's private lane, or the coach's own thread about them: `AthleteRoomRoute`, `AthleteRoomModel`), a reply's blocks (`ReplyBlock`, and the charts, tables, routes and plan card of its `scene_blocks`, `RenderBlock`, and the figures of a route, `RouteFigures`), the live-update policy, the observable `ThreadStore` and the starters it reads for an empty thread of the reader's own (`GET /api/chat/starters`, `ChatStarter`), how a thread names its agent (`AgentNaming`: as the product, with no role tag, in the reader's own thread; by its title elsewhere), which agent leads that own thread for the line under its title, read when its header shows and again once each time a turn ends (`ThreadLead`, `GET /api/chat/personal`'s `agent_title`), and who a list row names before its last words (`PreviewAuthor`), and home: which threads a person has, the room it opens in every group the person is a member of and holds no room row in (`POST /api/chat/groups/{id}/room`, the groups from `GET /api/groups/mine`), whether the shell opens on one or on the list, the personal thread a topic opens for a person with none, and the conversation a turn moved them to (`HomeStore`, `HomeLayout`), and the check-in: its answers, the day's state, the outbox that keeps an answer until the server holds it, the store the sheet and the thread read, and the notification's four actions (`CheckInOutbox`, `CheckInStore`, `CheckInNotification`) | `DravrAPI`, `DravrDesign`, `DravrPlan` | the app |
| `DravrPlan` | The athlete's plan reads (`GET /api/me/training-plan`, `GET /api/me/calendar`) and Today (`GET /api/me/today`, revalidated by its `ETag`; `TodayStore`, `TodayWords`, the bars of a session's chart), their models, what a date and a day hold, the week shown and how far it pages, the words the Today surfaces and the plan card of a reply show (`PlanWords`, `PlanCardWords`), the observable `PlanStore`, the athlete's edits of their own live plan (`GET /api/me/plan` and its day writes: move, rewrite, rest, restore, remove; `OwnPlanEditing`, `OwnPlanModel`, `OpenedSession`, which Plan and Today open alike, whose undo is offered only where it puts back exactly what was there), and a coach's draft of an athlete's plan: the subject-plan read, publish and date revert of the coach's thread about them (`PlanDrafting`, `PlanDraftClient`), the dates it changes (`SubjectPlan`), the private lane's card model and its words (`PlanDraftModel`, `PlanDraftWords`) ([README](Packages/DravrPlan/README.md)) | `DravrAPI`, `DravrFoundation`, `DravrStrings` | the app |

A target links a package only once its code calls it. A bundle inherits no resource from the app
that embeds it, so each bundle that draws a bundled face (the app, the widget, the watch app)
carries its own copy of the colours and the fonts and calls
`BorealFonts.registerAtLaunch(reportingTo:)` once when its process starts. A face that fails to
register is logged under category `design` and drawn in a system face; that handling lives in
`DravrDesign`, not in the targets. The notification content extension shows the server's text in
system faces, so it registers nothing. The accent of system controls is the generated `primary` token, set with `.tint` at
each scene root; no target has a colour catalog of its own.

These strings are still authored by hand in the targets' own `Localizable.xcstrings`, because the
shared catalogue does not carry them: `brand.name` (app, widget, watch), `launch.misconfigured.title`
and `launch.misconfigured.message` (app), `sources.link.connected` and `sources.link.notOffered` (app,
the connect link's notices), and `widget.brand.description` (widget). Each moves to
`DravrStrings` when the catalogue gains its key, and is deleted from the target in that change.

### The check-in

The check-in's notification carries the category `check_in` with four actions whose ids are the
answer's wire spelling: `plan_ok`, `fatigue` (answered in the background, which the lock screen
allows) and `pain_or_ill`, `detailed` (they open the app: the first sends its answer at once, then
opens the sheet). The app registers the category at launch (`AppModel.activateNotifications`); a push
names it in its `category`. `dravr://check-in` opens the sheet too. An answer is written to
`Application Support/check-in-outbox.json` before it is sent and stays there until the server holds
it; it goes again when the network returns, when the app comes back and at launch. Turning a check-in
on in Settings asks the system for notification permission, and the hour it goes out from is chosen
there (`PUT /api/me/check-in`).

The form's send stays off until the pain is picked, the one answer it never picks for the athlete,
and a line over the send says so (`companion.checkIn.pain.required`, also the send's VoiceOver hint).
For an athlete with a human coach (the coach the sheet names, `AthleteStores.checkInCoach`), the
card of the day's answer says the coach was told once the server says so: `coach_alerted` of the
day's answer (`CheckInStore.toldCoach(answerID:)`), never the answer's words. An answer still
waiting to be sent that reports pain, an illness or a pause says the coach will be told once it goes,
unless they were told today already (`CheckInStore.tellsCoach(_:)`). A card of an earlier day says
nothing of the coach: the thread's card (`check_in` of a message) does not carry `coach_alerted`.

In the app, a check-in the day asks (`GET /api/me/today` lists it) and the athlete has not answered
heads Today's timeline: its row says "Answer today's check-in" and opens the sheet. On a coach's
« Moi » it also marks the Today strip ("Today · check-in to answer"). Once answered the row says so with its time, and
opens the answer while it can still change (`CheckInStore.standing(on:)`, `TodayWords`).

### The connect link

`dravr://connect/<provider>` opens the data sources (`ShellSheet.reconnect`, a `ConnectRequest` of
origin `link`) and starts that provider's account sign-in on the provider's own page
(`AccountSignInStart.providerPage`): the card's notice and consents first when it owes them, since
the server refuses the page's hand-over without them, then the page, with no credentials form and
whatever the card's own step is (an authorization included). The provider is the platform's
lowercase key of an account sign-in: `garmin`, `strava`, `trainingpeaks` or `coros` (`ConnectLink`,
DravrAccount, maps it to its card: `sciotte_garmin`, `sciotte`, `sciotte_trainingpeaks`,
`sciotte_coros`); the scheme and host are read in any case, a query or fragment is ignored. The link
runs the row's `linkAction`, the account sign-in carrying the terms its own step carries, through the
same `act` a tap runs. A link naming any other provider, or none, opens the data sources saying the
data source is not offered; a card already connected says so in the same notice line. The same link opened again restarts in the sheet it
opened, its consents or its sign-in included, and the retry after a page that could not be found
("Sign in on Garmin's page") tries the page again, never the credentials. A web page offers the link when the server's own sign-in was stopped (Garmin's robot check),
so the athlete signs in on the provider's page in the app. A provider whose `browser-signin` entry
names a `remember_cookie` (Garmin) has its page shown with the ask to tick "Remember Me"; a session
the server refuses as `sign_in_not_remembered` says so and offers the page again. The page
opens again in a web view signed in nowhere, unless the hand-over's answer was lost: then the retry
of a sign-in this link started hands the same session over. A link opened before sign-in waits for the
account's shell, as `dravr://check-in` does; a coach's account opens it too.

### Provider marks and the account sign-in

A data source's tile draws its provider's own mark in the text colour where that provider's
published brand rules let a connected app show one (`ProviderMark`, DravrAccount, from the card's
key; `ProviderTile` in the app): Strava's chevron, TrainingPeaks' bars, COROS' mark, WHOOP's icon and
the waveform of Intervals.icu's logo, each a single-colour vector SVG in
`App/Resources/Assets.xcassets/Providers` that keeps its vector data and is drawn as a template, so it
stays sharp as the tile grows with the text size and follows the appearance. Each SVG names its
source and the rule it follows. Garmin and Wahoo keep their initial: Garmin's API brand guidelines
keep its tag logo out of avatars and badges and give the official connection the Garmin Connect app
tile alone, and Wahoo's marks come only from its partner media kit. The tile is decoration beside the
written name.

The credentials form of an account sign-in says before its fields why Dravr asks (it signs in to the
provider with them to read the person's data) and what happens to them, under the provider's tile;
its button is "Sign in". A failed sign-in says "Couldn't sign in to <provider>", then why when it is
known (the provider's own reason included), and names each way on for what it does: "Sign in on
<provider>'s page", "Authorize with <provider>" with a line saying the provider asks to approve
Dravr, and "Try again with your password" (or the page again, for a sign-in a link started there).
The first of them is the one filled button, in the platform's order.

### Push

The app registers for APNs at every launch of an active account, whenever it comes back to the
foreground, and when a check-in is turned on (`AppModel.registerForPush`): the system hands the
token to `PushAppDelegate`, and `DravrAccount`'s `PushRegistration` puts it to
`PUT /api/notifications/devices/{installation_id}`, the id being `identifierForVendor`, with the
build's APNs environment (`sandbox` for Debug, `production` for Release), the bundle id (read at launch
from `CFBundleIdentifier`; a build without one shows the misconfigured screen) and whether
the person allows alerts. The server answers 204; `403 not_the_app` and `422 invalid_device` end the
registration; `409 refresh_session` (a session from before the server named sign-ins) refreshes the
session once and puts the device once more. Signing out deletes the device first
(`DELETE` on the same path; the sign-out waits for it, each request bounded to 10 s, and goes on
whatever it answers), showing the wordmark meanwhile, and a second sign-out asked then does nothing.
A token the system issues after that delete is not registered until the app next asks for one. The
`DELETE` is sent only for an active account; a pending, suspended or terms-owing account's device
stops receiving pushes because the server binds it to the sign-in the sign-out revokes. The token is never
logged. Permission is asked only when a check-in is turned on, never at launch.

A push carries a `dravr` object of strings (`v` `1`, `notification_id`, `event`, the route's
`screen` / `action` / `id`, and `check_in_date` or `athlete_user_id` / `proposal`), read by
`DravrAPI`'s `NotificationTap`. A tap opens the check-in for a check-in push, the coach's day for a
coach's decision push, and the conversation the route names otherwise; one home does not list leaves
the athlete where they are, an open sheet included. A coach's shell opens the page that holds what
was tapped: « Moi » for the check-in, a plan their own coach published and a push about their own
thread, « Athlètes » for the decision push and any other conversation, where a dot marks the athlete
whose room has unread words. A push about an athlete (`athlete_user_id`: they changed their own
plan, their watch missed a session) opens that athlete's room over « Athlètes », unless they no
longer share with the coach. The check-in's
actions answer for the day the push named (`for_date`); a day that is no longer today is refused
`409 stale_check_in` and dropped, and the athlete is told the day is over
(`companion.notification.checkIn.dayOver`); yesterday's push never replaces an answer for today
still waiting to be sent. The coach's category `coach_decision` carries « Valider » and « Garder »,
answered in the background behind the device's authentication, with the proposal version the push
named (`proposal`): a draft saved again since is refused `409 proposal_changed`, and the app posts a
notice that names nobody, since it can sit on the lock screen
(`companion.notification.coachDecision.conflict`, `.notCoached`). An action that cannot run before
the phone's first unlock after a restart says so (`companion.notification.checkIn.notSent`).

`UITests/PushUITests` (the check-in, and the published plan that opens the Plan tab) and `UITests/CoachPushUITests` (the coach's decision, and the page each other push opens) deliver a
real push to the simulator with `xcrun simctl push` and tap it or its actions. XCTest
cannot push, so the test writes the payload into the directory named by the UI test bundle's
`DravrPushRelayDirectory` (from `DRAVR_PUSH_RELAY_DIR`), and `scripts/ci/push-relay.sh`, which the gate
starts beside the UI tests, pushes it. Run those tests through the gate; from Xcode alone they fail
naming the missing relay. An unsigned simulator build gets no device token (no `aps-environment` is
signed into it), so the gate proves delivery and routing, and the device routes are proved by the
package tests and the live suite (`WireContractPushTests`).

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

Which server a build talks to is decided at build time by xcconfig values, written into the
app's Info.plist and validated at launch by `DravrFoundation.AppConfiguration`.

| xcconfig setting | Info.plist key | Debug | Release |
|---|---|---|---|
| `DRAVR_ENVIRONMENT` | `DravrEnvironment` | `local` | `deployed` |
| `DRAVR_API_BASE_URL` | `DravrAPIBaseURL` | `http://127.0.0.1:8081` | `https://app.dravr.ai` |
| `DRAVR_APS_ENVIRONMENT` | `DravrAPNsEnvironment` | `development` | `production` |

`DRAVR_APS_ENVIRONMENT` is the environment the app tells the server with its device token
(`DravrFoundation.APNsEnvironment`: `development` is the `sandbox` gateway). It matches what the
build is signed for in the two ways it is signed here: a Debug build carries the entitlements file's
`development`, and the TestFlight archive is re-signed for distribution as `production` (see
"Publishing to TestFlight"). A Release build signed with a development profile (run from Xcode on a
phone, or a development export) still reports `production`; APNs refuses its token and the server
retires it. Any other value stops the launch, naming the key.

The UI test bundle's own Info.plist (`UITests/Info.plist`) carries `DravrAPIBaseURL` from the same
setting, so its scripted server listens where the app under test calls (see "UI tests and the
scripted server"). The scripted server refuses port 8081, the local Pierre server's. The live suite's
(`LiveTests/Info.plist`) carries it the same way, which is how it reaches the live stack the app
under test was built against (see "The live suite"). The UI test bundle also carries
`DravrPushRelayDirectory` from `DRAVR_PUSH_RELAY_DIR`, the directory the gate's push relay watches
(see "Push"); the gate sets it on every simulator test run.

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

No environment variable is read at run time. Four are read by `DravrAPI`'s live test suite, and
only there:

| Variable | Read by | Meaning |
|---|---|---|
| `DRAVR_LIVE_BASE_URL` | `Packages/DravrAPI/Package.swift` and the live tests | The server to test against, for example `http://127.0.0.1:8081`. Setting it adds the `DravrAPILiveTests` target; unset, the target does not exist and nothing is skipped |
| `DRAVR_LIVE_EMAIL` | the live tests | An **active** account on that server (a pending one is refused the conversation list) |
| `DRAVR_LIVE_PASSWORD` | the live tests | Its password |
| `DRAVR_LIVE_STREAM` | `Packages/DravrAPI/Package.swift` | `1` also compiles the chat turn test, which sends one real message and costs one LLM turn; any other value or unset leaves it out of the target |

A rejected base URL is never written to the log: a URL that carries `user:password@` or a query is
one of the rejections, so the log names the Info.plist key and the defect, not the value.

### Privacy manifest

`App/Resources/PrivacyInfo.xcprivacy` ships in the app bundle. It declares no tracking, one
required-reason API (`UserDefaults`, reason `CA92.1`: the coach's page last shown, which the app reopens on), and four collected data types, all linked to the person and used for app
functionality only: health data (the check-in's answers and a coach's health check, sent to the server), the email address and the user id that signing in stores on the device
(`DravrAPI`'s `UserInfo`), and the device ID: the install's `identifierForVendor` and its APNs token,
which the server keeps to push to this device. A change that starts using another required-reason API (file
timestamps, …) or collecting another data type updates it in the same change; see `AGENTS.md`,
"Privacy manifest".

A reply's route is drawn on Apple Maps (MapKit): a static `MKMapSnapshotter` picture in the thread
and an interactive `Map` when the person taps it. Apple receives the area shown, and the app says
so in the catalogue's words (`companion.thread.route.privacy`): under the full-screen map, and on
every card behind the info button in the map's top corner ("About this map"), clear of the Apple
Maps logo the picture carries, whether the map loaded or not, rather than spelled out under each
card of a thread. A map that could not load asks Apple Maps again by itself, with no tap: when the
device's network path comes back online (`NWPathMonitor`, followed only while a card has no map)
and when the app returns to the foreground (`RouteMapLoader`). The app asks for no location
permission and shows no position of the device: the track comes from the server, and no
`NSLocationWhenInUseUsageDescription` is declared.

### Entitlements

`App/Dravr.entitlements` carries the App Group, `aps-environment` and
`com.apple.developer.devicecheck.appattest-environment`, both set to `development`. App Attest is
what lets a device prove to the server that a sign-in comes from this app; without the entitlement
`DCAppAttestService` reports no support and the sign-in sends no evidence. A Debug simulator build
is ad-hoc signed, which gives the app its simulated entitlements (the Keychain works), and the
Simulator never attests. The file stays at `development` because distribution signing rewrites
both values: the App Store profile allows `production`, and a TestFlight build carries
`aps-environment` and the App Attest environment as `production` (see "Publishing to TestFlight").
The server accepts an App Attest key from either environment and records which one it was.

## Building and testing

No build below is signed for a device; a TestFlight build is, by its own procedure (see
"Publishing to TestFlight"). A Debug simulator build is ad-hoc signed by the project
(`CODE_SIGN_IDENTITY = "-"`, "Sign to Run Locally", no certificate or profile), so the app has its
entitlements and the Keychain answers: a session survives a relaunch, as on a phone. The gate and
CI pass `CODE_SIGNING_ALLOWED=NO`, as do the commands below; leave it off to run the app on a
simulator with its Keychain (Xcode's Run does). Build output goes to the git-ignored `.derived/`
directory. `just test <Package>` and `just build [Scheme]` run the first and the last two forms.

```bash
# One package's tests on the Mac, no simulator (the same form works for Tools/<Name>)
swift test --package-path Packages/DravrFoundation --scratch-path .derived/spm/DravrFoundation --disable-xctest

# DravrAPI against a real server: sign-in, restore, refresh, logout (see Packages/DravrAPI/README.md);
# add DRAVR_LIVE_STREAM=1 to send one chat turn as well, which costs one LLM turn
DRAVR_LIVE_BASE_URL=http://127.0.0.1:8081 DRAVR_LIVE_EMAIL=… DRAVR_LIVE_PASSWORD=… \
    swift test --package-path Packages/DravrAPI --scratch-path .derived/spm/DravrAPI --disable-xctest

# The app, with its extensions and the embedded watch app
xcodebuild build -project Dravr.xcodeproj -scheme Dravr \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath .derived/xcode CODE_SIGNING_ALLOWED=NO

# The watch app alone
xcodebuild build -project Dravr.xcodeproj -scheme DravrWatch -sdk watchsimulator \
    -derivedDataPath .derived/xcode CODE_SIGNING_ALLOWED=NO
```

### UI tests and the scripted server

The end-to-end tests sign in for real: the app opens the hosted sign-in page, and a scripted server
that the UI test runner itself runs on loopback (`UITests/ScriptedServer.swift`) answers it with the
redirect to the app's callback, then serves the signed-in routes in the shapes of the captured
server bodies. CI runs no Dravr server, and a local Pierre answers turns only through a paid LLM
tier. Two routers script it:

- `UITests/ScriptedPierre.swift` (with `+Starters`), for `ThreadUITests`, `ThreadVoiceUITests`,
  `ThreadStartUITests` and `RouteUITests`: home, the thread and its turns, with the
  stream held or failed where the test says. The tests drive send, "Sending…", Stop, the streamed
  reply, a turn the server refused before it began and Retry,
  reading back with the way down in the dock, the keyboard, and a
  history row's chart, table and plan card (the captured `scene-blocks.message.json` of
  `DravrChat`'s fixtures, served as it is) with the evidence sheet behind a chip, and a history row's
  route (`photograveur.route-loop.json`), whose info button says who draws the map and whose map
  opens full screen and closes again. An empty thread is offered the starters of
  `GET /api/chat/starters` (`+Starters`: the three the platform's own test reads for an athlete
  with an empty profile, in `StartersResponse`'s shape); a starter's postback is stored as its
  words, as the server resolves it, and the server keeps every content sent (`sent`).
- `UITests/ScriptedAccount.swift`, for `TodayUITests`: one athlete's empty home and plan week. The
  test lands on Today, flicks it, and does the same on Plan, with a plan; the
  account without one serves the wire contract (`LiveTests/WireContractTests.swift`).
- `UITests/ScriptedCoach.swift` (with `ScriptedCoachBodies` and `ScriptedCoachRoster`), for
  `CoachHomeUITests` and `CoachUITests`: a coach with Léa's room of one athlete and a marathon group.
  The athletes follow the day's first answer, so they never change places under a finger. The home
  counts five who need the coach and opens on Inès, in pain; a face of the strip shows that athlete's
  card; Valider sends the call and the card gives way to its confirmation; Handled takes Jade out of the
  count and Undo puts her back; Noah and Sami, with nothing waiting, are under « Doing fine »; a digest
  that cannot be read offers Retry; Léa's room draws the agent's
  private note in the lane, keeps its end above the composer when the keyboard rises (at the largest
  text size too), and sends « Dravr only » to the coach's own thread, never to the room; Tom, with no
  room, opens the coach's own thread; an account with coach access and no group, and an
  athlete, get no coach UI. The roster rows copy every field of a live roster row; Elsa, at
  `terms_pending`, is listed with the Terms line, opens nothing, and nothing is read about her. Its read
  marker refuses with 404, as the server does, a message id the conversation does not hold and an
  entry of another room, so a marker sent to the room for a row of the private lane fails the room
  test. `GET /api/coach/unread` counts Léa until the room's marker passes her newest words: her
  row carries the unread dot, reading her room sends `up_to_entry_id`, and back on the roster the dot is
  gone. With `ScriptedCoach+Own`, for `CoachPagesUITests`: the coach's own thread, listed or not there
  yet, whose morning brief ends with the server's links to the athletes to handle (one of whom stopped
  sharing since), and their own Today.
  With
  `ScriptedCoach+Draft`, for `CoachDraftUITests`: the agent's draft of Léa's plan rewrites her
  Thursday and adds a Friday session, and her lane draws the draft card, whose two answers stay on
  screen at the largest text size. Its publish and revert routes answer as the server does, for the
  wire contract (`WireContractTests.testCoachDraftRoutesKeepTheirShape`); what the card says and
  sends is `PlanDraftModelTests` and `PlanDraftClientTests`. With `ScriptedCoach+Training`, for
  `CoachTrainingUITests`: a coach who joined by an invitation is recorded as not training and was
  never asked the health check; `PUT /api/me/trains` and the health check's routes change what
  `GET /api/me/onboarding-status` answers next.
- `UITests/ScriptedSignIn.swift`: the sign-in routes `ScriptedPierre`, `ScriptedAccount` and `ScriptedCoach` share (the
  authorize redirect, the token, the session read, sign-out). `ScriptedAthlete` keeps its own, which
  scripts the hosted page, a suspended account's refused refresh and an ended session.
- `UITests/ScriptedAthlete.swift` (with `+Bodies`, `+Settings`, `+Plan` and `+Legal`), for the athlete flows: one athlete
  a test steers while the app runs. It answers with bodies recorded from a live server
  (`UITests/Recorded.swift` reads them): package fixtures the UI test bundle carries as resources
  (`project.yml` lists them) and the captures in `UITests/Recorded/` that no package test needs
  (`athlete.account-deletion-preview.json`, `deletion-password-incorrect.json`, `coach.group.json`,
  `athlete.group-now.json`, and `hosted-sign-in.html`, the hosted page with its prefilled values
  emptied). Only names, ids, dates, unread counts and row order are chosen. Some bodies follow the
  server's source instead of a capture, because no capture holds them: the 403 `AccountSuspended`
  (the pending capture's envelope with the code and message of `crates/pierre-core/src/errors/mod.rs`),
  the refresh refused `access_denied` with its `reason` (`crates/pierre-routes-auth/src/token_errors.rs`:
  `account_suspended` for a suspended account, whose refresh token stays good),
  a correction entry of a group transcript (`crates/pierre-server/src/routes/chat/group_transcript.rs`),
  and the legal acceptance (`+Legal`): the user's `legal` status, the 403 `LegalAcceptanceRequired`
  and the answer of `POST /api/user/legal-acceptance` (`crates/pierre-core/src/models/legal_acceptance.rs`).
  The test can change the account's standing, end its session, show the hosted page, make home's
  list answer 503 or drop the connection, turn the account's day, and kill the
  Strava connection while the sign-in service is down (`breakStrava`: the recorded Strava card asks
  for a reconnect with seats free, the credential sign-in is refused `sign_in_unavailable` and the
  browser sign-in catalogue answers 503, both in the API's envelope as
  `crates/pierre-routes-auth/src/sciotte.rs` writes them, and Strava's authorization goes through). The athlete
  is a member of the coached group `GET /api/groups/mine` names; its list holds their room there
  archived, so home opens none, except under `.unfiledRoom`, where the list holds no row for it until
  the app opens it (`POST /api/chat/groups/{id}/room`, 201 then 200). The coach relationship's sharing
  and consents start as recorded (all three one-time notices due) and keep the answers the app sends,
  as the server's rules keep them (`ScriptedCoachNotices`): an answer clears its notice, and stopping
  sharing clears every one. `refuseConsents()` makes every later `PUT …/coach-consents` the server's
  refused grant (403 `PermissionDenied`, `details.reason` `consent_grant_needs_app`, the message
  `require_app_for_grant` writes), storing nothing.

Every screen a UI test reaches is audited where it is reached (`auditScreen`,
`UITests/AccessibilityAudit.swift`), and its screenshot is attached to the result bundle. XCTest's
`performAccessibilityAudit` runs for the types in `gatingAuditTypes`, whose findings fail the test:
`trait`, the one type no screen raises, light or dark. A type joins the set once no screen raises it
(`feature-phases.yaml` ledgers the rest); no element is ever excused. The other six types (clipped
text, hit region, contrast, dynamic type, element detection, element description) raised about 340
findings on one run and fail nothing, at about 7 s of audits per screen, so they run only in a build
with `DRAVR_ACCESSIBILITY_REPORT=YES`: locally on a UI part
(`DRAVR_GATE_PART=ui-1 DRAVR_ACCESSIBILITY_REPORT=YES scripts/ci/pre-push-validate.sh`), and in CI on a
run started by hand with the `accessibility_report` input. Their findings, one line each naming the
screen, the type, the element and the audit's description, go into an `accessibility findings`
attachment. CI uploads every UI part's result bundles, green or red, as `gate-logs-<part>`.

| Suite | Test | What it proves |
|---|---|---|
| `SessionUITests` | `testSignInReachesHomeAndSignsOut` | The hosted page's code is redeemed once and lands on home; signing out says so and asks the server to revoke the refresh token |
| | `testClosingTheHostedPageLeavesSignInWithoutAnError` | Closing the hosted page (the recorded page) is not a failure: sign-in is back, enabled, with no error and no code redeemed |
| | `testAnEndedSessionAsksToSignInAgain` | A session the server ends (401 `AuthInvalid`, refresh 400 `invalid_grant`) is found on the return to the app: "Sign in again" with the reason, after the refresh token was tried; signing in again opens home |
| | `testPendingAccountChecksAgainAndOpensOnceActive` | A pending account waits on its screen, which offers to write to support ("Need help? Email support"); Check again asks the server, says "Still waiting", and opens home once the account is approved |
| | `testSuspendedAccountShowsTheSuspendedScreenAndSignsOut` | An account suspended mid-session (403 `AccountSuspended`) loses the thread to the suspended screen, which names Dravr support and `support@dravr.ai`; Email support starts the email (with no mail app, as on a simulator, an alert gives the address), and Sign out signs out |
| `LegalUITests` | `testOutstandingAccountAcceptsTheTermsAndLandsHome` | An account owing its first Terms and Privacy acceptance (`user.legal` blocking, every other route 403 `LegalAcceptanceRequired`) lands on the accept gate with sign-out reachable; the button waits for the box; accepting posts the shown versions, `age_16_plus` and `surface: ios`, and home opens on the same session |
| `LegalUITests` | `testAnExistingAccountIsAskedWithoutAChangeOrADay` | An account that existed before the Terms were required (`user.legal` with `ask_only`, not blocking, no `effective_at`) is asked over a usable product: the notice asks for a first agreement, says neither that the documents changed nor a day to meet, and closing it opens home |
| `ThreadVoiceUITests` | `testTheOwnThreadSpeaksAsDravrAndTellsWhoAnswered` | In the athlete's own thread the header, every reply and the composer name Dravr with no "agent" tag; the header alone also names the agent that leads, and no reply shows a specialist's title; a tap on a reply's byline opens "Answered by" the specialist its row names (`answered_by_title`), another specialist's for a reply an `@mention` handed it, and a tap away closes it |
| `ThreadLeadUITests` | `testTheHeaderNamesTheLeadAndFollowsASwitch` | The own thread's header is one button of 44 pt or more naming Dravr and the agent that leads; a tap sends `/agent`, shown as « Change agent » before the answer and after the server stored it; while that turn runs a second tap sends nothing; the card's button switches the agent and the header names the new one, a long name, with the thread still open |
| | `testTheHeaderFollowsATopicAndARotation` | A new topic keeps the agent's name and reads it again; a turn that moves the person to another thread of theirs names the agent there, and a switch made there shows |
| | `testTheHeaderIsPlainWhileNoAgentIsNamed` | On a server that names no agent (`agent_title` null) the header is Dravr alone and is no button |
| `RoomsUITests` | `testRoomsListOpensARoomAndClearsItsUnread` | Several threads in the server's order with their unread counts and last message; the athlete's own thread is listed as Dravr, its agent's last words with no name before them; search narrows the list, finds the own thread by "Dravr", and says when nothing matches; a group room shows members under their names and the coach's correction under its heading; opening it moves the read marker, and back on the list its badge is gone with no failure reported |
| | `testFailedReadsOfferRetryAndRecover` | A first read the server refuses says so with Retry; a refresh that reaches no server and one the server refuses each show the bar, worded for its cause, over the rows already read; Retry clears it |
| `SettingsUITests` | `testSettingsReadsTheAccountItsCoachAndItsDataSources` | The profile, the coach from `/api/groups/mine`, nothing unbacked ("Apple Health", "Export Data", …); the coach's screen, its summary of what the coach sees, past its one-time notices, with the switches the web's Group info → Sharing writes (coach sharing, AI tools, missed sessions, routine detection) enabled and wellness and health records shown as they stand, not as switches, and the read log; data sources with the connected one apart, WHOOP's terms (its card says a consent is required) holding Continue until accepted, Intervals.icu's sheet |
| | `testSettingsOffersTheLanguageTheHelpCenterAndSupport` | Language is a row whose value is the language the app is shown in ("English") and which opens the Settings app through `UIApplication.openSettingsURLString`, the address of Dravr's own page there, where iOS offers a language for Dravr alone; its footer says so. The test checks that the Settings app comes forward and keeps its screenshot: the iOS 27.2 simulator shows the Settings root, not Dravr's page. Help links the help centre (`dravr.ai/docs`, the web's `HELP_URL`) and Email support, whose row shows `support@dravr.ai` and which, with no mail app, gives the address in an alert |
| | `testSettingsLinksThePrivacyPolicyAndTheTerms` | Legal documents lists "Privacy policy" and "Terms", each row carrying its page (`dravr.ai/privacy`, `dravr.ai/terms`) as its accessibility value; the privacy policy opens in Safari and Settings is where it was on return (App Store guideline 5.1.1(i)) |
| `NotificationDoorUITests` | `testTheAthleteChoosesToBeToldInThisApp` | An athlete a chat app reaches opens Settings → Notifications on « Both » and chooses « This app »: the choice is written (`PUT /api/notifications/door`), the system asks to allow notifications, and the line under the choices follows the door the server stored |
| `CoachSharingUITests` | `testCoachNoticesTakeAnAnswerAndLeave` | The coach's screen is titled with the coach's name and leads with the summary of what the coach and their AI tools get; a member who shares with a human coach and never answered finds the coach's one-time notices under it, each a short statement whose whole text "What this shares" opens; Keep on shows the notice's whole text in the consent sheet, and Cancel there sends nothing; Keep on and Keep sharing allowed in the sheet, and Not now at once, each send the web's PUT (`missed_session_check: true`, `routine_detection: false`, `consent: true`), close their own card only, and are confirmed in the web's toast words ("Sharing updated", "Sharing on") |
| | `testARefusedAnswerIsSaidAndItsNoticeStays` | An answer the server refuses as a grant made outside Dravr's app (403 `PermissionDenied`, `consent_grant_needs_app`) is said under the notices in words that say nothing changed and to make the choice on the web, sent once, confirmed never, and its notice stays answerable |
| | `testTheSharingSwitchesWriteWhatTheWebWrites` | The routine detection switch turned on shows its whole text in the consent sheet and sends nothing until Allow, then `routine_detection: true` alone, and holds on with "Sharing updated"; the AI-tools switch cancelled in the sheet sends nothing and stays off; coach sharing turned off sends `consent: false` at once, says "Sharing off", the notices the server no longer owes are gone, and the summary says the coach's AI tools lost access too; each read in the log says what it reached |
| | `testAccountDeletionEndsSignedOutWithTheReceipt` | Deletion asks for the email and the password; the address to type is said until it is typed; the server's `password_incorrect` is said under the form and scrolled into view with the field it is about, the refused password kept in its field under its visible name, its placeholder saying only that it is "Required" (never the name a second time); each line is scrolled to, so the walk holds at any text size; the deletion that goes through ends signed out with the server's receipt |
| `CoachPagesUITests` | `testACoachWhoTrainsSwipesToTheirOwnSideAndBack` | A swipe and a tap on a label each change page; « Athletes » says something waits and « Me » carries no mark; « Me » holds the brief and the Today strip; the brief, read ahead of the swipe as a `peek`, is marked read only once it is on screen |
| | `testTheStripOpensTheCoachsOwnToday` | The strip on « Me » is one button saying its whole sentence, with nothing inside it for VoiceOver, and opens the Today sheet, with the week and the steps of the coach's own session |
| | `testACoachWhoDoesNotTrainHasTheirThreadAlone` | « Me » is the thread and its composer, with no strip |
| | `testTheTrainingSettingDecidesWhatTheirSideHolds` | « I train too » turned on in Settings brings the strip to « Me » with no relaunch; turned off, it goes and the thread stays |
| | `testTheBriefsLinkOpensTheAthletesRoom` | A name in the brief opens that athlete's room in the app, the server is told, and back returns to « Me » |
| | `testTheBriefsLinkToSomeoneNotSharingOpensTheWeb` | The brief's link to an athlete who stopped sharing opens their page in the browser, and the server is told of no opening |
| | `testAThreadIsOpenedOnlyOnceTheCoachIsOnTheirSide` | A coach with no thread of their own gets one on going to « Me », once, and not before |
| | `testTheAppReopensOnTheLastPageAndACheckInOpensOnTheirSide` | A relaunch reopens the page last shown; `dravr://check-in` opens the check-in over « Me » |
| | `testACheckInLinkThatLaunchesTheAppOpensItOnTheirSide` | The same link, opening the app from nothing after « Athletes » was shown last, opens the check-in over « Me », and the page under it is « Me » |
| | `testACheckInLinkAsksNothingOfACoachWhoDoesNotTrain` | For a coach who does not train the link opens « Me » and no check-in |
| | `testACreatedGroupOpensOverTheirSide` | A reply on « Me » that creates a group opens the group's thread over it |
| | `testAReplyOnTheirSideLeavesTheRoomTheCoachOpened` | The same reply, landing once the coach opened an athlete's room, leaves them in that room |
| | `testThePagesHoldInLandscape` | Turned on its side from either page, the phone stays on that page, which fills the screen with its composer inside, and turned back it is still there |
| `CoachTrainingUITests` | `testAnInvitedCoachSaysTheyTrainAndAnswersTheHealthCheck` | Settings asks a coach whether they train too; an invited coach reads as not training and is offered no health check; turning it on sends `trains: true` and opens the health check, which cannot be sent before every question has an answer, says what a yes changes, posts the answers and is not offered again |
| | `testAHealthCheckPutOffStaysOfferedInSettings` | Closing the health check sends nothing and keeps the setting on, and Settings offers the check; turning the setting off takes the offer away; back on, « None of these apply » answers it in one tap and completes the step |
| | `testAnAthleteIsNotAskedWhetherTheyTrain` | An athlete's Settings has no such switch |
| `TodayZoneUITests` | `testTodayFollowsTheAccountZoneAndTurnsWithItsDay` | With the device (`TZ=Pacific/Kiritimati`) a day ahead of the account (`Pacific/Honolulu`), Today and the plan read the account's today; when the server's today turns, the return to the app reads the new day, the week holding it included |
| `PlanEditUITests` | `testASessionMovesAndComesBack`, `testASessionOpensFromTodayAndComesBack`, `testASessionIsRewrittenThenRested`, `testTheSessionHoldsAtTheLargestTextSize`, `testTodaysSessionOpensAtTheLargestTextSize` | A session of the week opens, and today's opens from Today the same way, by its headline or its row in the timeline; moved to tomorrow, the server gets the move, the page it was opened from says it and Undo brings it back; a new title saves and shows; made a rest day after that, it offers no Undo, which would lose the first edit; at the largest text size every change is reachable |
| `WeekUITests` | `testTheWeekPagesWithinThePlanAndComesBack` | The Plan tab pages a week at a time: forward to the plan's last week and no further, back with « This week », back into the history, each page read from the calendar by its Monday; a switch to Today and back keeps the week paged to |
| | `testAPlanCardsLaterWeeksOpenTheWeekView` | In the athlete's own thread, the plan card's « 4 more weeks in the plan » is a button that shows the Plan tab at the first of those weeks |
| `TodayStatesUITests` | `testARestDayReadsAsRest` | Today reads `GET /api/me/today`, and rest heads the day under its symbol, taller than its detail. The day the server picks, a `304` keeping the day held and a failed provider refresh are `TodayWordsTests` and `TodayStoreTests` |
| | `testAWaitingCheckInOpensFromTodayAndSaysWhenItWasAnswered` | A check-in the day asks and the athlete has not answered heads Today; its row opens the check-in; once sent the row says "Check-in answered" with its time, and opens the answer while it can change |
| `ConnectUITests` | `testARefusedSignInEndsOnTheStravaAuthorization`, `testEveryDataSourceShowsItsOwnTile` | A dead Strava card reconnects in the platform's order: the credentials first, under why Dravr asks and what happens to them, the provider's page tried at once when the sign-in cannot complete, then, with the page unavailable, "Couldn't sign in to Strava" with its reason, "Authorize with Strava" and what it does, and "Try again with your password" (no second try of the page); the authorization starts marked `sign_in_blocked` and connects the card. Every data source shows its own tile, and no mark is read out |
| `ConnectLinkUITests` | `testAGarminLinkOpensItsConsentsThenItsPage`, `testALinkOpenedSignedOutOpensOnceSignedIn`, `testALinkToAConnectedCardSaysItIsConnected`, `testTheSameLinkOpenedAgainOverItsConsentsStartsAgain`, `testTheSameLinkOpenedAgainOverItsPageStartsAgain`, `testACoachOpensTheLinkToo`, `testALinkNamingNoSignInSaysItIsNotOffered` | `dravr://connect/garmin` opens the data sources on Garmin's consents, then Garmin's page with no credentials form and none sent; opened before sign-in it waits for the account; a connected card is said connected; the same link opened again over its consents brings them back unticked, and over Strava's page loads the page again; a coach's account opens it too; `dravr://connect/whoop` opens the data sources saying it is not offered |
| `AppearanceUITests` | `testMainScreensHoldInDarkAtTheLargestTextSize` | In dark at Accessibility XXXL: sign-in, Today with its tabs and its check-in row, the threads list (the last row scrolls wholly clear of the tab bar), the failure bar and Settings draw on a dark surface, with key labels inside the screen and drawn in full (Vision reads each label's last word in its own pixels), and key controls hittable and 44 pt tall |
| | `testCoachScreenHoldsInDarkAtTheLargestTextSize` | In dark at Accessibility XXXL: the coach's screen draws its summary, a notice's short statement and a held consent's row in full, its notice answer and sharing switch hittable and 44 pt tall; the consent sheet Keep on opens draws dark with its whole text, and its Allow and Cancel are reachable and 44 pt tall |
| | `testTheThreadsFootStaysSmallAtTheLargestTextSize` | In dark at Accessibility XXXL a coach's own thread keeps its foot small: the Today strip is one line (at most 10 % of the screen, 44 pt or more) that draws the start of the session's title, and with the idle composer it takes at most 30 % of the screen; writing puts the strip away and grows the composer until Vision reads its whole placeholder |
| | `testTheOwnThreadsHeaderHoldsInDarkAtTheLargestTextSize` | In dark at Accessibility XXXL the own thread's header, led by an agent with a long name, is a button inside the screen, 44 pt or more, and Vision reads both of its lines whole |
| `AthleteTabsUITests` | `testTheAppOpensOnTodayAndCountsUnreadMessages` | The app opens on Today; the Dravr tab's badge counts the unread messages of every thread, and a room read comes off it; the tab keeps the thread it was left on |
| `ThreadStartUITests` | `testAnEmptyOwnThreadOffersTheServersStarters` | The athlete's own empty thread says what it is for and offers the starters `GET /api/chat/starters` ranked, read once; a tap sends the starter's postback (`uc:0:about_me_more`), the thread shows the words it stands for and the reply, and the starters give way |
| `RouteUITests` | `testReplyDrawsItsRouteAndOpensItFullScreen` | A reply's route card says what its map shows; who draws the map and what Apple receives is behind its "About this map" button, never spelled out under the card; card and button come through a return to the foreground, and the full-screen map carries the note |

The gate runs on the first iPhone simulator of the newest runtime, which every gate on the Mac
picks. When several sessions gate at once, give each its own device:
`DRAVR_GATE_SIMULATOR=<udid> scripts/ci/pre-push-validate.sh`.

`DRAVR_ACCESSIBILITY_REPORT` (`YES` or `NO`, default `NO`) is handed to every test build as the build
setting of the same name, which the UI test bundle's Info.plist carries as `DravrAccessibilityReport`:
`YES` runs every accessibility audit type and attaches the findings of those that do not gate.

`AppearanceUITests` runs in its own pass with the simulator set to dark (`xcrun simctl ui <id>
appearance dark`): `XCUIDevice.appearance` leaves the iOS 27 runtime's appearance unchanged. The gate
does this (`dark_ui_tests`); to run it yourself, set the simulator dark first and back to light after.

The server must not take 8081, the local Pierre server's port, so the app under the UI tests is
built against another loopback port. The gate picks a free one from its process id
(`free_loopback_port` in `scripts/ci/lib.sh`) and passes it to both test runs as
`DRAVR_API_BASE_URL` (`SCRIPTED_SERVER_URL` in `scripts/ci/pre-push-validate.sh`). To run them
yourself, do the same:

```bash
xcodebuild test -project Dravr.xcodeproj -scheme Dravr -destination 'platform=iOS Simulator,name=<iPhone>' \
    -derivedDataPath .derived/xcode CODE_SIGNING_ALLOWED=NO -only-testing:DravrUITests \
    DRAVR_API_BASE_URL=http://127.0.0.1:24117
```

Each test starts with `launchApp(.signedOut | .athlete | .coach)` (`UITests/LaunchState.swift`).
The first launch of a run that signs in relaunches the app once to measure whether the build keeps
its session. The unsigned build the gate and CI test keeps none, so there no test signs out at its
end, which saves the trip through Settings, about 18 s a test. A signed build keeps the session in the
Keychain, so there each test signs out when it ends, as before, and the next one starts on sign-in:
a session kept into the next test would be the last test's account, and ending it at that launch
would reach the next test's server.

### The live suite

The scripted servers prove what the app does with a body of the server's shape; only a real server
proves the shape, the order of the routes, and what the server does with what the app sends. The
live suite (`LiveTests/`, target `DravrLiveTests`, scheme `DravrLive`) drives the real app against a
real seeded Pierre built from dravr-platform. The gate compiles it (tier 7) and never runs it;
`scripts/e2e/live.sh` runs it:

```bash
scripts/e2e/live.sh               # up, test, down: down runs on every exit, failure included
scripts/e2e/live.sh up            # only the stack, for iterating; `test` and `down` follow it
scripts/e2e/live.sh --model       # with a model: Copilot through embacle, the tier dev runs
```

What it does, in order:

1. Adds a detached worktree of dravr-platform at `LIVE_PLATFORM_REF` (default `origin/main`) under
   `.derived/live/platform`, from `DRAVR_PLATFORM_REPO`, else the sibling `../dravr-platform`, else a
   clone of the public repository under `.derived/live/platform-repo`. Its `target` is a link to
   `.derived/live/cargo-target`, which outlives the worktree, so a second run rebuilds only what
   the ref changed.
2. Writes the worktree's `.envrc` from the platform's committed `.envrc.example`, then this run's
   port, a fresh master key, `BASE_URL` on the same port and the model chain. Nothing of a
   developer's own `.envrc` is read, and the platform's scripts run with a cleared environment
   (`stack_env`: the tool paths and nothing else), so a shell with that file loaded hands the stack
   none of it: its messaging tokens would start a second bot against the real channels. With
   `--model`, the chain is `copilot_sdk=<model>`, the platform's own Copilot tier through embacle,
   with the settings dev runs it with (see "A model run" below). With `PIERRE_LLM_CHAIN` set, it
   and the credential variables its providers read (`chain_credential_vars` in the script) are
   copied from the caller's environment, and no other: a key in the shell the chain does not name
   could otherwise change how a tier signs in. With neither, the chain is
   `local=no-model-answers` on a loopback port nothing listens on: every turn fails at once, the
   same way on every machine.
3. Runs the platform's own `bin/setup-db-with-seeds-and-oauth-and-start-servers.sh` with
   `HTTP_PORT` on the first free port of 8091-8099 (`LIVE_PORT` picks one; 8081 never) and
   `PIERRE_AGENTS_DIR` on the agents of the dravr-contremaitre revision the platform pins, which
   cargo has already fetched: the same build, seeds and dev fixture every platform developer runs.
4. Builds the app and the suite with `DRAVR_API_BASE_URL` on that port (`.derived/xcode-live`,
   signed to run locally, so a session survives a relaunch) and runs, on a simulator made for the
   run from the gate's choice and deleted after it (`LIVE_SIMULATOR` names one to use instead):
   another checkout's UI tests on a shared simulator terminate this run's app mid-test. It runs the
   wire contract, then the signed-in tests, then the turn
   tests of the stack's mode, each with its result bundle in `.derived/live/<run>.xcresult`; then
   `DravrAPI`'s own live suite on the Mac (sign-in, restore, refresh, logout, and with a model one
   streamed turn).
5. Copies the stack's logs to `.derived/live/logs/platform/`, stops the stack with the platform's
   `bin/stop-all.sh` and removes the worktree.

The accounts are the platform's seed constants, read from the worktree at run time (the setup
script's `user create` lines, `MOBILE_TEST_PASSWORD` and `DEMO_USER_PASSWORD`), never written here.
`DRAVR_LIVE_<ROLE>_EMAIL` and `_PASSWORD` replace one (`scripts/e2e/live-accounts.sh`). Before the
build, `live.sh` signs each account named that way in with the platform's
`scripts/auth/first-party-sign-in.sh`, reads its session and signs it out: one that owes the Terms
of Service and Privacy Policy stops the run, named with its role (the seeds accept them when the
setup script creates them):

| Role | Default account | Why that one |
|---|---|---|
| `ATHLETE` | `planathlete@pierre.dev` | no thread until the app opens one, a live season, a group coach |
| `COACHED` | `coach-home-00@pierre.dev` | a member of a group a human coach runs, with a Strava source |
| `MEMBER` | `coach-home-01@pierre.dev` | another member of a coached group: the list test opens its room and a personal thread, which would take `COACHED` off the one thread its turns land on |
| `ROOMS` | `plancoach@pierre.dev` | a coach of one squad whose athlete shares with no source connected (`no_source`), a thread about her, no plan of their own |
| `NOTICE` | `mobiletest@pierre.dev` | TrainingPeaks and COROS armed to ask for their exposure notice |

The tests, by class:

| Test | What it proves |
|---|---|
| `WireContractTests.testSignInAnswersKeepTheirShape` | The token answer, the session read and the authorization callback of a real sign-in have the shapes `ScriptedPierre` and `ScriptedAccount` serve |
| `WireContractTests.testPlanReadsKeepTheirShape` | `GET /api/me/training-plan` and `GET /api/me/calendar` of an athlete with a season, and the plan of one with none, have the scripted shapes |
| `WireContractTests.testThreadRoutesKeepTheirShape` | Opening a topic, the list, the personal thread, its messages, the read marker, Stop, a turn's event stream frame by frame, the rows the turn left, `/reset`'s stream and rows, and logout have the scripted shapes and statuses |
| `WireContractTests.testOwnPlanEditsKeepTheirShape` | A session the test adds to the athlete's plan is rewritten, a stale edit is refused with `session_moved`, the session moves and comes back, and restoring it removes it: the answers have the shapes `ScriptedAthlete` serves, and the seeded plan is left as it was |
| `WireContractTests.testCoachDeskKeepsItsShape` | With a session laid on the coach's draft, the digest listing that proposal, Garder's answer, a second Garder refused with nothing waiting, the roster, the unread count and an athlete opened have the shapes `ScriptedCoach` serves. An athlete shares only when the roster says `shared` or `no_source`, as the app reads it: one at `terms_pending`, `no_coach_consent` or a status the suite does not know is never opened |
| `WireContractTests.testCoachRoomRoutesKeepTheirShape` | The coach's conversation list, their own thread about an athlete, the group and its transcript have the scripted shapes |
| `WireContractTests.testCoachDraftRoutesKeepTheirShape` | With a session laid on the coach's draft, the subject-plan read proposing that date, the date put back (`POST …/draft/dates/{date}/revert`, which the contract uses to leave the athlete's own sessions live) and the publish (« Proposer à ») have the shapes `ScriptedCoach+Draft` serves. The publish follows the revert, so the plan it makes live holds the athlete's own sessions |
| `WireContractTests.testMemberRoomRoutesKeepTheirShape` | A member's groups (`GET /api/groups/mine`), their room opened (`POST /api/chat/groups/{id}/room`, 201 opened or 200 held) and the list holding it have the shapes `ScriptedAthlete` serves |
| `WireContractTests.testTheNotificationDoorKeepsItsShape` | `GET /api/notifications/door` has the fields `ScriptedDoor` serves, and the app's door written back (`PUT`) is the one in force |
| `WireContractTests.testARefusedTurnKeepsTheAPIErrorEnvelope` | The scripted 503 a turn is refused with has the body of the server's refusals (`code`, `message`, `request_id`, `timestamp`), the envelope the app reads a retry from |
| `LiveSignInTests.testAWrongPasswordIsRefusedOnThePageAndClosingItIsNoError` | The server's page refuses a wrong password itself; closed, the app is signed out on its sign-in screen with no alert and no failure notice |
| `LiveSignInTests.testClosingThePageReturnsToSignInWithoutAnError` | A page closed before signing in is no error: the button is ready again |
| `LiveAthleteTests.testSignInOpensThePersonalThreadAndARelaunchKeepsTheSession` | An athlete with no thread signs in on the hosted page and lands in the one thread the app opens, which the server then lists: their room when they are a member of a group (the seeded athlete is), else the personal thread, on the Dravr tab; three tabs and no other; a relaunch reopens it without a sign-in |
| `LiveAthleteTests.testTodayAndTheWeekRaiseTheServersToday` | On a device whose clock is on another day, the week raises the server's today in the athlete's zone, and lists seven days |
| `LiveCoachedAthleteTests.testSettingsNamesTheCoachTheServerHasAndOpensTheirScreen` | Settings names the coach `/api/groups/mine` names, and the row opens a screen titled with that coach's name whose summary says what they see, in the group the server names |
| `LiveCoachedAthleteTests.testTheMissedSessionAnswerIsStoredAndEndsItsNotice` | Not run yet (see below): written to prove that the app's real `PUT …/coach-consents` (`missed_session_check` alone), Keep on on the notice allowed on the consent sheet, or on a stack already answered the switch off and on (allowed there too), re-grants what the seeded member has, and that the server then holds the check on, stamped, and owes no notice. It puts the check back on through the API after the run, whatever its outcome |
| `LiveCoachedAthleteTests.testSettingsShowsOnlyWhatTheServerBacks` | Settings has its rows, and none the React Native app once drew with nothing behind them (health export, email updates, made-up totals) |
| `LiveCoachedAthleteTests.testDataSourcesListEveryProviderTheServerOffers` | Data sources lists every card of `/api/providers` with its description, connected or not as the server says |
| `LiveRoomsTests.testTheListHasARowPerRoomAndThePersonalThreadAndARowOpensIt` | A member of a coached group lands on the list with the room home opened for them beside their personal thread, whose row goes by the product's name whatever title the server gives it, and the server then holds that room; a row opens its thread and back returns to the list. What the list leaves out is held by `HomeLayoutTests` |
| `LiveRoomsTests.testACoachLandsOnTheirPagesAndARosterRowOpensTheAthletesRoom` | A coach lands on Athletes and Me, never the list; the roster's sharing athlete opens their room with a composer, and back returns to the pages |
| `LivePostbackTests.testAWelcomeButtonPostsItsValueAndTheCommandAnswers` | A welcome's "What can you see?" posts its value, not its label, as the next message; the server runs it as a command (`finish_reason` `command`) and the thread draws the reply with the command's own buttons. No model is involved, so it runs in every mode |
| `LiveProviderNoticeTests.testConnectStatesTheNoticeAndHoldsContinueUntilItIsTicked` | Connecting TrainingPeaks or COROS states the notice first and holds Continue until it is ticked; closing it connects nothing |
| `LiveFailedTurnTests.testATurnNoModelAnswersKeepsTheQuestionAndShowsTheServersReply` | No model: the question stays once, the reply the server files for the failed turn is shown, and no Retry offers to send a question the server holds (no-model runs only) |
| `LiveTurnTests.testAPlanQuestionStreamsUnderAStepLabelAndDrawsThePlanCard` | With a model: a plan question streams under a step label, ends with Send back, and draws the plan card (model runs only) |
| `LiveTurnRestoreTests.testATurnStillRunningAfterARelaunchIsAwaitedUntilItsReplyLands` | With a model: the app closed while a turn runs finds it running when it opens again ("is replying…"), and the reply the server wrote lands in its place, the question kept once (model runs only) |

Every test above was seen failing against a break of the behaviour it covers, planted in the app
or the scripted bodies and then removed: the token answer, the planless plan and the rows each
without one key the server sends (the three contract tests, each naming that key); the scripted
refusal in the `failed` frame's shape (the refusal contract test); closing the
hosted page reported as a failed sign-in (both sign-in tests); the session cleared from the
Keychain once saved (the relaunch, and `DravrAPI`'s live session test); the week raising the day
after the server's today; the coach section left out; an "Export Data" row added; a provider's
description left off its card; the coach's thread about an athlete listed; a button posting its
label, not its value; Continue never held; no read after a failed turn (the live and the scripted
failed-turn tests); the plan card not drawn; a read never marking a turn as awaited. The exception is
`testTheMissedSessionAnswerIsStoredAndEndsItsNotice`, written in a session with no live stack: it has
not run yet. The dravr-ios CI Live lane runs it first, after the push; its first `scripts/e2e/live.sh`
run is also to see it fail with the app's consents write left out.

**The wire contract** (`LiveTests/WireContractTests.swift`, `LiveTests/JSONShape.swift`) asks each
route the scripted routers answer of both: the router in-process, the live stack over HTTP with a
session signed in the way the app signs in (`LiveTests/LiveHTTP.swift`). Two bodies are compared by
key set and value kind, recursively, with arrays read as the union of their elements. A key or an
event the server sends and the script does not is drift, and so is a kind or a status that
differs; both fail. A key the script sends and this live body lacks is listed as not compared in
the result bundle, never failed on: the server leaves empty optional fields out
(`skip_serializing_if`), so one body cannot prove a key is never sent. So is a variant of a tagged
list (a reply block's `type`, a progress frame's `kind`) that one side holds alone: which blocks a
reply carries is its content, and each variant both sides hold is compared on its own. Today the
list holds `steps` of a plan day (no seeded season has a structured session) and, with a model,
`delta` (the model's reply came in blocks, not deltas) and the `tool` progress frames the script
never sends. Its first run found and this
branch fixed: `csrf_token` in the token and session answers, `last_message` on a list row, the
personal thread's own shape (the list's counts and agent fields are not in it), `finish_reason` and
`actions` on a row, logout answering 200 with a message, not 204, and a turn no model answers:
the server keeps the question and files its own apology as the reply (`finish_reason`
`interrupted`), where the script stored nothing and offered Retry. `ScriptedPierre`'s
`.unavailable` now does what the server does, and `.refused` is the 503 the server answers before
a turn begins, the one failure a retry is for. A command turn streams a `block` frame before
`done`, and its telemetry carries `tool_steps`; `/reset` in the personal thread rotates nothing:
it writes a divider, the command's rows and the agent's welcome (`opened_topic_divider_id`,
`welcome_message`), which the new `.topic` script does, while `.rotate` is now `/group create`,
the command that does move the person to another thread. Its runs on 2026-11-29 found two more:
platform main added `plan_thread` to a list row, and `.refused` answered in the `failed` frame's
shape, whose string `error` key the app decodes as an OAuth refusal, which offers no Retry, so
`ThreadUITests.testSendStreamsAReplyAndAFailedTurnRetries` failed; it now answers the API's error
envelope, which `testARefusedTurnKeepsTheAPIErrorEnvelope` holds to the server's.

**CI.** `.github/workflows/live.yml` runs `live.sh --model` every night at 07:23 UTC (02:23 in
Montreal) and on demand (`platform_ref`, and `copilot_model` to try another model), against
dravr-platform on the `xcode-27` runner, with the turns on `copilot_sdk`. It installs Node, and
`live.sh` installs the Copilot CLI the platform pins under `.derived/live/copilot`, the way a
local run does; the model is dev's `copilot_sdk` model, `LIVE_DEFAULT_COPILOT_MODEL` in the
workflow, since the clone the run makes has no `.envrc` to read it from. Before the suite, it points
the APNs sandbox's couriers at `0.0.0.0` as the gate's parts do (see "CI"). It needs two repository
secrets, and its run step stops with an error naming the one that is missing:

| Secret | What it is |
|---|---|
| `DRAVR_PRIVATE_DEPS_TOKEN` | Reads the private dravr-* crates among the platform's git dependencies: the token the platform's own CI uses (dravr-platform `.envrc`, `GITHUB_PERSONAL_ACCESS_TOKEN`) |
| `COPILOT_GITHUB_TOKEN` | The token dev's `copilot_sdk` tier runs on, copied from dev's Secret Manager entry `dravr-mcp-server-copilot-github-token` |

Both were set with the value piped straight from its source into `gh secret set`, never printed:

```bash
printf '%s' "$GITHUB_PERSONAL_ACCESS_TOKEN" | gh secret set DRAVR_PRIVATE_DEPS_TOKEN -R dravr-ai/dravr-ios
gcloud secrets versions access latest --secret=dravr-mcp-server-copilot-github-token --project=dravr-dev |
    gh secret set COPILOT_GITHUB_TOKEN -R dravr-ai/dravr-ios
```

**The Copilot token is a copy, so it must follow the token's rotation.** When the dev token is
rotated in Secret Manager, run the second command again, or the nightly run fails at its first
turn while dev itself is healthy. dravr-platform's `Monitor: Copilot Account Probe`
(`.github/workflows/copilot-health-probe.yml`) checks the Secret Manager token every morning and
opens an issue when it is revoked, expired or out of quota: that issue is the signal to rotate,
and to recopy here. A nightly run that fails on its turns with dev healthy is the sign of a copy
left behind.

The workflow caches the platform's build (`~/.cargo` and `.derived/live/cargo-target`) under the
platform commit, restoring the newest one when there is none for it, and builds with
`CARGO_INCREMENTAL=0`: a nightly run builds another commit than the cache's, so the incremental
cache gained little and grew the build past the hosted runner's disk. The runner then lost
communication mid-run (runs 50076086683, 50311403681) and the cache save failed with "No space left
on device" (runs 50492749586, 50631924654). The step after the restore deletes a restored
`incremental` directory, and the free disk and the build's size are printed after the restore and
before the save.

This repository is public, so the workflow is built so nothing of the secrets can leave it:

- Its only triggers are `schedule` and `workflow_dispatch`: no pull request runs it, so a fork's
  pull request never sees the secrets.
- The secrets are in the run step's environment alone, never the job's, and the private
  dependencies' URL rewrite is removed from the git configuration when the step ends.
- Before anything is published, the same step runs `scripts/ci/check-no-tokens.sh` over the logs
  (`.derived/live/logs`, the platform's server logs among them) and the result bundles, the
  bundles' zstd data decompressed, for a GitHub token's shape (`gho_`, `ghp_`, `ghs_`, `ghu_`,
  `ghr_`, `github_pat_`) and for either secret's value; and over the build cache for the values.
  A finding fails the run, and the upload and the cache save, each gated on its own audit, are
  skipped. The worktree's `.envrc`, the one file that holds the Copilot token, is never uploaded:
  `live.sh down` removes the worktree before the audit, and only the logs and bundles are paths
  of the upload. `scripts/ci/test-checks.sh` plants each kind of leak and proves the check fails.

`live.sh` reads, and nothing else of the caller's environment:

| Variable | Meaning |
|---|---|
| `LIVE_PLATFORM_REF` | The dravr-platform commit or ref to run; default `origin/main` |
| `DRAVR_PLATFORM_REPO` | A dravr-platform clone to add the worktree to; default `../dravr-platform`, else a clone of the public repository under `.derived/live/platform-repo` |
| `LIVE_PORT` | The stack's port, one of 8091-8099; default the first free one |
| `PIERRE_LLM_CHAIN` | Set: the stack runs this chain and the turn tests run (one model call per turn), with or without `--model`. Unset: `--model` runs `copilot_sdk=<LIVE_COPILOT_MODEL>`; without it no model answers and the failed-turn tests run |
| `LIVE_COPILOT_MODEL` | The Copilot model of `--model`; default the `copilot_sdk` entry of `PIERRE_LLM_CHAIN` in the platform clone's `.envrc`, the model dev runs. Only that line of that file is read, never sourced |
| `COPILOT_RUNTIME_PATH` | The `copilot-runtime` a `copilot_sdk` tier spawns; default the Copilot CLI the platform's server image pins (`COPILOT_CLI_VERSION` in its `docker/images/server/Dockerfile`), installed with `npm` under `.derived/live/copilot/<version>` and kept for the next run |
| `COPILOT_GITHUB_TOKEN`, `GH_TOKEN`, `GITHUB_TOKEN` | The token a `copilot_sdk` tier signs in with, the first one set; with none, `gh auth token`. Handed to the stack as `COPILOT_GITHUB_TOKEN` |
| `GEMINI_API_KEY`, `GROQ_API_KEY`, `ANTHROPIC_API_KEY`, `OPENROUTER_API_KEY`, `COHERE_API_KEY`, `OPENAI_API_KEY`, `OPENAI_API_BASE_URL`, `OPENAI_API_MODEL`, `CLAUDE_CODE_OAUTH_TOKEN`, `LOCAL_LLM_BASE_URL`, `LOCAL_LLM_MODEL`, `LOCAL_LLM_API_KEY` | Each copied to the stack only when a provider of `PIERRE_LLM_CHAIN` reads it |
| `DRAVR_LIVE_ATHLETE_EMAIL`, `DRAVR_LIVE_COACHED_EMAIL`, `DRAVR_LIVE_MEMBER_EMAIL`, `DRAVR_LIVE_ROOMS_EMAIL`, `DRAVR_LIVE_NOTICE_EMAIL` and their `_PASSWORD` | An account in place of a role's seeded one |
| `LIVE_SIMULATOR` | The simulator to run on, by UDID; default one made for the run (the gate's device type and runtime) and deleted after it |
| `CARGO_INCREMENTAL` | Handed to the platform's build as it is; unset, cargo's default. The Live workflow sets `0` (below) |

The test runner reads what `live.sh` hands it as `TEST_RUNNER_` variables: the accounts above, and
`DRAVR_LIVE_MODEL` (`yes` or `no`), which says which turn tests the run holds.

**A model run** (`--model`) runs the turns on the platform's own Copilot tier, `copilot_sdk`
through embacle: the Rust Copilot runtime the platform spawns over stdio, the tier dev's chain
runs behind its head and the one a platform developer's `.envrc` leads with. The stack gets dev's
`copilot_sdk` block value for value (`infra/environments/dev/main.tf` in dravr-platform, and its
live incident eval lane): `COPILOT_SDK_MCP_TOOL_CALLING=true`, so tools reach the model over the
registered MCP server; `COPILOT_SDK_PERMISSION_POLICY=deny_all`, so the runtime's own shell and
file tools stay off; `COPILOT_SDK_MAX_HISTORY_TURNS=41`, `EMBACLE_SDK_PROMPT_TIMEOUT_SECS=300` and
`EMBACLE_SDK_SESSION_TIMEOUT_SECS=60`. The runtime is the Copilot CLI the platform's server image
pins, installed the way that image installs it, not the Mac's own `copilot`: the locked
`github-copilot-sdk` crate refuses a runtime of another protocol at the handshake (`version
mismatch: server=4, supported=3–3`, which a self-updated CLI 1.0.116 answers), and the turns then
fail. It signs in with a token, never a stored login: embacle starts it in a home of its own, and
the platform's boot refuses a `copilot_sdk` head without `COPILOT_GITHUB_TOKEN`. The `gh` CLI's
sign-in (`gh auth token`, a `gho_` token) is the default. Each turn spends Copilot
premium requests on that account; the nightly CI run spends them on dev's account (see "CI" above).

### Parity with the React Native app

`dravr-ai/dravr-pitoune` carries the React Native app's end-to-end knowledge: 14 jest integration
suites (`frontend-mobile/integration/app/*.e2e.test.tsx`, a stubbed transport under the real
screens) and 55 Maestro flows (`frontend-mobile/.maestro`, a real or Expo build on a device). Each
is listed against the native test that covers it: *scripted* is a UI test the gate runs against the
scripted servers, *live* a test of the live suite against a real Pierre, *n/a* a screen the native
app does not have, with the carnet issue that brings it when one exists.

| pitoune test | What it proves | Native equivalent |
|---|---|---|
| jest `seeded-session` | An E2E-only link redeems a minted session and lands on Home; a keychain holding a session is left alone | Code redemption to home: scripted `SessionUITests.testSignInReachesHomeAndSignsOut`. The session kept across a relaunch: live `LiveAthleteTests.testSignInOpensThePersonalThreadAndARelaunchKeepsTheSession` (the gate's unsigned build has no Keychain, see "What is not here"). The seeded-session route itself: n/a by design, every native suite signs in through the hosted page |
| jest `home` | Today from the server's today; a plan body without its `plan` key or a 5xx is a failure, never "no plan"; recent activities, map, sync failure and retry | Server's today: scripted `TodayUITests`, `TodayZoneUITests.testTodayFollowsTheAccountZoneAndTurnsWithItsDay`; live `LiveAthleteTests.testTodayAndTheWeekRaiseTheServersToday`. Broken body: package `PlanDecodingTests.missingPlanKey` and `PlanStoreTests.firstFailure` (`TrainingPlanResponse` reads it as a failure, never "no plan"). Activities, map and sync status: n/a, the native home is the thread (carnet#1861) and recorded workouts appear only in Today (carnet#1862) |
| jest `activity-view` | An activity's own screen from a Home row | n/a: no activity screen; the thread's debrief card is carnet#1861 |
| jest `conversation-list-read` | One row per conversation, unread badges, opening an unread thread posts the read marker and clears its badge | Scripted `RoomsUITests.testRoomsListOpensARoomAndClearsItsUnread` (it found the return read cancelled and reported as offline, fixed in `HomeStore`); live `LiveRoomsTests`. The tab badge: n/a, neither shell has a tab bar (carnet#1861, carnet#2059) |
| jest `group-admin-controls` | Group info: agent and coach, consent switch, roles, invites, respond mode, weekly report | n/a: no group info sheet yet (carnet#1861 header sheet, carnet#1868 coach shell). The member's coach screen (Settings → coach) holds the Sharing part (carnet#1993): a summary of what the coach and their AI tools get, the three one-time notices, and the coach sharing, AI tools, missed-session and routine detection switches, each a name and one line with the web's whole text under "What this shares", each sending the web's write with its toast's words as a line under it, a failure said there; an answer that turns a sharing on or keeps one shows that whole text in a consent sheet and is sent only on Allow; wellness and health records shown as they stand, as the web grants them in their own block. Scripted `SettingsUITests`, `CoachSharingUITests`; live `LiveCoachedAthleteTests.testSettingsNamesTheCoachTheServerHasAndOpensTheirScreen`, `testTheMissedSessionAnswerIsStoredAndEndsItsNotice`. Roles, invites, respond mode and the weekly report: n/a, as above |
| jest `mcp-token-revocation` | List and revoke MCP tokens | n/a: no token screen, and no carnet issue brings one |
| jest `memory-review` | Keep or discard the agent's memory drafts | n/a: no memory screen, and no carnet issue brings one |
| jest `reconnect-banner` | One banner names the connections to reconnect | Partly: Settings' data sources carry the reconnect line (live `LiveCoachedAthleteTests.testDataSourcesListEveryProviderTheServerOffers`). The banner over the thread: n/a, carnet#1865 |
| jest `slash-command-turn` | A command turn told apart by `finish_reason`; its actions are buttons that post back | Live `LivePostbackTests` (a welcome button posts its value, the server runs it as a command, the reply's buttons are drawn); the `/reset` stream in live `WireContractTests.testThreadRoutesKeepTheirShape`; scripted `ThreadUITests.testATurnThatRotatesOpensTheNewThread` |
| jest `turn-envelope-blocks` | Prose, activity panel, scene, verdict chip and reconnect CTA from the turn's blocks | Charts, table, plan card, route, evidence sheet: scripted `ThreadUITests.testReplyDrawsItsChartTableAndPlan`, `RouteUITests.testReplyDrawsItsRouteAndOpensItFullScreen`; the plan card off a real turn: live `LiveTurnTests` (model runs). The reconnect card, its label and its link: package `ReconnectCardTests`, its target `ThreadComponentTests.reconnectTarget`. Activity panel and verdict chips: n/a (carnet#1861) |
| jest `turn-failure` | A 503 and a mid-stream `failed` frame keep the question; retry re-sends | The 503 refused before the turn began, with Retry: scripted `ThreadUITests.testSendStreamsAReplyAndAFailedTurnRetries`. The `failed` frame, where the server files its own apology and no Retry is due: package `ThreadStoreFailureTests.failureSettledByRead`, live `LiveFailedTurnTests`. The refusal's body: live `WireContractTests.testARefusedTurnKeepsTheAPIErrorEnvelope`. English only: the tests pin the language |
| jest `turn-progress` | Steps while a turn runs, the reply streamed, a running turn restored after the app reopens | Sending, Stop and the streamed reply: scripted `ThreadUITests.testSendStreamsAReplyAndAFailedTurnRetries`. A step label off a real turn: live `LiveTurnTests`. The restored turn: live `LiveTurnRestoreTests` (model runs) |
| jest `turn-transport` | One send method; the SSE body read into the transcript; error frames worded by code | Scripted `ThreadUITests` (the scripted server writes the server's frames); live `WireContractTests.testThreadRoutesKeepTheirShape` holds those frames to the server's, one by one |
| jest `turn-wire-contract` | Nothing reads the removed `X-Usage-*` headers or `is_command_response` | Live `WireContractTests`, over every route the scripted routers answer; no source names `X-Usage-*`, `is_command_response` or `card_title` |
| maestro `login/01`, `login/03` | The sign-in screen and button at launch | Every scripted test that starts signed out signs in from that screen (`UITests/LaunchState.swift`); package `AccountGateTests.signedOut` |
| maestro `login/02` | The hosted page opens; closing it is no failure | Scripted `SessionUITests.testClosingTheHostedPageLeavesSignInWithoutAnError`; live `LiveSignInTests.testClosingThePageReturnsToSignInWithoutAnError` |
| maestro `login/06`, `home/01` | A good sign-in lands on Home | Scripted `SessionUITests.testSignInReachesHomeAndSignsOut`, package `HomeTests.noThreadOpensPersonal`; live `LiveAthleteTests.testSignInOpensThePersonalThreadAndARelaunchKeepsTheSession`. The lockup back to Home: n/a (carnet#1861) |
| maestro `login/07` | Wrong credentials are refused on the page; closing it leaves the app signed out | Live `LiveSignInTests.testAWrongPasswordIsRefusedOnThePageAndClosingItIsNoError` (the refusal is the server's page, which a scripted run does not exercise) |
| maestro `home/02`, `home-sync/01` | An activity's screen; Home's sync failure and retry | n/a: as `activity-view` and `home` above (carnet#1861) |
| maestro `chat/01`, `chat/05` | The list, a thread, and back to the list | Scripted `RoomsUITests.testRoomsListOpensARoomAndClearsItsUnread`; live `LiveRoomsTests` |
| maestro `chat/02`, `chat/03` | Send disabled on an empty composer, enabled once text is typed | Live: every live send checks both (`XCUIApplication.send` in `LiveTests/LiveTurnTests.swift`) |
| maestro `chat/04` | A sent message is answered | Scripted `ThreadUITests.testSendStreamsAReplyAndAFailedTurnRetries`; live `LiveTurnTests` (model runs), `LiveFailedTurnTests` (no-model runs) |
| maestro `chat/06`, `chat/08` | A new chat from the tab bar's "+"; the header's info sheet | n/a: the server opens topics, and the header sheet is not built (carnet#1861) |
| maestro `chat/07` | One flat row per thread, search, the empty search sentence | Scripted `RoomsUITests.testRoomsListOpensARoomAndClearsItsUnread` (rows, search, no match); live `LiveRoomsTests` (rows) |
| maestro `chat/09` | No retired tabs | Live `LiveAthleteTests` asserts the shell has its three tabs and no other |
| maestro `chat/10` | A member confirms a TrainingPeaks link from Group info | n/a: no Group info (carnet#1861) |
| maestro `chat/11` | The verdict sheet behind a chip | n/a: no verdict chips; the plan's evidence sheet is scripted `ThreadUITests.testReplyDrawsItsChartTableAndPlan` |
| maestro `coach-home/01`, `coach-plan/01` | The coach's queue and publishing a draft | Publishing a draft from the private lane: package `PlanDraftModelTests.publishes` and `PlanDraftClientTests.publish`, live `WireContractTests.testCoachDraftRoutesKeepTheirShape`. The queue: n/a, carnet#1868 (coach shell) and carnet#1864 (plan) |
| maestro `discover/01`, `store/01`-`08`, `store/10` | Discover and the agent store | n/a: no store, and no carnet issue brings one |
| maestro `notifications/01` | The notification centre | n/a: native has notification preferences, not a centre (carnet#1860, carnet#1863) |
| maestro `onboarding/01`, `onboarding/02` | Forced onboarding; a coach's group step | n/a: carnet#1865 (first launch), carnet#1868 |
| maestro `settings/01`, `settings/03` | Settings renders its profile; the Account pane's status, usage, security, connected apps and sign-out | Profile and the account rows (sign-out, deletion): scripted `SettingsUITests.testSettingsReadsTheAccountItsCoachAndItsDataSources`, `testAccountDeletionEndsSignedOutWithTheReceipt`; live `LiveCoachedAthleteTests.testSettingsShowsOnlyWhatTheServerBacks`. Usage, change password and connected apps: n/a, the native settings list has no such rows and no carnet issue brings them |
| maestro `settings/02`, `settings/07` | Connections lists the providers, and back | Scripted `SettingsUITests.testSettingsReadsTheAccountItsCoachAndItsDataSources`; live `LiveCoachedAthleteTests.testDataSourcesListEveryProviderTheServerOffers` |
| maestro `settings/04`, `settings/08` | Privacy, About and Memory panes | n/a: no such panes (the version is the list's footer), no carnet issue |
| maestro `settings/05`, `settings/06` | No hallucinated rows (Apple Health, Export Data, Push Notifications, Email Updates) and no hard-coded stats | Scripted `SettingsUITests.testSettingsReadsTheAccountItsCoachAndItsDataSources`; live `LiveCoachedAthleteTests.testSettingsShowsOnlyWhatTheServerBacks` |
| maestro `settings/09` | Privacy's analytics consent and "Who read your data" | The coach's read log: scripted `SettingsUITests`, live `LiveCoachedAthleteTests`. The Privacy pane: n/a, no carnet issue |
| maestro `settings/10`, `settings/11` | TrainingPeaks and COROS state their notice and hold the connect until it is ticked | Live `LiveProviderNoticeTests`; the same rule against WHOOP's recorded card: scripted `SettingsUITests` |
| maestro `settings/12` | Apple Health sync | n/a: carnet#1865 |
| maestro `synthetic-provider/01`-`05` | Analytics questions answered from synthetic activities | The server's tools, not a screen: one real model turn is live `LiveTurnTests`; no per-tool native test |
| maestro `visual/00` | Screenshots of each surface in both schemes | Scripted `AppearanceUITests` asserts the layout facts in dark at the largest text size |
| maestro `voice-input/01`-`03` | Voice input | n/a: no voice input, and no carnet issue brings it |

Native tests with no pitoune counterpart: scripted `SessionUITests.testAnEndedSessionAsksToSignInAgain`,
`testPendingAccountChecksAgainAndOpensOnceActive`, `testSuspendedAccountShowsTheSuspendedScreenAndSignsOut`,
`LegalUITests.testOutstandingAccountAcceptsTheTermsAndLandsHome`, `RoomsUITests.testFailedReadsOfferRetryAndRecover`, `ThreadUITests.testReadingBackHoldsPositionAndOffersTheWayDown`,
`testKeyboardUpShortThreadReadFromTheTopOffersTheWayDown`, and the contract tests of `WireContractTests`.

Left out: pitoune's fixtures as data. Their bodies are web shapes from before the TurnEnvelope work;
the scripted athlete serves bodies recorded from a live server, and the wire contract holds
`ScriptedPierre`, `ScriptedAccount`, `ScriptedCoach` and the scripted athlete's member routes to the server's.

### The gate

```bash
just gate      # scripts/ci/pre-push-validate.sh
```

One script, run locally before a push and by CI on every push:

| Tier | What it checks |
|---|---|
| 0 | Toolchain: Swift 6.4 or later, the tools, the `.build` submodule |
| 1 | The checks' own self-test (`scripts/ci/test-checks.sh`: every check, the simulator choice, the gate's parts (`test-gate-parts.sh`: the tiers and UI tests each part runs, the simulator a UDID names, the result counts a run must report, the push relay with a stand-in simctl), the tier 8 retry decision and its run-and-retry with stand-ins for xcodebuild and simctl (`test-simulator-retry.sh`), and both drift checks are made to fire), the five-line file header on every Swift file, the 500-line cap, no inline lint or format suppression |
| 2 | Limitation register gates (`registre.toml`, `feature-phases.yaml`), over every directory that holds a Swift file |
| 3 | `swift-format lint --strict` and `swiftlint lint --strict` over the same list of files, all of them linted |
| 4 | `xcodegen generate` |
| 5 | Generators: `swift test` for every package under `Tools/`, with a test count above zero, then `check-generated-tokens.sh` and `check-generated-strings.sh`: the committed tokens and strings are byte for byte what a fresh run writes |
| 6 | `swift test` on the host for the one package suite that runs on the Mac alone, `DravrAPI`'s Keychain suite (`MAC_ONLY_SUITE` in `scripts/ci/lib.sh`), with a test count above zero; every other package test runs once, on the simulator in tier 8. `DravrAPI`'s live-server suite, its chat turn test included, is compiled and not run |
| 7 | Simulator builds of all five targets (Debug), the app in Release, the live suite (`DravrLive`, built for testing and never run), the embedded products, the app's privacy manifest, and the tokens and the brand face inside every bundle that draws the wordmark (the app, the widget, the watch app) |
| 8 | Simulator tests of the `Dravr` scheme on an installed iPhone simulator of the newest iOS runtime, built against the UI tests' scripted server on a free loopback port (`SCRIPTED_SERVER_URL`): the UI tests (launch, the session and its standing, the rooms list, Settings, the thread, Today, the coach shell, and the appearance pass, signed in against the scripted server) and the package tests of `DravrFoundation`, `DravrAPI`, `DravrDesign`, `DravrStrings`, `DravrAccount`, `DravrChat` and `DravrPlan` on iOS. The simulator is booted and waited on (`xcrun simctl bootstatus -b`) first. The package tests run in one `xcodebuild test` (`-skip-testing:DravrUITests`, result bundle `.derived/test-packages.xcresult`, log `.derived/logs/test-packages.log`) the UI tests after them in another (`-only-testing:DravrUITests`, `.derived/test-ui.xcresult`, `.derived/logs/test-ui.log`), and `AppearanceUITests` last with the simulator set to dark (`.derived/test-ui-dark.xcresult`, set back to light after). Every run builds with `DRAVR_PUSH_RELAY_DIR`, the directory of `scripts/ci/push-relay.sh`, which the gate starts beside the tests and which delivers the push tests' payloads with `xcrun simctl push`, sends a push simctl refuses again every second (not in the last 5 s), logs each attempt to `.derived/logs/push-relay.log` with its outcome and duration, and refuses one simctl has not finished in 45 s, under the tests' 60 s wait for the relay's answer, printing a `::warning::` that CI shows on the run; it stops with the gate. A test run that fails leaves the simulator's own log since it started, for `apsd`, `SpringBoard`, `usernotificationsd`, `runningboardd`, `testmanagerd` and the app, in `.derived/logs/simulator-system-<run>.log`, which CI uploads. The app is removed from the simulator before the UI tests, so the system's notification prompt is due in every run: the first test that turns a check-in on waits for it, up to 300 s, and allows it, and fails there when it never shows. Each run is retried once, and only when a test runner failed to start before any test case of its bundle ran (see Troubleshooting) |

Run with no `DRAVR_GATE_PART`, the script runs the `checks` part (tiers 0 to 7 and the package tests
on the simulator) and writes the marker: the UI tests run in CI, on runners of their own (see "CI"),
and not a second time before every push. `DRAVR_GATE_PART=all` runs every tier, the UI tests included,
and writes it too; a UI part (`ui-1` to `ui-3`) runs only its tiers and writes none.

The gate never sets `DRAVR_LIVE_BASE_URL` for a test run, so it runs no test against a server. Run
it with the variable unset: with it set, `DravrAPI`'s live-server suite becomes a target of the
package, which tier 6 then builds.

Every package test runs once, on the simulator, except the ones a platform cannot run, by what it
can do and not by a skip: `DravrAPI`'s Keychain suite runs on the Mac alone (a package test bundle on
the simulator has no host app, so every Keychain call answers `errSecMissingEntitlement`), in tier 6;
`DravrDesign`'s Dynamic Type render tests exist on iOS alone. `just test <Name>` still runs a
package's tests on the Mac while working on it.

The script records `HEAD` and the working tree state when it starts. When every tier passes, the
tree was clean at the start and neither has changed since, it writes `.git/validation-passed` for
that commit. A commit or an edit made while it runs fails the run, because what passed is no longer
what is checked out. The shared pre-push hook refuses a push whose `HEAD` has no marker younger
than 15 minutes. Logs are kept in `.derived/logs/`.

### Generators

Colours and copy are generated, never typed. Each generator reads a vendored input pinned by a
lockfile and writes files that are committed; tier 5 fails when the committed files are not what
it writes.

| | Design tokens | Strings |
|---|---|---|
| Authored in | `dravr-ai/dravr-platform`, `packages/shared-constants/boreal-tokens.json` | `dravr-ai/dravr-contremaitre`, `strings/<locale>.json` |
| Vendored to | `design/tokens/` (`tokens.lock.json`) | `design/strings/` (`strings.lock.json`, `strings.include` lists the keys the app ships) |
| Generator | `Tools/TokenGenerator` (`token-generator pin`, `generate`) | `Tools/StringsGenerator` (`strings-generator vendor`, `generate`) |
| Writes | `Packages/DravrDesign/Sources/DravrDesign/Resources/Boreal.xcassets`, `Generated/BorealTokens.swift` | `Packages/DravrStrings/Sources/DravrStrings/Resources/Localizable.xcstrings`, `Generated/L10n*.swift`, `Tests/DravrStringsTests/Generated/L10nSamples*.swift` |
| Drift check | `scripts/ci/check-generated-tokens.sh` (`--self-test` plants its defects) | `scripts/ci/check-generated-strings.sh` |
| Details | [`design/tokens/README.md`](design/tokens/README.md) | [`design/strings/README.md`](design/strings/README.md) |

**Re-pin the tokens** to a commit of dravr-platform's `main` (a lockfile must name a commit that
stays reachable, so never a branch that will be squashed):

```bash
REV=<full 40-character dravr-platform commit>
curl -fsSL -o /tmp/boreal-tokens.json \
    "https://raw.githubusercontent.com/dravr-ai/dravr-platform/$REV/packages/shared-constants/boreal-tokens.json"
TOOL="swift run --package-path Tools/TokenGenerator --scratch-path .derived/spm/TokenGenerator token-generator"
$TOOL pin --from /tmp/boreal-tokens.json --revision "$REV" --tokens design/tokens
$TOOL generate --tokens design/tokens --output Packages/DravrDesign/Sources/DravrDesign
scripts/ci/check-generated-tokens.sh
```

Commit `design/tokens` and `Packages/DravrDesign` together.

**Re-pin the strings** from a checkout of dravr-contremaitre at the landed commit (`vendor` reads
the checkout's `HEAD` and refuses uncommitted changes under `strings/`):

```bash
TOOL="swift run --package-path Tools/StringsGenerator --scratch-path .derived/spm/StringsGenerator strings-generator"
$TOOL vendor --source ../dravr-contremaitre --design design/strings
$TOOL generate --design design/strings --package Packages/DravrStrings
scripts/ci/check-generated-strings.sh
```

Commit `design/strings` and `Packages/DravrStrings` together. To ship one more key, add it to
`design/strings/strings.include` first.

### CI

`.github/workflows/ci.yml` runs the same script on GitHub's `xcode-27` macOS runner with Xcode 27.2
selected explicitly, on pushes to `main`, `feature/**` and `claude/**`. It runs the gate in four
parts at once, each on its own runner, selected by `DRAVR_GATE_PART` (`GATE_PARTS` in
`scripts/ci/lib.sh`): `checks` (tiers 0 to 7, then the package tests on the simulator) and `ui-1` to
`ui-3` (the UI tests split three ways by class, each after tiers 0 and 4). A run takes as long as
its longest part, about 40 to 55 minutes when every part has a runner at once. `UI_SHARD_1` and `UI_SHARD_2` name
the classes of the first two UI parts, balanced by their durations; `ui-3` runs every class neither
list names and the dark pass, so a new UI test class always runs, and a list naming a class no file
declares, or a class named twice, fails the selection. The check `Gate (lint, build, test)` is green
only when every part passed. A UI part writes no marker and withdraws an earlier one; locally, the
gate runs `checks` unless told otherwise, so a push waits on the checks and CI runs the UI tests.

A push to `main` first looks for a green CI run of a branch whose head commit has the same tree as
the pushed commit (the job `Earlier green run of this tree`, `tested_run_for_tree` in
`scripts/ci/gate-verdict.sh`, reading the newest `GREEN_RUNS_READ` green runs). A squash merge lands
exactly such a tree, since the merge procedure checks that the diff is empty, and that tree holds
the workflow, the gate and every test. When the job finds one, the four parts are skipped and
`Gate (lint, build, test)` passes with a notice naming that run, so a squash no longer holds all
four macOS runners for an hour to test the tree again. Only a branch run is reused, because on a
branch the parts always run. A fix pushed straight to `main`, a squash made after `main` moved on,
and any run started with `workflow_dispatch` run every part; such a run's `accessibility_report`
input sets `DRAVR_ACCESSIBILITY_REPORT=YES` on the UI parts. A lookup that fails skips the parts
and leaves the gate red: it never counts as finding nothing.

Before a part's gate runs, the workflow points the APNs sandbox's courier hosts at `0.0.0.0` in the
runner's `/etc/hosts` (`scripts/ci/keep-apsd-off-apns-sandbox.sh`, which `live.yml` runs too before
the live suite), and fails the part when they do not resolve there. On the hosted runner the
simulator's `apsd` connected to the sandbox and was dropped about 400 times a minute, writing up to
172,000 log lines a minute, while launches, exits and taps stalled (run 48776625509); with the
couriers at `0.0.0.0` it logged under 1,100 lines a minute and made no courier connection (run
48796475589). The push tests send with `xcrun simctl push`, which delivers on the simulator without
APNs. A local gate leaves `/etc/hosts` alone: on a Mac the simulator's `apsd` made about one courier
connection a minute.

`.github/workflows/ci-runner-retry.yml` re-runs a CI run's failed jobs once (`gh run rerun --failed`)
when no part of it failed on its own: every part that did not pass was cancelled with no step run and
carries GitHub's annotation `The job was not acquired by Runner of type hosted even after multiple
attempts`, which a hosted runner shortage leaves about 15 minutes after the part was queued (run
48582090776, where the gate went red with no test failing). A part that ran a step, failed, or was
cancelled for any other reason (a newer push replacing a branch run) is never re-run. Only a run's
first attempt is judged, and only while it is still the run's latest attempt and, on a branch, the
branch's newest CI run, so a run is re-run at most once and a re-run never cancels a newer push's
run; a second shortage leaves it red for a hand re-run (see Troubleshooting). The re-run's parts and
`Gate (lint, build, test)` report afresh; the aggregator still runs whatever its parts did, so a part
that never ran keeps it red. A `workflow_run` workflow runs from the default branch's copy, so a
change to it takes effect once it is on `main`.

`.github/workflows/live.yml` runs the live suite with a model against dravr-platform nightly and on
demand (see "The live suite").

### Publishing to TestFlight

```bash
git checkout main && git pull
just testflight
```

That is the whole procedure, run by hand from a Mac set up once with:

- Xcode signed in to the Apple team `RGDD7MLAK7` (Xcode, Settings, Accounts) with an account that
  can use the team's cloud-managed distribution certificate (the Account Holder, an Admin, or a user
  granted that access). No certificate or profile is installed by hand: with
  `-allowProvisioningUpdates`, Xcode registers the App IDs and the App Group and fetches the
  profiles itself.
- `just` (`brew install just`) and the GitHub CLI signed in (`gh auth login`).

The version is `MARKETING_VERSION` in `project.yml`; for a new release, raise it in a commit of its
own and let CI pass it before uploading. Several builds of one version need no change:
`CURRENT_PROJECT_VERSION` stays at `1`, and the export's `manageAppVersionAndBuildNumber` gives each
uploaded build the next number App Store Connect has not seen for that version, in the app, its
extensions and the watch app alike. The app's App Store Connect record (app id `6803245011`) also
holds the retired React Native app's `1.0.0` builds.

`just testflight` asks before it starts, then:

1. Refuses a working tree with changes, and a commit whose latest `CI` run (`ci.yml`, read with
   `gh run list --commit`) has not completed with success. CI runs the gate, so a commit CI passed
   is a commit the gate passed.
2. Archives the Release build (`just archive`: `xcodegen generate`, then `xcodebuild archive` with
   `-allowProvisioningUpdates`).
3. Writes `.derived/ExportOptions-upload.plist` (`method` `app-store-connect`, `destination`
   `upload`, team `RGDD7MLAK7`, automatic signing, `manageAppVersionAndBuildNumber`,
   `uploadSymbols`) and runs `xcodebuild -exportArchive`, which signs for distribution and uploads.
   It ends with `Upload succeeded`, `EXPORT SUCCEEDED` and a line naming the version and the commit
   (`Dravr 1.1.0 from 011036d: upload done`). An upload writes no file, so the build number App
   Store Connect gave the build is read there, under TestFlight, or in the mail it sends.

On a slow connection the upload takes long: App Store Connect analyses the package before the file
is sent (about 20 minutes over a phone hotspot), and xcodebuild re-sends a part the connection
dropped by itself (`WILL RETRY PART` in the distribution log whose path it prints). A failed or
abandoned upload leaves nothing in App Store Connect; run `just testflight` again.

`just ipa` does the same with `destination` `export` and no CI check: it writes
`.derived/export/Dravr.ipa` and uploads nothing, which is how to read what a TestFlight build is
signed with (`codesign -d --entitlements - --xml` on its `Payload/Dravr.app`).

App Store Connect processes the build in about half an hour and mails the account. The build then
goes to an internal testing group under TestFlight; an external group needs Beta App Review. No
export compliance question is asked: `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption` is `NO` in
`project.yml`, since the app's only encryption is exempt: the system's HTTPS, and the hashing
sign-in does for PKCE and App Attest (`DravrAPI`, CryptoKit). A TestFlight build is a Release build, so
its testers sign in to `https://app.dravr.ai`.

## What is not here

- **An upload from CI.** A TestFlight build is uploaded by hand (see "Publishing to TestFlight"):
  CI holds no App Store Connect API key, signs nothing and uploads nothing.
- **Most product features.** The screens past the shell's entry views (the thread's header sheet), widgets with
  server data and the watch experience are built by later work against the server.
- **Push delivery.** The app registers for APNs and handles the platform's push, and the UI tests
  deliver pushes with `simctl`. A real token comes only from a build signed with the Push
  capability, and the server sends nothing until it holds the team's APNs key (carnet#1857).
- **Parts of the Today sheet the server gives no data for (registre#1894).** A time of day for a
  planned session (the timeline lists it with an empty time column), the coach's signed note, and the
  pending proposal and "ask for a change" under a session. Whether the check-in was answered is not
  in `GET /api/me/today` either: its row reads that from the check-in's own state (`CheckInStore`,
  `GET /api/me/check-in/today` and the answer waiting on the phone). The structure chart draws each step's width from its
  length and tells work from ease by the set's shape alone (a step carries a zone label, never a
  number to scale a bar by), so it invents no training science.
  Neither the strip nor a week row marks a day "done": the server does not say which recorded
  workout answers which planned session, so a recorded workout is listed beside the plan instead.
- **A proof of the Keychain on iOS.** `KeychainStore` is tested on the Mac's keychain only; its
  protection class and its behaviour inside the app are unproven until a test hosted by the app
  exists (see `Packages/DravrAPI/README.md`, "What is proven, and what is not yet").
- **A UI test of the session kept across a relaunch.** The gate and CI build with
  `CODE_SIGNING_ALLOWED=NO`, and an unsigned simulator app has no Keychain: a relaunch reads
  "Your sign-in couldn't be read on this iPhone". The same test passes on an ad-hoc signed build;
  running tier 8's UI tests signed is a change to a decided fact, so it waits on that decision.
- **The turn tests in CI.** `LiveTurnTests` needs a model, and the live workflow has no key, so it
  runs with `live.sh` on a developer's Mac only.
- **A nightly live run.** `live.yml` needs `DRAVR_PRIVATE_DEPS_TOKEN`, which this repository does
  not hold, so it runs only on demand.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `Dravr.xcodeproj` is missing or stale | It is generated. Run `xcodegen generate` |
| The app shows "Dravr can't start" | `DravrEnvironment`, `DravrAPIBaseURL` or `DravrAPNsEnvironment` is invalid. The reason is in Console under subsystem `ai.dravr.app`, category `configuration`. Check `Config/Local.xcconfig` |
| A UI test fails with "Timed out while evaluating UI query" or "Timed out while synthesizing event", and the result bundle's `StandardOutputAndStandardError-ai.dravr.app.txt` runs to hundreds of MB | The test built `XCUIApplication()` itself, so the app mirrored XCTest's log of every query to the standard error xcodebuild reads, and blocked writing it. Launch the app from `XCUIApplication.english()` (or `live()` in `LiveTests`), which turns `OS_ACTIVITY_DT_MODE` off |
| UI tests stall on launches, exits or taps ("Failed to terminate", "Timed out while synthesizing event") in CI, and `simulator-system-<run>.log` is mostly `apsd` connecting to and dropping `N-courier.sandbox.push.apple.com` | The simulator's `apsd` is reaching the APNs sandbox again: a courier host it uses is missing from `scripts/ci/keep-apsd-off-apns-sandbox.sh`, which both workflows run. Add the name it logs to that list |
| `Gate (lint, build, test)` is red, and the parts that did not pass were cancelled with no step run and the annotation "The job was not acquired by Runner of type hosted even after multiple attempts" | No hosted runner was free for them. `ci-runner-retry.yml` re-runs a run's first attempt once on its own; when the re-run goes without a runner too, re-run the failed jobs by hand: `gh run rerun <run id> --failed -R dravr-ai/dravr-ios` |
| On `main`, `Earlier green run of this tree` failed, every part was skipped and `Gate (lint, build, test)` is red | The lookup of a green branch run of the commit's tree failed (the GitHub API refused or returned no run list; the job's log has the reply), and a lookup that fails never lets the gate pass. Re-run the failed jobs: `gh run rerun <run id> --failed -R dravr-ai/dravr-ios`. To test the commit in full whatever earlier run exists, start CI by hand: `gh workflow run ci.yml --ref main -R dravr-ai/dravr-ios` |
| The nightly live run fails every turn (`live: turns: Failed`, `api: 3 of 4`, the wire contract naming an event `failed` "the server sends, the script never does"), and `.derived/live/logs/platform/pierre-server.log` says `copilot-sdk: You have exceeded your monthly quota (quota_exceeded)` | The account behind the repository secret `COPILOT_GITHUB_TOKEN` is out of premium requests. When dravr-platform's `Monitor: Copilot Account Probe` passes, dev's own token has quota and the secret is a copy left behind by a rotation: copy it again from Secret Manager ("The live suite", CI). When the probe fails on quota too, dev is out as well, and the probe's issue says when it resets |
| A live run's job ends with "The hosted runner lost communication with the server", or its cache save with "No space left on device" | The runner ran out of disk. The run prints the free disk and the build's size after the restore and before the save; compare them with the last good run. The step after the restore deletes a restored `incremental` directory, which a build with `CARGO_INCREMENTAL=0` never uses |
| `PushUITests` or `CoachPushUITests` fail with "the UI test bundle names no push relay directory" | They were run outside the gate. Run `scripts/ci/pre-push-validate.sh`, which starts `scripts/ci/push-relay.sh` and passes `DRAVR_PUSH_RELAY_DIR` |
| `PushUITests` or `CoachPushUITests` fail with "simctl did not deliver the push" | `xcrun simctl push` refused the payload or the simulator on every try for 45 s; its own output follows the message, `push-relay.sh` leaves it in `<id>.failed`, and `.derived/logs/push-relay.log` lists each try |
| `PushUITests` or `CoachPushUITests` fail with "simctl did not deliver the push: xcrun simctl push did not return within 45 s" | `xcrun simctl push` hung on the simulator, and `push-relay.sh` killed it so the next push is not held behind it; `.derived/logs/push-relay.log` has every push's outcome and duration, and `.derived/logs/simulator-system-ui.log` the simulator's log for the run. A hung push is not sent again: on the hosted runner a push simctl hung on hung on each of three later 45 s sends in its test, while the next test's pushes went in seconds (run 48749455092); an install whose notifications are not allowed has its pushes refused at once (exit 211, `UNErrorDomain` 2003), never hung |
| `PushUITests` or `CoachPushUITests` fail with "no relay picked the push up from …" | `push-relay.sh` is not running against that directory (it stopped, or the gate started it for another simulator); run the tests through the gate |
| Pushes do not reach the app on a device | The build is not signed with the Push capability (a TestFlight build is), the server holds no APNs key yet (carnet#1857), or it holds no device: `PushRegistration` logs each outcome under subsystem `ai.dravr.app`, category `push`, never the token |
| A commit or push runs no hook | `git config core.hooksPath .build/hooks`, then `git submodule update --init --recursive` |
| `BLOCKED: No validation marker found` on push | Run `scripts/ci/pre-push-validate.sh` on the commit you are pushing |
| `BLOCKED: .build is not checked out` | `git submodule update --init --recursive` |
| `just: command not found` | `brew install just` |
| `BLOCKED: the working tree has changes; TestFlight takes a commit CI passed` | `just testflight` archives what is checked out, so it must be a commit as it stands. Commit or stash the changes; a commit of your own then needs a push and a green CI |
| `just testflight` or `just ipa` fails with `error: exportArchive No Accounts` and `No signing certificate "iOS Distribution" found` | Xcode on this Mac has no Apple account signed in (`defaults read com.apple.dt.Xcode DVTDeveloperAccountManagerAppleIDLists` lists none), so it cannot reach the team's cloud-managed distribution certificate. Xcode, Settings, Accounts: sign in with an account of team `RGDD7MLAK7`, then run the recipe again; the archive is reused from the build cache |
| `BLOCKED: CI on <commit> is '…'; TestFlight takes a commit CI passed` | The latest `CI` run of that commit: `in_progress …` means wait for it, `completed failure` means fix the commit, `not run` means it was never pushed. A `gh` error in its place means the GitHub CLI is not signed in: `gh auth login` |
| `BLOCKED: HEAD or the working tree changed while the gate ran` | A commit or an edit landed during the run. Run the gate again and leave the tree alone until it ends |
| `BLOCKED: swiftlint linted N of M Swift files` | SwiftLint skipped a file, usually an `excluded` path in `.swiftlint.yml` that matches source. Narrow the exclusion |
| `BLOCKED: Swift sources outside the limitation register's scope` | A new top-level source directory. Add it to `scan_dirs` in `registre.toml` |
| `BLOCKED: a lint or format rule is switched off inline` | Remove the `swiftlint:` or `swift-format-ignore` directive and fix the code |
| `BLOCKED: no simulator can run the tests` | The `ERROR:` line above it says why. With `DRAVR_GATE_SIMULATOR` set, that UDID is not an available simulator: `xcrun simctl list devices` lists them. Unset, the lines above list the runtimes and devices `xcrun simctl list -j` reported: install an iOS simulator runtime from Xcode, Settings, Components, or create an iPhone on the installed one |
| `BLOCKED: test-packages failed`, and its log says `Unable to find a destination matching the provided destination specifier` with `iOS Simulator 17.4 doesn't match Dravr.app's iOS Simulator 26.0 deployment target` | The only installed iOS runtime is older than the deployment target, and the gate picked a phone on it anyway (`Simulator: … on iOS 17.4` in its output). Install an iOS 27 simulator runtime from Xcode, Settings, Components |
| `BLOCKED: DRAVR_ACCESSIBILITY_REPORT=… is neither YES nor NO` | Set it to `YES` to run every accessibility audit type, or unset it |
| `BLOCKED: DRAVR_GATE_PART=… is not a part of the gate` | Name one of `GATE_PARTS` in `scripts/ci/lib.sh`, or unset it to run the `checks` part |
| `BLOCKED: the UI tests of part … could not be selected` | The `ERROR:` line above it names the class. A class named in two of `UI_SHARD_1`, `UI_SHARD_2` and `DARK_UI_TESTS` (`scripts/ci/lib.sh`): keep it in one. A listed class declared as an `XCTestCase` in no file of `UITests/`, usually a renamed or deleted test class: update the list |
| A thread UI test fails with `The app under test talks to 127.0.0.1:8081` | The UI tests were built without `DRAVR_API_BASE_URL` on a test port. Pass one, as under "UI tests and the scripted server" |
| A thread UI test fails with `notListening(… Address already in use)` | Something else holds the UI tests' port for the whole start timeout. Pick another port; the gate picks a free one itself |
| `BLOCKED: no free loopback port for the UI tests` | Every port in the hundred the gate tried has a listener. `lsof -nP -iTCP -sTCP:LISTEN` names them |
| `BLOCKED: boot-simulator failed` | `xcrun simctl bootstatus` could not boot the chosen simulator. Its log, `.derived/logs/boot-simulator.log`, names the reason; `xcrun simctl shutdown all`, then run the gate again |
| `live: BLOCKED: the <ROLE> account <email> (DRAVR_LIVE_<ROLE>_EMAIL) owes the Terms of Service and Privacy Policy` | The account `live.sh` was given for that role has not accepted the versions in force, so its sign-in stops on the server's accept page. Sign in as it in the app and accept them. For a fixture account, record the acceptance as the seeds do from the platform worktree, restating what the account already has, since `--force` rewrites it whole: `pierre-cli user create --email <email> --password <its password> --name <its name> --role <its role> --locale <its locale> --accept-terms --force` |
| `live: BLOCKED: the <ROLE> account <email> (DRAVR_LIVE_<ROLE>_EMAIL) did not sign in: …` | The hosted sign-in refused the account `live.sh` was given for that role; the rest of the line is the platform's reason. Usually a wrong `DRAVR_LIVE_<ROLE>_PASSWORD` or an account the stack does not have; a `429` means too many refused passwords, so wait before retrying |
| `live: BLOCKED: the session read of the <ROLE> account <email> failed` or `… carries no user.legal.outstanding` | The account signed in but `GET /api/auth/session` refused it or answered without `user.legal`. The stack's log (`.derived/live/logs/platform/`) names the refusal; a platform ref older than the Terms acceptance has no `legal` and cannot run with a caller's account |
| `FAIL generated tokens: …` | `Packages/DravrDesign`'s catalog or `BorealTokens.swift` is not what the generator writes from `design/tokens`, or the lockfile does not match the vendored file. Never edit either side by hand: regenerate, or re-pin (see "Generators"). `scripts/ci/check-generated-tokens.sh --self-test` shows every defect the check catches |
| `Generated strings: …` | The same for `Packages/DravrStrings` and `design/strings`. `the generator failed` with a digest in the log means a vendored locale was edited after it was pinned: vendor again from the catalogue |
| `… is not in Dravr.app/…, so that bundle draws without it` | The app, the widget or the watch app lost its `DravrDesign` dependency in `project.yml` |
| The wordmark or a number is drawn in a system face | `BorealFonts.registerAtLaunch(reportingTo:)` was not called in that process, or a face was refused: look in Console under subsystem `ai.dravr.app`, category `design` |
| A simulator build opens on "Your sign-in couldn't be read on this iPhone" and forgets the session on every relaunch | The build was made with `CODE_SIGNING_ALLOWED=NO` (the gate's builds are), so the app has no entitlements and the Keychain answers `-34018` (`errSecMissingEntitlement`; Console, subsystem `ai.dravr.app`, category `session`). Build Debug without it: the project signs a simulator build to run locally |
| Screenshots stay light after `xcrun simctl ui booted appearance dark` | With several simulators booted, `booted` names one of them, not necessarily the one under test, and a capture script that never sets the appearance shoots light. Name the device: `xcrun simctl ui <UDID> appearance dark`, check it with `xcrun simctl ui <UDID> appearance`, then launch. The app sets no colour scheme of its own |
| A UI test fails with `the scripted server could not listen` | Something else took the scripted server's port between the gate's pick and the test, often a second gate on the same Mac. The gate prints the port (`UI tests' scripted server:`); `lsof -nP -iTCP:<port> -sTCP:LISTEN` names the holder. With `the local Pierre server's port` instead, the UI tests were run without `DRAVR_API_BASE_URL`: pass it as the gate does |
| Sign-in fails with `issuer mismatch` | The server's issuer is not the base URL the app was built with. A local server started without `BASE_URL` answers `http://localhost:8081` while a Debug build expects `http://127.0.0.1:8081`: set `BASE_URL=http://127.0.0.1:8081` on the server |
| A `.build` or `.swiftpm` directory appears inside a package under `Packages/` or `Tools/` | A `swift` command was run without `--scratch-path`. Both are git-ignored; delete them and pass `--scratch-path .derived/spm/<Name>` |
| The gate rejects the Swift version | Select Xcode 27.2: `sudo xcode-select -s /Applications/Xcode.app` |
| The disk fills up | Delete `.derived/`; everything in it is rebuilt |
| `!!!!!!!! a test runner failed to start before any test case ran (…)` | A test runner never started, so no test case of its bundle ran. The decision is read from the result bundle's test tree (`xcrun xcresulttool get test-results tests`), not from a message: such a runner leaves one synthetic test case, `DravrUITests-Runner (<pid>) encountered an error` under `System Failures`, with no identifier URL and no duration, while every test case that ran carries both (`simulator_infrastructure_failure` in `scripts/ci/lib.sh`). The messages are printed as the evidence. Seen on the hosted `xcode-27` runner, always for the UI test runner and always with every package test passed: `The test runner failed to initialize for UI testing. (Underlying Error: Timed out waiting for AX loaded notification)` (runs 46150728291 attempt 1, 46150756317 attempt 1, 46155104790 attempt 1, 46157686046), `The test runner crashed while preparing to run tests: DravrUITests-Runner at -[XCTWaiter(StallHandling) handleStalledWait:]` (46150728291 attempt 2, 46155104790 attempt 2), `Test crashed with signal term before establishing connection.` (46116438873, 46122262969, and 46150504976 with `DTServiceHub - Error resuming pid … Failed to send signal 19` in the log) and `Test crashed with signal term while preparing to run tests.` (46152897910). In three of those runs CoreSimulator's host process `SimLaunchHost.arm64` crashed (`EXC_BAD_ACCESS`, `SIGBUS`, `KERN_MEMORY_ERROR` in dyld's `Reaper::finalizeDeadImages`) and the simulator shut down mid-run (46116438873 attempt 1, 46122262969 attempt 1, 46152897910 attempt 2; the `.ips` reports are in each result bundle's `simctl_diagnostics/DiagnosticReports`). A settled boot does not prevent any of them. The run that failed is retried once after a simulator restart; its first attempt is kept as `.derived/logs/test-<packages\|ui>-attempt-1.log` and `.derived/test-<packages\|ui>-attempt-1.xcresult`, the `SimLaunchHost*.ips` reports written since the gate started (`~/Library/Logs/DiagnosticReports`) are named in the `!!!!!!!!` line and copied to `.derived/logs/test-<packages\|ui>-attempt-1-crash-reports/`, and CI uploads all of them. A failure after a test case started is never retried, whatever its message: an app launch via Xcode that stalls inside `testLaunchShowsWordmarkNotMisconfiguration()` (the launch test of that time) (`Timed out while launching application via Xcode`, runs 46119943569 and 46150756317 attempt 2) blocks. So does any other failure, or a second one |
| `live: BLOCKED: … run on a fresh stack` or `The athlete already has a thread` | The suite proves what an athlete with no thread sees, so it runs on a stack seeded for the run. `scripts/e2e/live.sh down`, then run it again; `test` against a stack an earlier `test` already used fails here |
| `live: BLOCKED: a stack is already up` | An `up` left its stack running (`.derived/live/stack.env`). `scripts/e2e/live.sh down` |
| `live: BLOCKED: the platform's setup script failed` | The tail of `.derived/live/logs/setup.log` names the step. A build that cannot fetch `dravr-*` git dependencies lacks access to the private ones: CI needs `DRAVR_PRIVATE_DEPS_TOKEN`, a Mac needs a GitHub login that reads them |
| `live: BLOCKED: every port of 8091-8099 is taken` | Other stacks hold them; `lsof -nP -iTCP:8091-8099 -sTCP:LISTEN` names them. `LIVE_PORT` picks a free one |
| A live test fails on the hosted sign-in page with `kAXErrorServerNotFound`, then `No matches found for Descendants matching type TextField` or `No keyboard came up` | The system's authentication browser (`com.apple.SafariViewService`) was activated over the page, by XCTest inside a tap made through it (Live run 46428225085), and the page's web content then stopped answering accessibility for good. The live helpers (`LiveTests/LiveApp.swift`) drive the page through the app's own tree (`webViews`) and only read the browser's tree (its keyboard, the form's Done, the refusal): when the page stops answering, `awaitReachable` activates the app, which brings it back, and an element is tapped only once two fresh queries in a row find it. `never answered accessibility` or `has no … to type into` after that is a real failure: the browser's or the app's tree is printed. `LiveSignInTests` forces the activation and still signs in to the refusal, and proves a field the page does not have still fails |
| `WireContractTests` fails with `the server sends a key the script omits` | The server's body changed, or the script was never complete: add the key to `UITests/ScriptedPierre.swift`, `UITests/ScriptedAccount.swift` or `UITests/ScriptedCoachBodies.swift` with a value of the server's kind, and rerun the scripted UI tests |
| A thread reads "You're offline" while the server is up | A request the app cancelled itself was reported as a failed read. The thread's read-marker mark runs in a view task keyed on the newest row, and a read that lands newer rows cancels it; URL loading then throws `URLError.cancelled`. `ThreadStore`, like `HomeStore` and `PlanStore`, now drops a `.transport(.cancelled)` instead of showing it. `ThreadStoreReadFailureTests.cancelledMark` in DravrChat holds a cancelled mark to no offline bar; it was seen once on the hosted runner (CI run 46329100609) |
| `BLOCKED: the simulator … did not finish booting` | `xcrun simctl bootstatus` did not report a finished boot within 600 s. `.derived/logs/simulator-boot.log` has its output. Locally, quit Simulator.app and run `xcrun simctl shutdown all` |

## License

Dual-licensed under [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), at your option. See
[LICENSE.md](LICENSE.md).
