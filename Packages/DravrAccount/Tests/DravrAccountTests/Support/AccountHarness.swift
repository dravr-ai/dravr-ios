// ABOUTME: The captured server responses the tests answer with, and a signed-in session over the stub server.
// ABOUTME: The stored user is the one a live server returned for the seeded account, active or pending.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Synchronization

/// A response body captured from a live local server (seeded demo data, tokens redacted).
///
/// Source: the capture run against dravr-platform main 60314d9fd on 2026-11-28; each file is the
/// body of the route its name says, copied unchanged. `providers` is alice's `GET /api/providers`,
/// `providers-athlete` the seeded coached athlete's, whose TrainingPeaks card is not connected.
/// The provider captures no longer carry `connect_order`, which the server stopped sending on a
/// card; every other key is as captured.
/// `session-active` is `GET /api/auth/session`
/// for the seeded `alice@acme.com`; `token-response-pending` is the sign-in answer for the seeded
/// pending account; `session-pending-403` is that account's `GET /api/auth/session`, and
/// `rooms-list-pending-401` its `GET /api/chat/conversations`.
///
/// A second capture ran against dravr-platform main dea4db909 on 2026-11-28, on a freshly seeded
/// local stack:
/// - `authorization-start`: the coached athlete's `GET /api/oauth/mobile/init/garmin`, served by
///   the stack's Garmin fixture, its client id replaced by `redacted`. Completing that flow
///   redirected to `dravr://oauth-callback/?provider=garmin&success=true`;
/// - `authorization-no-seat`: alice's `GET /api/oauth/mobile/init/garmin` with the Garmin seat
///   pool full (`GARMIN_SEAT_CAPACITY=1`, the one seat held), and `providers-no-seat` her cards
///   right after;
/// - `onboarding-status`, `account-deletion-preview` (one blocker), `group-invite` (none held):
///   alice's answers;
/// - `account-deletion-result`: the delete of a seeded Coach Home athlete, and
///   `deletion-email-mismatch` that account's refusal for a wrong email;
/// - `coach-reads`: the coached athlete's record after their coach read the roster and the plan;
/// - `notification-preferences-training-off`: alice's preferences after a `PUT` turning training
///   off, and `preference-coach` the row a `PUT` of the coach category's quiet hours stored.
///
/// A third capture ran against dravr-platform main a2308f83a on 2026-11-29, on a freshly seeded
/// local stack: `groups-mine` is `GET /api/groups/mine` for the Coach Home athlete
/// `coach-home-01@pierre.dev`, a member of one coached group who never opened its room, and
/// `groups-mine-empty` alice's, who is in no group.
///
/// `coach-consents` carries `missed_session_notice_due`, which the server added after the first
/// capture (dravr-platform ccb8ace0f), with the value its rule gives that member: the check is
/// offered, they share and never answered it, so `true`.
///
/// `coach-roster` is `GET /api/coach/roster` for the seeded `coachhome@pierre.dev`, captured
/// against dravr-platform main on 2026-11-28 and cut to five of its 45 athletes: the first, the
/// three no longer sharing and the one with no source, each row as captured. Its `scope` and each
/// group's `athlete_count` are counted again over those five, as the server counts them. The
/// digest bodies (`coach-digest`, `coach-decision-*`, `coach-roster-refused`) are written in the
/// shapes `DigestView`, `DecisionResponse`, `DecisionConflict` and the API error envelope
/// serialize to in `crates/pierre-server/src/routes/coach_brief.rs` and
/// `services/coach_digest.rs`, with the canvas's athletes: no seeded account has a proposal
/// waiting on its coach. The live wire contract (`LiveTests/WireContractCoachTests.swift`) holds
/// the scripted coach's digest, decision and roster bodies to the server's.
///
/// `browser-signin` is `GET /api/providers/browser-signin` in the shape
/// `crates/pierre-routes-auth/src/browser_signin.rs` serializes it: the sign-in service's catalogue
/// flattened beside `extension_store_urls`. Its Garmin entry and store URLs are the literals the
/// platform's `browser_signin_test.rs` pins.
enum Fixture: String {
    case providers
    case providersAthlete = "providers-athlete"
    case notificationPreferences = "notification-preferences"
    case checkIn = "check-in"
    case coachBrief = "coach-brief"
    case group
    case coachSharing = "coach-sharing"
    case coachConsents = "coach-consents"
    case sessionActive = "session-active"
    case tokenResponsePending = "token-response-pending"
    case sessionPending403 = "session-pending-403"
    case roomsListPending401 = "rooms-list-pending-401"
    case providersNoSeat = "providers-no-seat"
    case authorizationStart = "authorization-start"
    case authorizationNoSeat = "authorization-no-seat"
    case onboardingStatus = "onboarding-status"
    case accountDeletionPreview = "account-deletion-preview"
    case accountDeletionResult = "account-deletion-result"
    case deletionEmailMismatch = "deletion-email-mismatch"
    case coachReads = "coach-reads"
    case groupInvite = "group-invite"
    case notificationPreferencesTrainingOff = "notification-preferences-training-off"
    case preferenceCoach = "preference-coach"
    case groupsMine = "groups-mine"
    case groupsMineEmpty = "groups-mine-empty"
    case coachRoster = "coach-roster"
    case coachRosterRefused = "coach-roster-refused"
    case coachDigest = "coach-digest"
    case coachDecisionValidated = "coach-decision-validated"
    case coachDecisionNothingPending = "coach-decision-nothing-pending"
    case coachDecisionNotCoached = "coach-decision-not-coached"
    case coachDecisionConflict = "coach-decision-conflict"
    case coachDecisionProposalChanged = "coach-decision-proposal-changed"
    case deviceNotTheApp = "device-not-the-app"
    case deviceRefreshSession = "device-refresh-session"
    case deviceInvalid = "device-invalid"
    case coachUnread = "coach-unread"
    case browserSignIn = "browser-signin"

