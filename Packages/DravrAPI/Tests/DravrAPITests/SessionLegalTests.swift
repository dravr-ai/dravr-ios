// ABOUTME: Tests the session's legal standing: a blocking status or a 403 LegalAcceptanceRequired refuses, a notice period does not.
// ABOUTME: The session is always kept, a legal refusal outlives a read that says nothing of it, and an acceptance clears it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@Suite("Session legal standing")
struct SessionLegalTests {
    /// The store keeps timestamps to the millisecond.
    private static let storedPrecision: TimeInterval = 0.001

    private static func required(terms: String = "2026-12-01") throws -> LegalRequirement {
        try WireCoding.makeDecoder().decode(LegalRequirement.self, from: Data(LegalFixture.required(terms: terms).utf8))
    }

    /// A harness whose session reads answer `legal` on the user.
    private static func harness(legal: String) throws -> SessionHarness {
        let harness = try SessionHarness()
        harness.backend.update { $0.user = LegalFixture.user(legal: legal) }
        return harness
    }

    private static func standing(_ state: AuthState) -> AccountStanding? {
        guard case .signedIn(_, let standing) = state else {
            return nil
        }
        return standing
    }

    @Test("a session read saying blocking puts the account on the legal gate, with the requirement")
    func blockingRead() async throws {
        let harness = try Self.harness(legal: LegalFixture.status(outstanding: true, blocking: true))
        let state = await harness.session.restore()
        #expect(Self.standing(state) == .legalAcceptanceRequired(try Self.required()))
        #expect(harness.store.string(for: .refreshToken) == "refresh-1")
    }

    @Test("an outstanding acceptance from a server that sends no blocking refuses")
    func outstandingWithoutBlocking() async throws {
        let harness = try Self.harness(legal: LegalFixture.status(outstanding: true))
        #expect(Self.standing(await harness.session.restore()) == .legalAcceptanceRequired(try Self.required()))
    }

    @Test("a notice period leaves the account active: the product stays usable")
    func noticePeriod() async throws {
        let harness = try Self.harness(
            legal: LegalFixture.status(outstanding: true, blocking: false, accepted: LegalFixture.acceptedEarlier))
        let state = await harness.session.restore()
        #expect(Self.standing(state) == .active)
        #expect(state.user?.legal?.isNoticeDue == true)
    }

    @Test("a stored blocked user opens on the gate before the server answers")
    func storedBlockedUser() async throws {
        let harness = try SessionHarness()
        try harness.store.set(
            Data(LegalFixture.user(legal: LegalFixture.status(outstanding: true)).utf8), for: .user)
        harness.backend.update { $0.sessionAnswers = [.failure(.notConnectedToInternet)] }
        #expect(Self.standing(await harness.session.restore()) == .legalAcceptanceRequired(try Self.required()))
    }

