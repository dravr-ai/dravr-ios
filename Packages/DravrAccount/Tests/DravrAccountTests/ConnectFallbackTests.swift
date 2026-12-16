// ABOUTME: Tests where a failed sign-in or a refused authorization goes next, case for case as connect-plan.ts does.
// ABOUTME: Mirrors dravr-platform `packages/shared-constants/__tests__/connect-plan.test.ts`, so the two cannot drift.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

/// A card in the server's shape: `fields` over a card that is not connected and asks no notice,
/// as `card()` builds one in `connect-plan.test.ts`.
private func card(_ provider: String, _ fields: [String: Any] = [:]) throws -> ProviderCard {
    var body: [String: Any] = [
        "provider": provider, "display_name": provider, "description": "", "requires_oauth": true,
        "connected": false, "needs_reauth": false, "capabilities": [String](), "consent_required": false,
        "own_app_required": false, "history": ["state": "not_applicable"],
    ]
    body.merge(fields) { _, new in new }
    return try WireCoding.makeDecoder().decode(ProviderCard.self, from: JSONSerialization.data(withJSONObject: body))
}

/// A card whose sign-in goes first, with `seats` authorization seats left (`signInFirst`).
private func signInFirst(_ provider: String, seats: Int, connected: Bool = false) throws -> ProviderCard {
    try card(provider, ["connected": connected, "recommended_backend": "mirror", "seats_left": seats])
}

/// A card's recommended backend, seats and connection, as one case of a table.
struct SeatedCard: Sendable, CustomTestStringConvertible {
    let provider: String
    let backend: String
    let seats: Int?
    var connected = false

    var testDescription: String {
        "\(provider) \(backend) seats \(seats.map(String.init) ?? "none")\(connected ? " connected" : "")"
    }
}

@Suite("Connect fallbacks")
struct ConnectFallbackTests {
    @Test(
        "only a refused Strava authorization opens its sign-in",
        arguments: [("strava", AccountSignInTarget?.some(.strava)), ("garmin", nil), ("whoop", nil)])
    func credentialFallbackOnRefusal(provider: String, expected: AccountSignInTarget?) {
        #expect(ConnectPlan.credentialFallbackOnRefusal(provider: provider, after: ConnectConsents()) == expected)
    }

    @Test("a refused Strava authorization that followed its sign-in failing opens nothing, which would loop")
    func noFallbackAfterBlockedSignIn() {
        let afterSignIn = ConnectConsents(noticeAccepted: true, signInBlocked: true)
        #expect(ConnectPlan.credentialFallbackOnRefusal(provider: "strava", after: afterSignIn) == nil)
        let ticked = ConnectConsents(offered: [.garminAI])
        #expect(ConnectPlan.credentialFallbackOnRefusal(provider: "strava", after: ticked) == .strava)
    }

    @Test("a card whose sign-in goes first with a seat free falls back to its authorization")
    func fallsBackWithASeat() throws {
        #expect(ConnectPlan.oauthFallbackTarget(for: try signInFirst("sciotte", seats: 3)) == .strava)
        #expect(ConnectPlan.oauthFallbackTarget(for: try signInFirst("sciotte_garmin", seats: 1)) == .garmin)
    }

    @Test("a reconnect whose sign-in goes first falls back while a seat is free")
    func reconnectFallsBack() throws {
        let deadGrant = try card(
            "sciotte_garmin",
            [
                "connected": true, "connected_backend": "garmin", "needs_reauth": true,
                "recommended_backend": "mirror", "seats_left": 3,
            ])
        #expect(ConnectPlan.oauthFallbackTarget(for: deadGrant) == .garmin)
        let deadSession = try card(
            "sciotte",
            [
                "connected": true, "connected_backend": "sciotte", "needs_reauth": true,
                "recommended_backend": "mirror", "seats_left": 2,
            ])
        #expect(ConnectPlan.oauthFallbackTarget(for: deadSession) == .strava)
        let poolFull = try card(
            "sciotte_garmin",
            [
                "connected": true, "connected_backend": "garmin", "needs_reauth": true,
                "recommended_backend": "mirror", "seats_left": 0,
            ])
        #expect(ConnectPlan.oauthFallbackTarget(for: poolFull) == nil)
    }

    @Test(
        "no authorization to fall back to: pool full, authorization first, connected, COROS, no seats",
        arguments: [
            SeatedCard(provider: "sciotte", backend: "mirror", seats: 0),
            SeatedCard(provider: "sciotte", backend: "oauth", seats: 3),
            SeatedCard(provider: "sciotte", backend: "mirror", seats: 3, connected: true),
            SeatedCard(provider: "sciotte_coros", backend: "mirror", seats: 3),
            SeatedCard(provider: "sciotte", backend: "mirror", seats: nil),
        ])
    func noFallback(seated: SeatedCard) throws {
        var fields: [String: Any] = ["recommended_backend": seated.backend, "connected": seated.connected]
        if let seats = seated.seats {
            fields["seats_left"] = seats
        }
        #expect(ConnectPlan.oauthFallbackTarget(for: try card(seated.provider, fields)) == nil)
    }

