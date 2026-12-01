// ABOUTME: Tests the profile writes and account deletion: the bodies the server reads and how each answer ends.
// ABOUTME: Captured answers where a live server produced them; the others answer by status and check the request.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

@Suite("Profile and account deletion")
@MainActor
struct AccountTests {
    private static let deletionRoute = "/api/user/account-deletion"

    @Test("a renamed account is checked with the server again, which republishes the user")
    func renameRestores() async throws {
        let harness = try AccountHarness(routes: [
            "PUT /api/user/profile": .status(200),
            "GET /api/auth/session": try .capture(200, .sessionActive),
        ])
        let model = ProfileModel(session: harness.session)
        #expect(await model.rename(to: "Alice"))
        #expect(harness.server.routes == ["PUT /api/user/profile", "GET /api/auth/session"])
        let body = try #require(harness.server.requests.first?.jsonBody)
        #expect(body as NSDictionary == ["display_name": "Alice"] as NSDictionary)
    }

    @Test("clearing the theme pin writes an explicit null")
    func themeNull() async throws {
        let harness = try AccountHarness(routes: ["PUT /api/user/theme": .status(200)])
        let model = ProfileModel(session: harness.session)
        #expect(await model.setTheme(nil))
        let body = try #require(harness.server.requests.first?.jsonBody)
        #expect(body as NSDictionary == ["theme": NSNull()] as NSDictionary)
    }

    @Test("a second write while one is in flight sends nothing")
    func oneWriteAtATime() async throws {
        let harness = try AccountHarness(routes: ["PUT /api/user/locale": .status(200)])
        let model = ProfileModel(session: harness.session)
        async let first = model.setLocale("fr")
        async let second = model.setLocale("de")
        let results = await [first, second]
        #expect(results.filter { $0 }.count == 1)
        #expect(harness.server.routes.filter { $0 == "PUT /api/user/locale" }.count == 1)
    }

    @Test("a delete sends the typed email and the password, and a failure keeps the session")
    func deleteRequest() async throws {
        let harness = try AccountHarness(routes: ["POST \(Self.deletionRoute)": .status(500)])
        let model = AccountDeletionModel(session: harness.session)
        #expect(await model.delete(confirmEmail: "alice@acme.com", password: "secret") == .failed)
        let body = try #require(harness.server.requests.first?.jsonBody)
        #expect(body as NSDictionary == ["confirm_email": "alice@acme.com", "password": "secret"] as NSDictionary)
        #expect(model.deleting.error?.apiError?.status == 500)
        #expect(await harness.session.state.user != nil)
    }

    @Test("a deleted account gets its receipt and this device signs out")
    func deleteSucceeds() async throws {
        let harness = try AccountHarness(routes: [
            "POST \(Self.deletionRoute)": try .capture(200, .accountDeletionResult),
            "POST /api/auth/logout": .status(200),
        ])
        let model = AccountDeletionModel(session: harness.session)
        let outcome = await model.delete(confirmEmail: "coach-home-07@pierre.dev", password: "secret")
        guard case .deleted(let result) = outcome else {
            Issue.record("expected a deletion, got \(outcome)")
            return
        }
        #expect(result.disconnectedProviders == ["strava"])
        #expect(result.receipt.seq == 1)
        #expect(result.receipt.id == "fb572f1a-4e3b-4f2e-aa07-e5be1769da69")
        #expect(await harness.session.state == .signedOut(.accountDeleted(result.receipt)))
        #expect(AccountGate(await harness.session.state) == .signIn(.accountDeleted(result.receipt)))
        #expect(harness.server.routes == ["POST \(Self.deletionRoute)", "POST /api/auth/logout"])
        #expect(model.deleting.error == nil)
        #expect(!model.deleting.isSaving)
    }

    @Test("the server's refusal of a wrong email reads as that refusal and keeps the session")
    func deleteRefusedForEmail() async throws {
        let harness = try AccountHarness(routes: [
            "POST \(Self.deletionRoute)": try .capture(400, .deletionEmailMismatch)
        ])
        let model = AccountDeletionModel(session: harness.session)
        #expect(await model.delete(confirmEmail: "someone@else.test", password: "secret") == .refused(.emailMismatch))
        #expect(await harness.session.state.user != nil)
    }

    @Test("a second delete while one is in flight sends nothing and says so")
    func secondDeleteIsBusy() async throws {
        let harness = try AccountHarness(routes: ["POST \(Self.deletionRoute)": .status(500)])
        let model = AccountDeletionModel(session: harness.session)
        async let first = model.delete(confirmEmail: "alice@acme.com", password: "secret")
        async let second = model.delete(confirmEmail: "alice@acme.com", password: "secret")
        let outcomes = await [first, second]
        #expect(outcomes.contains(.alreadyDeleting))
        #expect(harness.server.routes == ["POST \(Self.deletionRoute)"])
    }