    @Test("a 403 LegalAcceptanceRequired from any call enters the gate and keeps the session")
    func refusalFromAnyCall() async throws {
        let harness = try SessionHarness()
        harness.backend.update { $0.apiAnswers = [.json(403, LegalFixture.refusal())] }
        await #expect(throws: APIError.self) {
            _ = try await harness.session.send(anyRoute)
        }
        let state = await harness.session.state
        #expect(state.user?.email == "lea@example.com")
        #expect(Self.standing(state) == .legalAcceptanceRequired(try Self.required()))
        #expect(harness.store.string(for: .accessToken) == "access-1")
        #expect(harness.store.string(for: .refreshToken) == "refresh-1")
        #expect(harness.server.requests(to: "/oauth/token").isEmpty, "a 403 is not a lapsed token")
    }

    @Test("a refusal without a requirement takes the stored user's, or none")
    func refusalWithoutRequirement() async throws {
        let harness = try SessionHarness()
        harness.backend.update { $0.apiAnswers = [.json(403, LegalFixture.refusal(required: nil))] }
        await #expect(throws: APIError.self) {
            _ = try await harness.session.send(anyRoute)
        }
        #expect(Self.standing(await harness.session.state) == .legalAcceptanceRequired(nil))
    }

    @Test("a legal refusal stands through a read that says nothing of it, and leaves once a read says settled")
    func refusalOutlivesSilentRead() async throws {
        let harness = try SessionHarness()
        harness.backend.update { $0.apiAnswers = [.json(403, LegalFixture.refusal())] }
        await #expect(throws: APIError.self) {
            _ = try await harness.session.send(anyRoute)
        }
        // The backend's user has no `legal`, as an older server's.
        #expect(Self.standing(await harness.session.restore()) == .legalAcceptanceRequired(try Self.required()))
        harness.backend.update {
            $0.user = LegalFixture.user(
                legal: LegalFixture.status(outstanding: false, blocking: false, accepted: LegalFixture.acceptedEarlier))
        }
        #expect(Self.standing(await harness.session.restore()) == .active)
    }

    @Test("a refresh whose answer carries no user keeps a legal refusal")
    func refreshWithoutUserKeepsRefusal() async throws {
        let harness = try Self.harness(
            legal: LegalFixture.status(outstanding: true, blocking: false, accepted: LegalFixture.acceptedEarlier))
        await harness.session.restore()
        harness.backend.update {
            $0.apiAnswers = [.json(403, LegalFixture.refusal())]
            $0.refreshAnswers = [
                .json(200, #"{"access_token":"access-9","token_type":"Bearer","expires_in":86399}"#)
            ]
        }
        await #expect(throws: APIError.self) {
            _ = try await harness.session.send(anyRoute)
        }
        try await harness.session.renew()
        #expect(Self.standing(await harness.session.state) == .legalAcceptanceRequired(try Self.required()))
    }

    @Test("the status an acceptance answered with is adopted at once, and stored")
    func adoptsAcceptance() async throws {
        let harness = try Self.harness(legal: LegalFixture.status(outstanding: true, blocking: true))
        await harness.session.restore()
        let settled = try WireCoding.makeDecoder().decode(
            LegalStatus.self,
            from: Data(
                LegalFixture.status(outstanding: false, blocking: false, accepted: LegalFixture.acceptedEarlier).utf8))
        await harness.session.adoptLegalStatus(settled)
        let state = await harness.session.state
        #expect(Self.standing(state) == .active)
        #expect(state.user?.legal == settled)
        let stored = try #require(harness.store.string(for: .user))
        // The store keeps timestamps to the millisecond, so the acceptance time is compared to it.
        let storedLegal = try #require(try UserInfoFixture.decode(stored).legal)
        #expect(storedLegal.required == settled.required)
        #expect(storedLegal.outstanding == settled.outstanding)
        #expect(storedLegal.blocking == settled.blocking)
        let storedAt = try #require(storedLegal.accepted?.acceptedAt)
        let settledAt = try #require(settled.accepted?.acceptedAt)
        #expect(abs(storedAt.timeIntervalSince(settledAt)) < Self.storedPrecision)
    }

    @Test("versions that moved under an existing account's ask keep it asked, never refused")
    func movedVersionsKeepTheAsk() async throws {
        let harness = try Self.harness(legal: LegalFixture.status(outstanding: true, blocking: false, askOnly: true))
        await harness.session.restore()
        let moved = try Self.required(terms: "2027-02-01")
        await harness.session.adoptLegalRequirement(moved)
        let state = await harness.session.state
        let legal = try #require(state.user?.legal)
        #expect(legal.isAskOnly)
        #expect(legal.required == moved)
        #expect(!legal.isBlocking)
        #expect(Self.standing(state) == .active)
    }

    @Test("a pending account stays pending whatever its legal status says")
    func pendingFirst() async throws {
        let harness = try SessionHarness()
        let pending = UserInfoFixture.pending.replacingOccurrences(
            of: "\"analytics_consent_answered\": false",
            with: "\"analytics_consent_answered\": false, \"legal\": \(LegalFixture.status(outstanding: true))")
        try harness.store.set(Data(pending.utf8), for: .user)
        harness.backend.update { $0.sessionAnswers = [.failure(.notConnectedToInternet)] }
        #expect(Self.standing(await harness.session.restore()) == .pending)
    }
}

@Suite("SessionModel checks")
@MainActor
struct SessionModelCheckTests {
    @Test("each session check is counted: the launch's, then every refresh")
    func countsChecks() async throws {
        let harness = try SessionHarness()
        let model = SessionModel(
            session: harness.session, configuration: try harness.server.configuration(),
            locale: ClientLocale(preferredLanguages: ["fr"], appLanguage: "fr"))
        #expect(model.sessionChecks == 0)
        await model.refresh()
        #expect(model.sessionChecks == 1)
        await model.refresh()
        #expect(model.sessionChecks == 2)
        #expect(harness.server.requests(to: "/api/auth/session").count == 2)
    }
}
