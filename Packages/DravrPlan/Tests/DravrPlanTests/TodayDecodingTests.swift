// ABOUTME: Tests that GET /api/me/today decodes: the day shown, sessions with placements, the timeline, the sync state.
// ABOUTME: Also the three plan states a person must never confuse, and a server that adds a kind this build does not know.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Foundation
import Testing

@Suite("Today decoding")
struct TodayDecodingTests {
    @Test("reads the day, the session with its steps and placement, the timeline and the sync")
    func decodes() throws {
        let response = try TodayFixture.response()

        #expect(response.revision == "rev-1")
        #expect(response.timeZone.identifier == "America/Toronto")
        #expect(response.today.description == "2026-11-29")
        #expect(response.day.date.description == "2026-11-29")
        #expect(response.day.shows == .today)
        #expect(!response.showsTomorrow)
        let session = try #require(response.sessions.first)
        #expect(session.title == "Threshold run")
        #expect(session.durationSeconds == 3660)
        #expect(session.targetZones == ["Z2", "Threshold", "Z1"])
        #expect(session.steps.count == 4)
        #expect(session.steps[1].repeatCount == 3)
        let placement = try #require(session.placements.first)
        #expect(placement.providerName == "Garmin Connect")
        #expect(placement.since == (try Date("2026-11-29T13:42:00Z", strategy: .iso8601)))
        #expect(response.timeline.count == 4)
        #expect(response.sync.failure == nil)
        #expect(response.sync.asOf != nil)
    }

    @Test("an evening answer shows tomorrow while today stays the athlete's civil today")
    func tomorrow() throws {
        let response = try TodayFixture.response(
            TodayFixture.body(shows: "tomorrow", date: "2026-11-30", today: "2026-11-29"))
        #expect(response.showsTomorrow)
        #expect(response.today.description == "2026-11-29")
        #expect(response.day.date.description == "2026-11-30")
    }

    @Test("the timeline keeps the order the server lives the day in")
    func timelineOrder() throws {
        let entries = try TodayFixture.response().timeline
        guard case .checkIn(let when) = entries[0], case .planPublished(_, let coach) = entries[1],
            case .session(let position) = entries[2], case .activity(let activity) = entries[3]
        else {
            Issue.record("the timeline is not check-in, publish, session, activity: \(entries)")
            return
        }
        #expect(when != nil)
        #expect(coach == "Marc")
        #expect(position == 0)
        #expect(activity.name == "Morning ride")
        #expect(activity.durationSeconds == 3600)
        #expect(activity.id.provider == "strava")
        #expect(activity.id.id == "ride-1")
    }

    @Test("a check-in with no instant and a publish whose coach is gone decode as such")
    func nulls() throws {
        let timeline = """
            [{"kind": "check_in", "at": null, "cadence": "weekly", "local_hour": 8},
             {"kind": "plan_published", "at": "2026-11-29T13:41:00+00:00", "coach": null}]
            """
        let entries = try TodayFixture.response(TodayFixture.body(timeline: timeline)).timeline
        #expect(
            entries == [
                .checkIn(when: nil),
                .planPublished(when: try Date("2026-11-29T13:41:00Z", strategy: .iso8601), coach: nil),
            ])
    }

    @Test("an entry kind this build does not know still decodes, and a day this build does not know of too")
    func unknownKinds() throws {
        let timeline = #"[{"kind": "debrief", "at": "2026-11-29T20:00:00+00:00"}, {"kind": "session", "position": 0}]"#
        let response = try TodayFixture.response(TodayFixture.body(shows: "next_week", timeline: timeline))
        #expect(response.timeline.first == .unrecognised(kind: "debrief"))
        #expect(response.day.shows == TodayShows(rawValue: "next_week"))
        #expect(!response.showsTomorrow)
    }

    @Test("a failed refresh carries its provider and when that provider last synced")
    func failure() throws {
        let response = try TodayFixture.response(TodayFixture.body(sync: TodayFixture.failedSync))
        let failure = try #require(response.sync.failure)
        #expect(failure.providerName == "Garmin Connect")
        #expect(failure.lastSyncedAt != nil)
        let never =
            #"{"as_of": null, "failure": {"provider": "garmin", "provider_name": "Garmin Connect", "failed_at": "2026-11-29T13:30:00+00:00", "last_synced_at": null}}"#
        let unsynced = try TodayFixture.response(TodayFixture.body(sync: never))
        #expect(unsynced.sync.asOf == nil)
        #expect(unsynced.sync.failure?.lastSyncedAt == nil)
    }

    @Test("a zone this device does not know reads as UTC, as the server reads an unknown one")
    func unknownZone() throws {
        #expect(try TodayFixture.response(TodayFixture.body(zone: "Mars/Olympus_Mons")).timeZone == .gmt)
    }

    @Test("no plan, a gap, rest and sessions are four different answers")
    func plans() throws {
        #expect(try TodayFixture.response(TodayFixture.body(hasPlan: false, sessions: [])).plan == .noPlan)
        #expect(try TodayFixture.response(TodayFixture.body(sessions: [])).plan == .nothingPlanned)
        #expect(try TodayFixture.response(TodayFixture.body(restDay: true, sessions: [])).plan == .rest)
        let sessions = try TodayFixture.response().sessions
        #expect(try TodayFixture.response().plan == .sessions(sessions))
    }

    @Test("a body without its sync is broken and throws, never a day with a sync nobody reported")
    func missingKey() {
        let broken = #"{"revision": "r", "time_zone": "UTC", "today": "2026-11-29"}"#
        #expect(throws: DecodingError.self) { try TodayFixture.response(broken) }
    }
}