    /// The captured body.
    func data() throws -> Data {
        guard let url = Bundle.module.url(forResource: rawValue, withExtension: "json", subdirectory: "Fixtures")
        else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try Data(contentsOf: url)
    }

    /// The `user` object of a captured session or token answer, re-encoded as it is stored.
    func user() throws -> Data {
        guard let document = try JSONSerialization.jsonObject(with: data()) as? [String: Any],
            let user = document["user"]
        else {
            throw CocoaError(.coderValueNotFound)
        }
        return try JSONSerialization.data(withJSONObject: user)
    }
}

/// A `SecureStore` held in memory.
///
/// A test double. It keeps the tests from writing to the login keychain of the machine that runs
/// them, and lets a test start with a stored session. It behaves like the Keychain: a missing item
/// reads as `nil`, a write replaces, removing a missing item succeeds. DravrAPI's
/// `KeychainStoreTests` exercise the live `KeychainStore`.
final class InMemorySecureStore: SecureStore, Sendable {
    private let items = Mutex<[SecureStoreKey: Data]>([:])

    func data(for key: SecureStoreKey) throws(SecureStoreError) -> Data? {
        items.withLock { $0[key] }
    }

    func set(_ data: Data, for key: SecureStoreKey) throws(SecureStoreError) {
        items.withLock { $0[key] = data }
    }

    func remove(_ key: SecureStoreKey) throws(SecureStoreError) {
        items.withLock { $0[key] = nil }
    }
}

/// A session signed in as a captured user, talking to a stub server.
struct AccountHarness {
    /// The access token the store starts with. Opaque to the client; the stub does not check it.
    static let accessToken = "access-1"
    static let refreshToken = "refresh-1"

    let server: StubServer
    let store = InMemorySecureStore()
    let session: SessionManager

    /// Creates a session whose store holds `user`'s session, over a stub answering with `handler`,
    /// reached through `transport` wrapped around the live transport.
    init(
        user: Fixture = .sessionActive,
        transport: (URLSessionTransport) -> any HTTPTransport = { $0 },
        _ handler: @escaping @Sendable (RecordedRequest) -> StubResponse
    ) throws {
        server = StubServer(handler)
        try store.set(Data(Self.accessToken.utf8), for: .accessToken)
        try store.set(Data(Self.refreshToken.utf8), for: .refreshToken)
        try store.set(try user.user(), for: .user)
        session = SessionManager(
            client: try server.client(wrap: transport), store: store,
            evidence: DeviceEvidenceProvider(service: DeviceCheckAppAttest(), store: store))
    }

    /// Creates a harness over a stub that answers each `METHOD /path` from `routes`, and `404`
    /// with no body for any other.
    init(user: Fixture = .sessionActive, routes: [String: StubResponse]) throws {
        try self.init(user: user) { request in
            routes[request.route] ?? .status(404)
        }
    }

    /// The session check of a launch, as `GET /api/auth/session`.
    static let sessionRoute = "GET /api/auth/session"

    /// Creates a harness and runs the launch's session check, as `SessionModel.run()` does before
    /// any screen loads: the server answers the active account's check with its session, and the
    /// pending account's with `403 AccountPending`, as the live server did.
    static func restored(user: Fixture = .sessionActive, routes: [String: StubResponse]) async throws -> Self {
        var all = routes
        if all[sessionRoute] == nil {
            all[sessionRoute] =
                user == .sessionActive ? try .capture(200, .sessionActive) : try .capture(403, .sessionPending403)
        }
        let harness = try Self(user: user, routes: all)
        await harness.session.restore()
        return harness
    }

    /// The routes received after the launch's session check, as `METHOD /path`.
    var routesAfterLaunch: [String] {
        Array(server.routes.drop { $0 == Self.sessionRoute })
    }
}
