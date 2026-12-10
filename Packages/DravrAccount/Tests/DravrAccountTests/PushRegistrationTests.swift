// ABOUTME: Tests the APNs device registration: the PUT's path and body, the refusals that end it, and the one refresh retry.
// ABOUTME: Refusal bodies are the envelopes dravr-platform `routes-groups/notifications.rs` writes for the device routes.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrFoundation
import Foundation
import Synchronization
import Testing

@testable import DravrAccount

@Suite("APNs device registration")
struct PushRegistrationTests {
    private static let installation = "5F0C8E1A-2B3C-4D5E-8F90-A1B2C3D4E5F6"
    private static let deviceRoute = "/api/notifications/devices/\(installation)"
    private static let token = Data([0x0A, 0xFF, 0x00, 0x7B])
    private static let bundleID = "ai.dravr.app"

    private func registration(
        _ harness: AccountHarness, installation: String? = installation, alerts: Bool = true
    ) -> PushRegistration {
        PushRegistration(
            session: harness.session, environment: .sandbox, bundleID: Self.bundleID,
            installationID: { installation }, alertsAllowed: { alerts })
    }

    @Test("a token is put under the install's id, as lowercase hex with the environment, bundle and alert permission")
    func registers() async throws {
        let harness = try AccountHarness(routes: ["PUT \(Self.deviceRoute)": .status(204)])

        let outcome = await registration(harness, alerts: false).receive(token: Self.token)

        #expect(outcome == .registered)
        let sent = try #require(harness.server.requests.first)
        #expect(sent.method == "PUT")
        #expect(sent.path == Self.deviceRoute)
        #expect(sent.header("Authorization") == "Bearer \(AccountHarness.accessToken)")
        let body = try #require(try JSONSerialization.jsonObject(with: sent.body) as? [String: Any])
        #expect(body["token"] as? String == "0aff007b")
        #expect(body["environment"] as? String == "sandbox")
        #expect(body["bundle_id"] as? String == Self.bundleID)
        #expect(body["alerts_allowed"] as? Bool == false)
        #expect(body.count == 4)
        // The token is the body's alone: never a path or query an access log keeps.
        #expect(!sent.path.contains("0aff007b"))
        #expect(sent.query.isEmpty)
    }

    @Test("a registration with no token yet, or no install id yet, sends nothing")
    func nothingToSend() async throws {
        let harness = try AccountHarness(routes: [:])

        #expect(await registration(harness).register() == .noToken)
        #expect(await registration(harness, installation: nil).receive(token: Self.token) == .noInstallation)
        #expect(harness.server.requests.isEmpty)
    }

    @Test(
        "a refusal that names the caller or the device ends the registration with no retry",
        arguments: [
            (403, Fixture.deviceNotTheApp, PushDeviceEndpoints.Refusal.notTheApp),
            (422, Fixture.deviceInvalid, PushDeviceEndpoints.Refusal.invalidDevice),
        ])
    func refused(status: Int, fixture: Fixture, reason: String) async throws {
        let harness = try AccountHarness(routes: ["PUT \(Self.deviceRoute)": try .capture(status, fixture)])

        let outcome = await registration(harness).receive(token: Self.token)

        #expect(outcome == .refused(status: status, reason: reason))
        #expect(harness.server.routes == ["PUT \(Self.deviceRoute)"])
    }

    @Test("409 refresh_session refreshes the session once, then puts the device once more")
    func refreshThenRetry() async throws {
        let puts = Mutex(0)
        let refused = try StubResponse.capture(409, .deviceRefreshSession)
        let refreshed = try Self.activeTokenResponse()
        let harness = try AccountHarness { request in
            switch request.route {
            case "PUT \(Self.deviceRoute)":
                let count = puts.withLock { put in
                    put += 1
                    return put
                }
                return count == 1 ? refused : .status(204)
            case "POST /oauth/token":
                return refreshed
            default:
                return .status(404)
            }
        }

        let outcome = await registration(harness).receive(token: Self.token)

        #expect(outcome == .registered)
        #expect(harness.server.routes == ["PUT \(Self.deviceRoute)", "POST /oauth/token", "PUT \(Self.deviceRoute)"])
        #expect(harness.server.requests.last?.header("Authorization") == "Bearer access-2")
    }

