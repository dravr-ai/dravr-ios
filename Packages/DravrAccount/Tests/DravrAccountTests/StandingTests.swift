// ABOUTME: Tests that a pending account never calls a route the server answers it 401, and how its standing is read.
// ABOUTME: The pending answers are the ones a live server gave the seeded pending account.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

@Suite("Account standing")
@MainActor
struct StandingTests {
    private static let tokenRoute = "POST /oauth/token"
    private static let sessionRoute = "GET /api/auth/session"

    private func standing(of session: SessionManager) async -> AccountStanding? {
        guard case .signedIn(_, let standing) = await session.state else {
            return nil
        }
        return standing
    }

    @Test(
        "only an active account is admitted to an active-only route",
        arguments: [
            (RouteAdmission.activeOnly, AccountStanding.active, true),
            (.activeOnly, .pending, false),
            (.activeOnly, .suspended, false),
            (.anyStanding, .pending, true),
            (.anyStanding, .suspended, true),
        ])
    func admission(route: RouteAdmission, standing: AccountStanding, admitted: Bool) {
        #expect(route.admits(standing) == admitted)
    }

    @Test("without the gate, the 401 a pending account gets ends its session")
    func unauthorizedEndsSession() async throws {
        let harness = try AccountHarness(
            user: .tokenResponsePending,
            routes: [
                "GET /api/chat/conversations": try .capture(401, .roomsListPending401),
                Self.tokenRoute: try .capture(200, .tokenResponsePending),
            ])
        await #expect(throws: APIError.signedOut) {
            try await harness.session.send(APIRequest(.get, "/api/chat/conversations"))
        }
        #expect(await harness.session.state == .signedOut(.sessionExpired))
    }

    @Test("a pending account's active-only loads send nothing and keep the session")
    func pendingSendsNothing() async throws {
        let harness = try await AccountHarness.restored(user: .tokenResponsePending, routes: [:])
        let checkIn = CheckInModel(session: harness.session)
        let preferences = NotificationPreferencesModel(session: harness.session)
        let profile = ProfileModel(session: harness.session)
        await checkIn.load()
        await preferences.load()
        await profile.load()
        #expect(checkIn.checkIn.error == .notSent(.pending))
        #expect(preferences.preferences.error?.standing == .pending)
        #expect(profile.onboarding.error == .notSent(.pending))
        #expect(harness.routesAfterLaunch.isEmpty)
        #expect(await standing(of: harness.session) == .pending)
    }

    @Test("a pending account still reads the routes that answer it 403 at worst")
    func pendingReachesOpenRoutes() async throws {
        // The live server answered `GET /api/providers` for this account `403 AccountPending`, in
        // the envelope captured from its session check.
        let harness = try await AccountHarness.restored(
            user: .tokenResponsePending, routes: ["GET /api/providers": try .capture(403, .sessionPending403)])
        let model = DataSourcesModel(session: harness.session)
        await model.load()
        #expect(harness.routesAfterLaunch == ["GET /api/providers"])
        #expect(model.cards.error?.standing == .pending)
        #expect(await standing(of: harness.session) == .pending)
    }

    @Test("the session check's 403 AccountPending turns an active account pending, and the gate follows")
    func sessionCheckSetsStanding() async throws {
        let harness = try await AccountHarness.restored(
            routes: [Self.sessionRoute: try .capture(403, .sessionPending403)])
        #expect(await standing(of: harness.session) == .pending)
        let model = CoachBriefModel(session: harness.session)
        await model.load()
        #expect(model.brief.error == .notSent(.pending))
        #expect(harness.server.routes == [Self.sessionRoute])
    }

    @Test("a pending account's check renews its tokens, whose answer carries its status")
    func pendingRecheckRenews() async throws {
        let harness = try await AccountHarness.restored(
            user: .tokenResponsePending, routes: [Self.tokenRoute: try .capture(200, .tokenResponsePending)])
        let model = StandingCheckModel(session: harness.session)
        let state = await model.recheck()
        #expect(harness.routesAfterLaunch == [Self.tokenRoute])
        #expect(state.user?.email == "eve@pending.com")
        #expect(await standing(of: harness.session) == .pending)
        #expect(model.checking.error == nil)
        #expect(!model.checking.isSaving)
    }

    @Test("an active account's check restores the session")
    func activeRecheckRestores() async throws {
        let harness = try await AccountHarness.restored(routes: [:])
        let model = StandingCheckModel(session: harness.session)
        let state = await model.recheck()
        #expect(harness.server.routes == [Self.sessionRoute, Self.sessionRoute])
        #expect(state.user?.email == "alice@acme.com")
        #expect(await standing(of: harness.session) == .active)
    }

    @Test("a failed renewal keeps the session and says why")
    func failedRecheck() async throws {
        let harness = try await AccountHarness.restored(
            user: .tokenResponsePending, routes: [Self.tokenRoute: .status(503)])
        let model = StandingCheckModel(session: harness.session)
        await model.recheck()
        #expect(model.checking.error?.apiError?.status == 503)
        #expect(await standing(of: harness.session) == .pending)
    }

    @Test(
        "a renewal refused for the account's standing answers the check and sets that standing",
        arguments: [("account_suspended", AccountStanding.suspended), ("account_pending", .pending)])
    func refusedRecheck(reason: String, expected: AccountStanding) async throws {
        let body = #"{"error":"access_denied","error_description":"refused","reason":"\#(reason)"}"#
        let refusal = StubResponse(status: 400, body: Data(body.utf8))
        let harness = try await AccountHarness.restored(
            user: .tokenResponsePending, routes: [Self.tokenRoute: refusal])
        let model = StandingCheckModel(session: harness.session)
        await model.recheck()
        #expect(model.checking.error == nil)
        #expect(await standing(of: harness.session) == expected)
    }

    @Test(
        "an error names the standing that stopped the call, from either side",
        arguments: [
            (AccountError.notSent(.suspended), AccountStanding?.some(.suspended)),
            (.api(.server(ServerError(status: 403, code: .accountPending, message: "m"))), .pending),
            (.api(.server(ServerError(status: 403, code: .accountSuspended, message: "m"))), .suspended),
            (.api(.server(ServerError(status: 403, code: .permissionDenied, message: "m"))), nil),
            (.api(.oauth(OAuthError(status: 400, code: .accessDenied, reason: .accountSuspended))), .suspended),
            (.api(.oauth(OAuthError(status: 400, code: .accessDenied, reason: .permissionDenied))), nil),
            (.api(.transport(.offline)), nil),
        ])
    func errorStanding(error: AccountError, standing: AccountStanding?) {
        #expect(error.standing == standing)
    }
}
