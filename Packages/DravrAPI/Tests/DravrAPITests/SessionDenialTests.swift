// ABOUTME: Tests a refresh refused with access_denied, per the reason the server names.
// ABOUTME: A suspended or pending account keeps its tokens and resumes; only a denied grant signs out.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@Suite("Refresh refused with access_denied")
struct SessionDenialTests {
    /// A harness whose stored access token the server no longer accepts, so the next call refreshes,
    /// and whose next refresh is refused with `access_denied` naming `reason`.
    private func denied(reason: String?) throws -> SessionHarness {
        let harness = try SessionHarness()
        try harness.store.set(Data("access-lapsed".utf8), for: .accessToken)
        harness.backend.update {
            $0.refreshAnswers = [ScriptedBackend.oauthError(400, "access_denied", reason: reason)]
        }
        return harness
    }

    /// The refusal the call that met the refused refresh throws.
    private func refusal(of harness: SessionHarness) async -> OAuthError? {
        do {
            _ = try await harness.session.send(anyRoute)
            Issue.record("the call must fail")
            return nil
        } catch {
            guard case .oauth(let refusal) = error else {
                Issue.record("expected the token refusal, got \(error)")
                return nil
            }
            return refusal
        }
    }

    @Test(
        "a suspended or pending account keeps its session and stored tokens and shows its standing",
        arguments: [("account_suspended", AccountStanding.suspended), ("account_pending", .pending)])
    func keepsTheSession(reason: String, standing: AccountStanding) async throws {
        let harness = try denied(reason: reason)
        let refusal = await refusal(of: harness)

        #expect(refusal?.code == .accessDenied)
        #expect(refusal?.reason == OAuthDenialReason(rawValue: reason))
        guard case .signedIn(_, let current) = await harness.session.state else {
            Issue.record("the session ended")
            return
        }
        #expect(current == standing)
        #expect(harness.store.string(for: .accessToken) == "access-lapsed")
        #expect(harness.store.string(for: .refreshToken) == "refresh-1")
        #expect(harness.store.string(for: .user) != nil)
    }

    @Test("a lifted suspension resumes with the same refresh token and no new sign-in")
    func reinstated() async throws {
        let harness = try denied(reason: "account_suspended")
        _ = await refusal(of: harness)
        guard case .signedIn(_, .suspended) = await harness.session.state else {
            Issue.record("the suspension did not show")
            return
        }

        // The admin lifts the suspension; the app comes back to the foreground.
        let restored = await harness.session.restore()

        guard case .signedIn(_, .active) = restored else {
            Issue.record("the session did not resume, got \(restored)")
            return
        }
        let presented = harness.tokenRequests(grant: "refresh_token").compactMap { $0.form["refresh_token"] }
        #expect(presented == ["refresh-1", "refresh-1"])
        #expect(harness.tokenRequests(grant: "authorization_code").isEmpty)
        #expect(harness.store.string(for: .refreshToken) == "refresh-2")
    }

    @Test("an account denied the grant itself signs out, says why, empties the store and revokes the token")
    func permissionDenied() async throws {
        let harness = try denied(reason: "permission_denied")
        await #expect(throws: APIError.signedOut) {
            try await harness.session.send(anyRoute)
        }
        #expect(await harness.session.state == .signedOut(.accessDenied))
        #expect(harness.store.string(for: .accessToken) == nil)
        #expect(harness.store.string(for: .refreshToken) == nil)
        #expect(harness.store.string(for: .user) == nil)
        let revoked = try #require(harness.server.requests(to: "/api/auth/logout").first)
        #expect(revoked.bodyText == #"{"refresh_token":"refresh-1"}"#)
    }

    @Test(
        "a reason this build does not know, or none, keeps the session as it was and throws the refusal",
        arguments: [String?.none, "legal_acceptance_required", "account_frozen"])
    func unknownReason(reason: String?) async throws {
        let harness = try denied(reason: reason)
        let refusal = await refusal(of: harness)

        #expect(refusal?.code == .accessDenied)
        #expect(refusal?.reason == reason.map(OAuthDenialReason.init(rawValue:)))
        guard case .signedIn(_, let standing) = await harness.session.state else {
            Issue.record("the session ended")
            return
        }
        #expect(standing == .active)
        #expect(harness.store.string(for: .refreshToken) == "refresh-1")
        // The next refresh asks again, and the session recovers when the server answers.
        #expect(try await harness.session.send(anyRoute).status == 200)
    }
}