    @Test(
        "a sign-in moves on by itself only when it could not complete or met a challenge",
        arguments: [
            ("sign_in_unavailable", true), ("login_challenge", true), ("login_flow_expired", false),
            ("login_cancelled", false), ("no_seat", false), (String?.none, false),
        ])
    func movesOnByItself(reason: String?, expected: Bool) {
        #expect(ConnectPlan.signInFallsBackToOAuth(reason: reason) == expected)
    }

    @Test("the provider's page is offered once, and again only after a sign-in it did not remember")
    func providerPageOnce() {
        #expect(ConnectPlan.offersProviderPage(tried: false, after: .unavailable))
        #expect(!ConnectPlan.offersProviderPage(tried: true, after: .unavailable))
        #expect(!ConnectPlan.offersProviderPage(tried: true, after: .providerPageFailed))
        #expect(ConnectPlan.offersProviderPage(tried: true, after: .notRemembered))
    }

    @Test(
        "a provider slug names the card of its sign-in, any other slug a card key",
        arguments: [
            ("strava", "sciotte"), ("garmin", "sciotte_garmin"), ("coros", "sciotte_coros"),
            ("trainingpeaks", "sciotte_trainingpeaks"), ("sciotte_garmin", "sciotte_garmin"), ("whoop", "whoop"),
        ])
    func cardForSlug(slug: String, key: String) throws {
        let cards = try ["sciotte", "sciotte_garmin", "sciotte_coros", "sciotte_trainingpeaks", "whoop"].map {
            try card($0)
        }
        #expect(ConnectPlan.card(forSlug: slug, in: cards)?.provider == key)
        #expect(ConnectPlan.card(forSlug: "polar", in: cards) == nil)
    }

    @Test(
        "a chat reconnect opens in the app only for a card the app knows that asks for it",
        arguments: [
            ("strava", String?.none), ("garmin", "sciotte_garmin"), ("whoop", "whoop"), ("polar", nil),
        ])
    func reconnecting(slug: String, opens: String?) throws {
        let list = try WireCoding.makeDecoder().decode(CardList.self, from: Fixture.providersAthlete.data())
        #expect(SourceRow.reconnecting(slug: slug, in: list.providers)?.id == opens)
    }

    @Test("a link runs the account sign-in with the notice and consents the row's own step carries")
    func linkAndTapCarryTheSameTerms() throws {
        let list = try WireCoding.makeDecoder().decode(CardList.self, from: Fixture.providersAthlete.data())
        let seeded = SourceRow(try #require(list.providers.first { $0.provider == "sciotte_garmin" }))
        #expect(seeded.linkAction == seeded.action)
        let garmin = SourceRow(try card("sciotte_garmin", ["recommended_backend": "oauth", "seats_left": 3]))
        guard case .authorize(_, let notice, let offered) = garmin.action else {
            Issue.record("Garmin's tap does not authorize first: \(String(describing: garmin.action))")
            return
        }
        #expect(garmin.linkAction == .accountSignIn(.garmin, notice: notice, offered: offered))
        #expect(!offered.isEmpty)
        let dead = SourceRow(
            try card(
                "sciotte",
                ["connected": true, "needs_reauth": true, "recommended_backend": "mirror", "seats_left": 3]))
        #expect(dead.linkAction == dead.action)
        let history = SourceRow(
            try card(
                "sciotte",
                ["connected": true, "history": ["state": "needed", "sign_in_target": "sciotte_garmin"]]))
        #expect(history.action == .addHistory(.garmin))
        #expect(history.linkAction == history.action)
        let whoop = SourceRow(try #require(list.providers.first { $0.provider == "whoop" }))
        #expect(whoop.action != nil)
        #expect(whoop.linkAction == nil)
        let connected = SourceRow(try #require(list.providers.first { $0.provider == "sciotte" }))
        #expect(connected.linkAction == nil)
    }

    @Test("a dead Strava session reconnects in the app")
    func deadSessionReconnects() throws {
        let dead = try card(
            "sciotte", ["connected": true, "needs_reauth": true, "recommended_backend": "mirror", "seats_left": 3])
        let row = try #require(SourceRow.reconnecting(slug: "strava", in: [dead]))
        #expect(row.action == .accountSignIn(.strava, notice: nil, offered: []))
    }
}

private struct CardList: Decodable {
    let providers: [ProviderCard]
}