    @Test("the captured preview names the confirmation, the providers by their cards, and the blocker")
    func deletionPreview() async throws {
        let harness = try AccountHarness(routes: [
            "GET \(Self.deletionRoute)": try .capture(200, .accountDeletionPreview),
            "GET /api/providers": try .capture(200, .providers),
        ])
        let model = AccountDeletionModel(session: harness.session)
        await model.load()
        let preview = try #require(model.preview.value)
        #expect(preview.email == "alice@acme.com")
        #expect(preview.requiresPassword)
        #expect(preview.providers == ["strava", "trainingpeaks"])
        #expect(model.providerNames == ["Strava", "TrainingPeaks"])
        #expect(preview.blockers == [DeletionBlocker(kind: "coaches_coaching_group", detail: "TrainingPeaks Squad")])
    }

    @Test("a provider key with no card keeps the server's spelling, and unread cards name nothing")
    func deletionProviderWithoutCard() async throws {
        let harness = try AccountHarness(routes: [
            "GET \(Self.deletionRoute)": try .capture(200, .accountDeletionPreview),
            "GET /api/providers": .status(500),
        ])
        let model = AccountDeletionModel(session: harness.session)
        await model.load()
        #expect(model.cards.error != nil)
        #expect(model.providerNames == ["strava", "trainingpeaks"])
    }

    @Test("a provider's user-facing key finds the name on its card, whichever key the card has")
    func providerNameFromKey() async throws {
        let harness = try AccountHarness(routes: ["GET /api/providers": try .capture(200, .providers)])
        let model = DataSourcesModel(session: harness.session)
        await model.load()
        let cards = try #require(model.cards.value)
        #expect(ProviderCard.displayName(forProviderKey: "strava", in: cards) == "Strava")
        #expect(ProviderCard.displayName(forProviderKey: "intervals_icu", in: cards) == "Intervals.icu")
        #expect(ProviderCard.displayName(forProviderKey: "unknown_source", in: cards) == nil)
        #expect(ProviderCard.displayName(forProviderKey: "strava", in: []) == nil)
    }

    @Test("the captured onboarding status decodes its steps")
    func onboardingStatus() async throws {
        let harness = try AccountHarness(routes: ["GET /api/me/onboarding-status": try .capture(200, .onboardingStatus)]
        )
        let model = ProfileModel(session: harness.session)
        await model.load()
        let status = try #require(model.onboarding.value)
        #expect(!status.needsProviderConnection)
        #expect(status.pillarsCovered == 0)
        #expect(status.pillarsTotal == 7)
        #expect(!status.onboardingComplete)
        #expect(status.steps.map(\.stepID) == ["coach_proposal", "connect_provider"])
        #expect(status.steps.map(\.status) == [.skipped, .complete])
        #expect(status.chosenChannel == nil)
        #expect(!status.coachesOthers)
        #expect(!status.settledByInvite)
    }

    @Test("a federated account's delete sends no password")
    func deleteWithoutPassword() async throws {
        let harness = try AccountHarness(routes: ["POST \(Self.deletionRoute)": .status(500)])
        let model = AccountDeletionModel(session: harness.session)
        _ = await model.delete(confirmEmail: "alice@acme.com", password: nil)
        let body = try #require(harness.server.requests.first?.jsonBody)
        #expect(body as NSDictionary == ["confirm_email": "alice@acme.com"] as NSDictionary)
    }

    @Test(
        "the route's refusals read as typed reasons",
        arguments: [
            (400, "email_mismatch", DeletionRefusal?.some(.emailMismatch)),
            (403, "password_required", .passwordRequired),
            (403, "password_incorrect", .passwordIncorrect),
            (409, "blocked", .blocked),
            (429, "too_many_attempts", .tooManyAttempts(retryAfter: nil)),
            (400, "invalid_request", nil),
        ])
    func refusals(status: Int, code: String, expected: DeletionRefusal?) {
        let error = AccountError.api(.oauth(OAuthError(status: status, code: OAuthErrorCode(rawValue: code))))
        #expect(DeletionRefusal(error) == expected)
    }

    @Test("a server failure is not a refusal")
    func serverFailureIsNotRefusal() {
        let error = AccountError.api(.server(ServerError(status: 403, code: .accountPending, message: "m")))
        #expect(DeletionRefusal(error) == nil)
    }
}
