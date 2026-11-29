// ABOUTME: Tests the screen each session state opens and the remedy each failed sign-in is read as.
// ABOUTME: Users are the ones a live server returned for the seeded active and pending accounts.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

@Suite("Account gate")
struct AccountGateTests {
    private static func user(_ fixture: Fixture) throws -> UserInfo {
        try WireCoding.makeDecoder().decode(UserInfo.self, from: fixture.user())
    }

    @Test("an unread session is the launch screen, never the sign-in screen")
    func restoring() {
        #expect(AccountGate(.restoring) == .restoring)
    }

    @Test(
        "a signed-out state opens sign-in with the reason the session ended",
        arguments: [SignOutReason?.none, .userInitiated, .sessionExpired, .storageUnavailable])
    func signedOut(reason: SignOutReason?) {
        #expect(AccountGate(.signedOut(reason)) == .signIn(reason))
    }

    @Test("a refresh refused for suspension opens the suspended screen with no session")
    func suspendedBySignOut() {
        #expect(AccountGate(.signedOut(.accountSuspended)) == .suspended(nil))
    }

    @Test("each standing of a signed-in account opens its own screen, keeping the user")
    func standings() throws {
        let active = try Self.user(.sessionActive)
        let pending = try Self.user(.tokenResponsePending)
        #expect(AccountGate(.signedIn(active, standing: .active)) == .active(active))
        #expect(AccountGate(.signedIn(pending, standing: .pending)) == .pending(pending))
        #expect(AccountGate(.signedIn(active, standing: .suspended)) == .suspended(active))
    }

    @Test("a pending account's restored session opens the waiting screen")
    func restoredPending() async throws {
        let harness = try await AccountHarness.restored(user: .tokenResponsePending, routes: [:])
        guard case .pending(let user) = AccountGate(await harness.session.state) else {
            Issue.record("a pending account did not open the waiting screen")
            return
        }
        #expect(user == (try Self.user(.tokenResponsePending)))
    }

    @Test(
        "a failed sign-in is read as the one thing the person can do",
        arguments: [
            (SignInError.deviceIntegrityRefused, SignInFailure.deviceNotVerified),
            (.exchange(.transport(.offline)), .offline),
            (.exchange(.transport(.timedOut)), .offline),
            (.exchange(.transport(.connection(.cannotConnectToHost))), .offline),
            (.exchange(.unexpectedStatus(status: 500, requestID: nil, retryAfter: nil)), .failed),
            (.refused(code: "access_denied", description: nil), .failed),
            (.stateMismatch, .failed),
            (.issuerMismatch, .failed),
            (.presentation(code: 1), .failed),
            (.missingCode, .failed),
        ])
    func signInFailure(error: SignInError, expected: SignInFailure) {
        #expect(SignInFailure(error) == expected)
    }
}
