// ABOUTME: Tests that overlapping loads and writes publish the newest answer, whatever order the answers arrive in.
// ABOUTME: A held answer makes the request sent first answer last, the order a slow network produces.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Synchronization
import Testing

@testable import DravrAccount

@Suite("Overlapping loads")
@MainActor
struct OverlappingLoadTests {
    private static let cardsRoute = "GET /api/providers"
    private static let trainingPeaksDisconnect = "DELETE /api/oauth/providers/sciotte_trainingpeaks/disconnect"

    @Test("a refresh that answers after a disconnect's reload does not show the card connected again")
    func lateRefreshLoses() async throws {
        let gate = AnswerGate()
        let disconnected = Mutex(false)
        let before = try StubResponse.capture(200, .providers)
        let after = try StubResponse.capture(200, .providersAthlete)
        let answer: @Sendable (RecordedRequest) -> StubResponse = { request in
            switch request.route {
            case Self.cardsRoute:
                return disconnected.withLock { $0 } ? after : before
            case Self.trainingPeaksDisconnect:
                disconnected.withLock { $0 = true }
                return .status(204)
            default:
                return .status(404)
            }
        }
        // The second cards request is the refresh; its answer, taken before the disconnect, is held.
        let harness = try AccountHarness(
            transport: { HeldTransport(base: $0, gate: gate, route: Self.cardsRoute, heldArrival: 2) }, answer)
        let model = DataSourcesModel(session: harness.session)
        await model.load()
        let trainingPeaks = try #require(model.cards.value?.first { $0.provider == "sciotte_trainingpeaks" })
        #expect(trainingPeaks.connected)

        async let refresh: Void = model.load()
        try await eventually { await gate.isHolding }
        #expect(await model.disconnect(trainingPeaks))
        await gate.open()
        await refresh

        #expect(
            harness.server.routes == [
                Self.cardsRoute, Self.cardsRoute, Self.trainingPeaksDisconnect, Self.cardsRoute,
            ])
        let shown = try #require(model.cards.value?.first { $0.provider == "sciotte_trainingpeaks" })
        #expect(!shown.connected)
        #expect(!model.cards.isLoading)
    }

    @Test("a saved preference is merged into the preferences a reload brought in while it was written")
    func saveMergesIntoNewerLoad() async throws {
        let get = "GET /api/notifications/preferences"
        let put = "PUT /api/notifications/preferences"
        let gate = AnswerGate()
        let reloaded = Mutex(false)
        let untouched = try StubResponse.capture(200, .notificationPreferences)
        let trainingOff = try StubResponse.capture(200, .notificationPreferencesTrainingOff)
        let storedCoach = try StubResponse.capture(200, .preferenceCoach)
        let answer: @Sendable (RecordedRequest) -> StubResponse = { request in
            switch request.route {
            case get:
                return reloaded.withLock { done in
                    defer { done = true }
                    return done ? trainingOff : untouched
                }
            case put:
                return storedCoach
            default:
                return .status(404)
            }
        }
        // The PUT's answer is held until the reload, which reads training turned off elsewhere,
        // has been published.
        let harness = try AccountHarness(
            transport: { HeldTransport(base: $0, gate: gate, route: put, heldArrival: 1) }, answer)
        let model = NotificationPreferencesModel(session: harness.session)
        await model.load()
        var coach = try #require(model.preferences.value).preference(for: .coach)
        coach.quietHoursStart = "22:00"
        coach.quietHoursEnd = "07:00"
        coach.timezone = "America/Montreal"

        async let saved = model.save(coach)
        try await eventually { await gate.isHolding }
        await model.load()
        await gate.open()
        #expect(await saved)

        let preferences = try #require(model.preferences.value)
        #expect(!preferences.preference(for: .training).enabled)
        #expect(preferences.preference(for: .coach).quietHoursStart == "22:00")
        #expect(preferences.preference(for: .coach).timezone == "America/Montreal")
        #expect(harness.server.routes == [get, put, get])
    }

    @Test("an older load's failure neither shows nor ends the newer load in flight")
    func staleFailureIgnored() {
        var state = Loadable<Int>()
        let older = state.begin()
        let newer = state.begin()
        state.fail(.api(.transport(.timedOut)), for: older)
        #expect(state.isLoading)
        #expect(state.error == nil)
        state.succeed(2, for: newer)
        state.succeed(1, for: older)
        #expect(state.value == 2)
        #expect(!state.isLoading)
    }

    @Test("a cancelled reload puts back the failure shown before it started")
    func cancellationRestoresFailure() {
        var state = Loadable<Int>()
        let failure = AccountError.api(.transport(.timedOut))
        state.fail(failure, for: state.begin())
        let reload = state.begin()
        #expect(state.error == nil)
        state.fail(.api(.transport(.cancelled)), for: reload)
        #expect(state.error == failure)
        #expect(!state.isLoading)
    }

    @Test("a write's answer supersedes a load still in flight")
    func writeSupersedesLoad() {
        var state = Loadable<Int>()
        let load = state.begin()
        state.store(5)
        state.succeed(1, for: load)
        #expect(state.value == 5)
        #expect(!state.isLoading)
    }
}

/// Waits until `condition` holds, failing the test when it does not within two seconds.
func eventually(_ condition: () async -> Bool) async throws {
    let attempts = 400
    for _ in 0..<attempts {
        if await condition() {
            return
        }
        try await Task.sleep(for: .milliseconds(5))
    }
    throw WaitFailure.conditionNeverHeld
}

/// Why a test stopped waiting.
enum WaitFailure: Error {
    /// The awaited condition did not hold in time.
    case conditionNeverHeld
}
