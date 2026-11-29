// ABOUTME: Tests the account's zone the calendar answer names: decoding it, the start of a day in it, a start time in it.
// ABOUTME: The zone is the server's; these tests check only that the client reads and applies it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Foundation
import Testing

private func day(_ text: String) throws -> CivilDate {
    try #require(CivilDate(text))
}

private func zone(_ identifier: String) throws -> TimeZone {
    try #require(TimeZone(identifier: identifier))
}

private func instant(_ text: String) throws -> Date {
    try Date(text, strategy: .iso8601)
}

/// The captured week's calendar answer with its `time_zone` set to `identifier`.
private func calendar(zone identifier: String) throws -> CalendarResponse {
    let body = try Fixture.replacing(
        key: "time_zone", in: try Fixture.capture("planathlete.calendar-this-week"), with: identifier)
    return try Fixture.decode(CalendarResponse.self, from: body)
}

@Suite("Account zone")
struct PlanZoneTests {
    @Test("the captured answer names the zone the seeded account computes its days in")
    func capturedZone() throws {
        let answer = try Fixture.decode(
            CalendarResponse.self, from: try Fixture.capture("planathlete.calendar-this-week"))
        #expect(answer.timeZone == (try zone("UTC")))
    }

    @Test("a zone stored on the account is the snapshot's zone")
    func storedZone() throws {
        let snapshot = PlanSnapshot(season: nil, calendar: try calendar(zone: "America/Toronto"))
        #expect(snapshot.timeZone.identifier == "America/Toronto")
    }

    @Test("a zone name this device does not know reads as UTC, as the server reads an unknown one")
    func unknownZone() throws {
        let answer = try calendar(zone: "Mars/Olympus_Mons")
        #expect(answer.timeZone == .gmt)
    }

    @Test(
        "a day starts at midnight in the zone, whatever its offset or its daylight-saving state",
        arguments: [
            ("2026-11-29", "America/Toronto", "2026-11-29T05:00:00Z"),
            ("2026-07-01", "America/Toronto", "2026-07-01T04:00:00Z"),
            ("2026-03-08", "America/Toronto", "2026-03-08T05:00:00Z"),
            ("2026-03-09", "America/Toronto", "2026-03-09T04:00:00Z"),
            ("2026-11-29", "UTC", "2026-11-29T00:00:00Z"),
            ("2026-11-29", "Asia/Kolkata", "2026-11-28T18:30:00Z"),
            ("2026-11-29", "Pacific/Kiritimati", "2026-11-28T10:00:00Z"),
            ("2026-11-29", "Pacific/Pago_Pago", "2026-11-29T11:00:00Z"),
        ])
    func startOfDay(date: String, identifier: String, expected: String) throws {
        #expect(try day(date).start(in: try zone(identifier)) == (try instant(expected)))
    }

    @Test("a workout's start time reads in the account's zone, not the device's")
    func startTimeInZone() throws {
        let ride = try Fixture.decode(
            HomeActivity.self,
            from: """
                {"id": "1", "provider": "strava", "name": "Morning ride", "sport_type": "ride",
                 "start_date": "2026-11-29T14:05:00Z", "duration_seconds": 3600, "distance_meters": null,
                 "elevation_gain_meters": null, "has_gps": true, "summary_polyline": null, "attribution": null}
                """)
        let english = Locale(identifier: "en_US")
        #expect(PlanWords.startTime(ride, locale: english, timeZone: try zone("America/Toronto")) == "9:05\u{202F}AM")
        #expect(PlanWords.startTime(ride, locale: english, timeZone: try zone("Europe/Paris")) == "3:05\u{202F}PM")
    }
}
