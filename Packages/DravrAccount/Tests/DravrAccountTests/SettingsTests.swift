// ABOUTME: Tests notification preferences, the check-in cadence and the coach's brief against captured answers.
// ABOUTME: Writes are checked for the body the server reads: a whole preference row, a cadence, an hour.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

@Suite("Notification and routine settings")
@MainActor
struct SettingsTests {
    private static let preferencesGet = "GET /api/notifications/preferences"
    private static let preferencesPut = "PUT /api/notifications/preferences"

    @Test("an account that changed nothing reads the default for every category")
    func defaultPreferences() async throws {
        let harness = try AccountHarness(routes: [Self.preferencesGet: try .capture(200, .notificationPreferences)])
        let model = NotificationPreferencesModel(session: harness.session)
        await model.load()
        let preferences = try #require(model.preferences.value)
        #expect(preferences.overrides.isEmpty)
        for category in NotificationCategory.all {
            #expect(preferences.preference(for: category) == NotificationPreference(category: category))
        }
    }

    @Test("a preference is written as the whole row it holds, because the server upserts the row")
    func savesWholeRow() async throws {
        let harness = try AccountHarness(routes: [
            Self.preferencesGet: try .capture(200, .notificationPreferences),
            Self.preferencesPut: .status(500),
        ])
        let model = NotificationPreferencesModel(session: harness.session)
        await model.load()
        var coach = try #require(model.preferences.value).preference(for: .coach)
        coach.quietHoursStart = "22:00"
        coach.quietHoursEnd = "07:00"
        coach.timezone = "America/Toronto"
        #expect(await model.save(coach) == false)
        let request = try #require(harness.server.requests.last)
        #expect(request.route == Self.preferencesPut)
        let body = try #require(request.jsonBody)
        #expect(body["category"] as? String == "coach")
        #expect(body["enabled"] as? Bool == true)
        #expect(body["quiet_hours_start"] as? String == "22:00")
        #expect(body["quiet_hours_end"] as? String == "07:00")
        #expect(body["timezone"] as? String == "America/Toronto")
        #expect(model.saving.error?.apiError?.status == 500)
    }

    @Test("nothing is written before the preferences have loaded")
    func noBlindWrite() async throws {
        let harness = try AccountHarness(routes: [:])
        let model = NotificationPreferencesModel(session: harness.session)
        #expect(await model.save(NotificationPreference(category: .coach, enabled: false)) == false)
        #expect(harness.server.requests.isEmpty)
    }

    @Test("a cadence nobody chose reads as nil, at the server's hour")
    func checkIn() async throws {
        let harness = try AccountHarness(routes: [
            "GET /api/me/check-in": try .capture(200, .checkIn),
            "PUT /api/me/check-in": try .capture(200, .checkIn),
        ])
        let model = CheckInModel(session: harness.session)
        await model.load()
        let checkIn = try #require(model.checkIn.value)
        #expect(checkIn.cadence == nil)
        #expect(checkIn.localHour == 8)
        _ = await model.setCadence(.threePerWeek)
        let body = try #require(harness.server.requests.last?.jsonBody)
        #expect(body as NSDictionary == ["cadence": "three_per_week"] as NSDictionary)
    }

    @Test("the hour a running cadence goes out from is written beside its cadence")
    func checkInHour() async throws {
        let chosen = StubResponse(
            status: 200, body: Data(#"{"cadence":"daily","local_hour":8}"#.utf8))
        let moved = StubResponse(
            status: 200, body: Data(#"{"cadence":"daily","local_hour":7}"#.utf8))
        let harness = try AccountHarness(routes: ["GET /api/me/check-in": chosen, "PUT /api/me/check-in": moved])
        let model = CheckInModel(session: harness.session)
        await model.load()

        #expect(await model.setHour(7))

        let body = try #require(harness.server.requests.last?.jsonBody)
        #expect(body as NSDictionary == ["cadence": "daily", "local_hour": 7] as NSDictionary)
        #expect(model.checkIn.value?.localHour == 7)
        #expect(CheckInPreference.hours == 5...23)
    }

    @Test("a person who never chose a cadence has no hour to move, and nothing is written")
    func noHourWithoutCadence() async throws {
        let harness = try AccountHarness(routes: [
            "GET /api/me/check-in": try .capture(200, .checkIn),
            "PUT /api/me/check-in": try .capture(200, .checkIn),
        ])
        let model = CheckInModel(session: harness.session)
        await model.load()

        #expect(await model.setHour(7) == false)
        #expect(harness.server.requests.allSatisfy { $0.method == "GET" })
    }

    @Test("the coach's brief decodes its state, hour and last run")
    func coachBrief() async throws {
        let harness = try AccountHarness(routes: [
            "GET /api/coach/brief": try .capture(200, .coachBrief),
            "PUT /api/coach/brief": try .capture(200, .coachBrief),
        ])
        let model = CoachBriefModel(session: harness.session)
        await model.load()
        let brief = try #require(model.brief.value)
        #expect(brief.state == .active)
        #expect(brief.hour == 7)
        #expect(brief.reasonsOff.isEmpty)
        let run = try #require(brief.lastRun)
        #expect(run.outcome == .withheld)
        #expect(run.notSharing == 3)
        #expect(brief.nextRun == WireCoding.timestamp("2026-11-29T07:00:00Z"))
        #expect(await model.apply(CoachBriefChange(hour: 9)))
        let body = try #require(harness.server.requests.last?.jsonBody)
        #expect(body as NSDictionary == ["hour": 9] as NSDictionary)
    }
}