    @Test("a second refresh_session after the refresh is final: one retry, never a loop")
    func refreshOnce() async throws {
        let refused = try StubResponse.capture(409, .deviceRefreshSession)
        let refreshed = try Self.activeTokenResponse()
        let harness = try AccountHarness { request in
            request.route == "POST /oauth/token" ? refreshed : refused
        }

        let outcome = await registration(harness).receive(token: Self.token)

        #expect(outcome == .refused(status: 409, reason: PushDeviceEndpoints.Refusal.refreshSession))
        #expect(harness.server.routes.filter { $0.hasPrefix("PUT") }.count == 2)
    }

    @Test("an outage is a failure the next launch or token repeats, not a refusal")
    func outage() async throws {
        let harness = try AccountHarness(routes: ["PUT \(Self.deviceRoute)": .status(503)])

        let outcome = await registration(harness).receive(token: Self.token)

        guard case .failed = outcome else {
            Issue.record("expected a failure, got \(outcome)")
            return
        }
    }

    @Test("sign-out deletes the install's device, bounded so it never holds the sign-out up")
    func unregisters() async throws {
        let harness = try AccountHarness(routes: ["DELETE \(Self.deviceRoute)": .status(204)])

        let outcome = await registration(harness).unregister()

        #expect(outcome == .unregistered)
        let sent = try #require(harness.server.requests.first)
        #expect(sent.method == "DELETE")
        #expect(sent.path == Self.deviceRoute)
        #expect(sent.body.isEmpty)
        #expect(sent.timeout == 10)
    }

    @Test("after sign-out's delete, a registration puts nothing back until the system issues a token again")
    func unregisterDropsTheToken() async throws {
        let harness = try AccountHarness(routes: [
            "DELETE \(Self.deviceRoute)": .status(204), "PUT \(Self.deviceRoute)": .status(204),
        ])
        let device = registration(harness)
        #expect(await device.receive(token: Self.token) == .registered)

        #expect(await device.unregister() == .unregistered)
        #expect(await device.register() == .noToken)

        #expect(harness.server.requests.map(\.method) == ["PUT", "DELETE"])
    }

    @Test("a token issued after sign-out's delete puts nothing until the app asks for one again")
    func tokenAfterSignOutWaitsForTheNextAsk() async throws {
        let harness = try AccountHarness(routes: [
            "DELETE \(Self.deviceRoute)": .status(204), "PUT \(Self.deviceRoute)": .status(204),
        ])
        let device = registration(harness)
        #expect(await device.unregister() == .unregistered)

        #expect(await device.receive(token: Self.token) == .notSent)
        #expect(await device.register() == .noToken)
        #expect(harness.server.requests.map(\.method) == ["DELETE"])

        await device.expectToken()
        #expect(await device.receive(token: Self.token) == .registered)
        #expect(harness.server.requests.map(\.method) == ["DELETE", "PUT"])
    }

    @Test("a registration under way when sign-out's delete begins puts nothing for the account leaving")
    func registrationUnderWayStopsAtSignOut() async throws {
        let harness = try AccountHarness(routes: [
            "DELETE \(Self.deviceRoute)": .status(204), "PUT \(Self.deviceRoute)": .status(204),
        ])
        let (asked, askedSignal) = AsyncStream<Void>.makeStream()
        let (answer, answerSignal) = AsyncStream<Bool>.makeStream()
        let device = PushRegistration(
            session: harness.session, environment: .sandbox, bundleID: Self.bundleID,
            installationID: { Self.installation },
            alertsAllowed: {
                askedSignal.yield()
                for await allowed in answer {
                    return allowed
                }
                return false
            })
        let underWay = Task { await device.receive(token: Self.token) }
        for await _ in asked {
            break
        }

        #expect(await device.unregister() == .unregistered)
        answerSignal.yield(true)

        #expect(await underWay.value == .notSent)
        #expect(harness.server.requests.map(\.method) == ["DELETE"])
    }

    @Test("a pending account registers nothing: the device route is the active account's")
    func pendingSendsNothing() async throws {
        let harness = try await AccountHarness.restored(user: .tokenResponsePending, routes: [:])

        let outcome = await registration(harness).receive(token: Self.token)

        #expect(outcome == .notSent)
        #expect(harness.routesAfterLaunch.isEmpty)
    }

    /// The token answer of a refresh for the active account, with a new access token.
    private static func activeTokenResponse() throws -> StubResponse {
        let session = try #require(
            try JSONSerialization.jsonObject(with: Fixture.sessionActive.data()) as? [String: Any])
        let body: [String: Any] = [
            "access_token": "access-2", "token_type": "Bearer", "expires_in": 86_399, "refresh_token": "refresh-2",
            "scope": "offline_access", "user": session["user"] ?? [:],
        ]
        return StubResponse(status: 200, body: try JSONSerialization.data(withJSONObject: body))
    }
}
