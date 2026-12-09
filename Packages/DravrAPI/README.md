# DravrAPI

The network layer of the Dravr companion app: the HTTP transport, the hosted sign-in, the session
and the Server-Sent-Events decoder. It depends on `DravrFoundation` (configuration, logging,
redaction) and is used by the feature packages and the app target. It never imports a feature.

| Area | Types |
|---|---|
| Transport | `HTTPTransport` (boundary), `URLSessionTransport` (live), `APIClient`, `APIRequest`, `APIError` |
| Sign-in | `HostedSignIn`, `SignInRequest`, `WebAuthenticating` + `SystemWebAuthentication`, `PKCE` |
| Device evidence | `AppAttesting` + `DeviceCheckAppAttest`, `DeviceEvidenceProvider` |
| Session | `SecureStore` + `KeychainStore`, `SessionManager` (actor), `SessionModel` (`@Observable`), `AuthState` |
| Streaming | `ServerSentEventParser`, `ServerSentEvents`, `EventStreamBody`, `BodySniffer` |
| Models | `UserInfo` and its open-ended value types |

## Wiring it in the app

```swift
let configuration = try AppConfiguration(source: Bundle.main)
let locale = ClientLocale(
    preferredLanguages: Locale.preferredLanguages,
    appLanguage: Bundle.main.preferredLocalizations.first)
let client = APIClient(configuration: configuration, locale: locale, transport: URLSessionTransport())
let store = KeychainStore()
let session = SessionManager(
    client: client, store: store,
    evidence: DeviceEvidenceProvider(service: DeviceCheckAppAttest(), store: store))
let model = SessionModel(session: session, configuration: configuration, locale: locale)
```

The root view runs `model.run()` in a `.task`, calls `model.refresh()` when the scene becomes
active, and renders from `model.state`. The sign-in button reads
`@Environment(\.webAuthenticationSession)` and calls
`model.signIn(presenting: SystemWebAuthentication(webAuthenticationSession))`. Feature packages
receive the `SessionManager` and call `send(_:)` or `open(_:)`.

## What a status means

| Answer | What the client does |
|---|---|
| 401 | Exchanges the refresh token once (one exchange shared by every request that failed together), retries the request once. A second 401, or a refresh refused with `400 invalid_grant`, ends the session |
| `400 access_denied` on refresh | By its `reason`: `account_suspended` / `account_pending` keep the session and its stored tokens and set the standing (the server keeps the refresh token, so it exchanges again once the account is active); `permission_denied` ends the session with `SignOutReason.accessDenied`; an unknown or absent reason keeps the session and throws the refusal |
| 403 | Never ends the session. `AccountPending` / `AccountSuspended` / `LegalAcceptanceRequired` change `AuthState`'s standing; every 403 is thrown with a typed `APIError.refusal` |
| 429, 503 | Session kept; `APIError.retryAfter` carries the wait |
| 5xx, no network, timeout | Session kept; the error is thrown |
| The Keychain cannot be read | `AuthState.signedOut(.storageUnavailable)`, nothing deleted. The store is read again on the next `restore()`, `send(_:)`, `open(_:)` or `renew()`, so the session returns once the device has been unlocked |

Two error envelopes exist and the body decides which one is read, not the path:
`{code, message, details, request_id, timestamp}` (the API) and `{error, error_description, reason}`
(`/oauth/token`).
`APIError(status:body:)` reads an error body that arrived outside a response (a provider sign-in's
robot check ends with the step's answer in a message of its page) exactly as a response is read.

## How long a request waits

A request may stay idle for a minute (`URLSessionTransport.idleTimeout`) and take five in all
(`resourceTimeout`). A route the server holds open longer sets `APIRequest.timeout`: the request
waits that long for its answer, through a second session whose whole-request limit is
`extendedResourceTimeout` (twenty minutes, the provider sign-in's steps), since a session's total
limit cannot be raised per request.

## What is never stored or logged

The transport's session is ephemeral with cookie storage, the URL cache and the credential store
switched off: the server reads its `auth_token` cookie before the bearer token, so a stored cookie
could outrank it. Redirects are never followed. Log lines are built from the method, the URL
passed through `Redaction.url`, the status and the request id; no header and no body is ever
passed to the logger.

## Keychain

`KeychainStore` writes generic-password items under the service `ai.dravr.app.session` with
`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`. Items: `access_token`, `refresh_token`, `user`
(JSON) and `app_attest_key_id`.

With `accessGroup: nil` the items live in the app's default access group and no extension can read
them. Sharing the session with the widget, the notification extensions or the watch app needs:

- a `keychain-access-groups` entitlement listing one shared group, `$(AppIdentifierPrefix)<name>`,
  on the app and on every extension that reads the session;
- that group passed as `KeychainStore(accessGroup:)` everywhere, with the team prefix
  (`RGDD7MLAK7.<name>`);
- signed builds: an unsigned build has no entitlements, so the shared group cannot be exercised
  until signing exists;
- a decision on who refreshes. Refresh tokens are single-use and a replay revokes the family, so
  two processes must never both exchange one. The safe shape is: only the app refreshes, and an
  extension that meets a 401 stops and waits for the app.

A launch before the device's first unlock after a restart cannot read the items
(`errSecInteractionNotAllowed`). `SessionManager` then reports `storageUnavailable` without marking
the session as read, and reads again on its next call: calling `model.refresh()` when the scene
becomes active is what brings the session back in that case.

The watch app is another device: it cannot share a `ThisDeviceOnly` item at all and needs its own
sign-in or a handover from the phone.

## App Attest

The code exchange carries App Attest evidence when `DCAppAttestService` reports support: an
attestation on an install's first sign-in, an assertion afterwards, both over the SHA-256 of the
authorization code. A refused assertion (`400 invalid_client`) is retried once with a freshly
attested key. The Simulator and a Mac report no support and send no evidence. The server verifies
evidence against the app id `RGDD7MLAK7.ai.dravr.app`, and the app needs the App Attest
capability (`com.apple.developer.devicecheck.appattest-environment`) for the service to work on a
device.

## Tests

```bash
swift test --package-path Packages/DravrAPI --scratch-path .derived/spm/DravrAPI --disable-xctest
```

### What is proven, and what is not yet

| Behaviour | State |
|---|---|
| Transport, errors, sign-in, refresh, restore, sign-out, SSE | Tested on the host against `StubURLProtocol` |
| `KeychainStore` read, write, replace, remove | Tested on the Mac's login keychain only (`KeychainStoreTests`, `#if os(macOS)`) |
| The protection class `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` | **Untested.** The Mac's file-based keychain ignores `kSecAttrAccessible` and does not return it (`kSecReturnAttributes` answers no `pdmn`), and the data-protection keychain refuses an unsigned test bundle with `errSecMissingEntitlement` (-34018) |
| `KeychainStore` on iOS | **Untested.** A package test bundle on the simulator has no host app, so every `SecItem` call answers -34018. The gate runs the rest of this suite on the simulator through the `Dravr` scheme |
| The live suite against a real server | **Never run.** It compiles, and fails against an unreachable address; sign-in, restore, rotation, logout and the revoked-family check are verified by reading the server's handlers only |

Closing the two Keychain rows needs a test hosted by the app (a hosted unit-test bundle or the UI
tests), which links this package: write an item through `KeychainStore`, read it back
with `kSecReturnAttributes`, and assert that `kSecAttrAccessible` is
`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.

The unit suite runs the live `URLSessionTransport` against `StubURLProtocol`, which answers from
memory. That double exists to produce what a real server does not produce on demand: a timeout, a
401 at a chosen request, a refused refresh, a rate limit. The live Keychain and the live
`DCAppAttestService` are exercised directly where a Mac can run them.

### Live tests

`DravrAPILiveTests` signs in on the server's hosted page (scripted the way dravr-platform's
`scripts/auth/first-party-sign-in.sh` does), restores the session, reads the conversation list,
refreshes, and logs out, against a real server and the real Keychain. With `DRAVR_LIVE_STREAM=1` it
also sends one chat turn: it opens a topic in the account's personal thread, sends one message
through `SessionManager.open`, and checks that the answer streams `progress` frames, then `block`
frames, then exactly one `done` frame last, whose turn envelope decodes and carries the same blocks,
compared as whole JSON values so a block's text must match too. It then signs out, which revokes
the run's refresh-token family on the server, and it fails after 3 minutes: the server's 15 s
keepalive would otherwise keep a stalled turn open indefinitely.

| Variable | Meaning |
|---|---|
| `DRAVR_LIVE_BASE_URL` | The server, for example `http://127.0.0.1:8081`. Setting it adds the live target to the package |
| `DRAVR_LIVE_EMAIL` | An **active** account on that server, for example a seeded test user |
| `DRAVR_LIVE_PASSWORD` | Its password |
| `DRAVR_LIVE_STREAM` | `1` compiles the chat turn test in. It costs one LLM turn per run and needs a server whose LLM provider answers; a `failed` frame fails it with the server's reason |

```bash
DRAVR_LIVE_BASE_URL=http://127.0.0.1:8081 DRAVR_LIVE_EMAIL=… DRAVR_LIVE_PASSWORD=… \
    swift test --package-path Packages/DravrAPI --scratch-path .derived/spm/DravrAPI --disable-xctest
```

The gate is in `Package.swift`, not in the tests: without `DRAVR_LIVE_BASE_URL` the target does not
exist, so nothing is skipped, disabled or reported as passed without having run. With it, the
target is built and its tests fail when the server is unreachable, when a credential variable is
missing, or when the server answers differently from what the client expects. The repository's
standards forbid `.enabled(if:)`, `.disabled` and `XCTSkip`, which would report a skipped test in
a green run; a target that is absent reports nothing.

The chat turn test is gated the same way one level down: `Package.swift` defines the
`DRAVR_LIVE_STREAM` compilation condition only when the variable is `1`, and the test is compiled
inside `#if DRAVR_LIVE_STREAM`, so without it the test does not exist rather than being skipped.

The gate never runs this target. So that it cannot stop compiling without a red run, the gate
builds it, the chat turn test included, with no server and running nothing:

```bash
DRAVR_LIVE_BASE_URL=build-only DRAVR_LIVE_STREAM=1 swift build --build-tests \
    --package-path Packages/DravrAPI --scratch-path .derived/spm/DravrAPI-live
```

The live sign-in sends no App Attest evidence (a Mac cannot attest). A server that enforces
attestation refuses it with `400 invalid_client`, reported as `SignInError.deviceIntegrityRefused`.
