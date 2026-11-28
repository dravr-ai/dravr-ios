// ABOUTME: Tests for CivilDate: the wire format, day arithmetic, weeks, and placing an instant in a zone.
// ABOUTME: Proves a day never moves with daylight saving and that an impossible date is refused.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Foundation
import Testing

@Suite("CivilDate")
struct CivilDateTests {
    private func date(_ text: String) throws -> CivilDate {
        try #require(CivilDate(text))
    }

    private func instant(_ text: String) throws -> Date {
        try Date(text, strategy: .iso8601)
    }

    @Test("reads and writes YYYY-MM-DD")
    func roundTrips() throws {
        let day = try date("2026-11-27")
        #expect(day.year == 2026)
        #expect(day.month == 11)
        #expect(day.day == 27)
        #expect(day.description == "2026-11-27")
        #expect(try date("0987-01-05").description == "0987-01-05")
    }

    @Test(
        "refuses text that is not a calendar day",
        arguments: [
            "", "2026-11-7", "2026-1-07", "26-11-27", "2026/11/27", "2026-11-27T00:00:00Z", "2026-02-30",
            "2026-13-01", "2026-00-10", "2026-04-31", "2025-02-29", "1900-02-29", "0000-01-01", "+026-11-27",
            "2026-11- 7", "２０２６-11-27", "sometime",
        ])
    func refuses(_ text: String) {
        #expect(CivilDate(text) == nil)
    }

    @Test("accepts the leap days that exist", arguments: ["2024-02-29", "2000-02-29", "2028-02-29"])
    func leapDays(_ text: String) {
        #expect(CivilDate(text) != nil)
    }

    @Test("refuses numbers that name no day")
    func refusesComponents() {
        #expect(CivilDate(year: 2026, month: 2, day: 29) == nil)
        #expect(CivilDate(year: 10_000, month: 1, day: 1) == nil)
        #expect(CivilDate(year: 2026, month: 6, day: 0) == nil)
        #expect(CivilDate(year: 2026, month: 12, day: 31)?.description == "2026-12-31")
    }

    @Test(
        "adds days across months, years and leap days",
        arguments: [
            ("2026-11-27", 1, "2026-11-28"),
            ("2026-11-30", 1, "2026-12-01"),
            ("2026-12-31", 1, "2027-01-01"),
            ("2027-01-01", -1, "2026-12-31"),
            ("2028-02-28", 1, "2028-02-29"),
            ("2028-02-28", 2, "2028-03-01"),
            ("2026-02-28", 1, "2026-03-01"),
            ("2026-11-27", 0, "2026-11-27"),
            ("2026-11-27", 365, "2027-11-27"),
            ("2026-11-27", -10_000, "1999-07-12"),
            ("1970-01-01", -1, "1969-12-31"),
        ])
    func adds(_ start: String, _ days: Int, _ expected: String) throws {
        #expect(try date(start).adding(days: days).description == expected)
    }

    @Test("a day stays one day across a daylight-saving change")
    func daylightSaving() throws {
        // Toronto leaves daylight time on 2026-11-01 (a 25-hour day) and enters it on 2027-03-14.
        #expect(try date("2026-10-31").adding(days: 2) == date("2026-11-02"))
        #expect(try date("2027-03-13").adding(days: 2) == date("2027-03-15"))
        #expect(try date("2026-10-31").days(until: date("2026-11-02")) == 2)
    }

    @Test("counts the days between two dates")
    func counts() throws {
        #expect(try date("2026-11-23").days(until: date("2026-11-29")) == 6)
        #expect(try date("2026-11-29").days(until: date("2026-11-23")) == -6)
        #expect(try date("2026-01-01").days(until: date("2027-01-01")) == 365)
        #expect(try date("2028-01-01").days(until: date("2029-01-01")) == 366)
    }

    @Test("every day number maps back to the day it came from, over four centuries")
    func exhaustive() throws {
        var day = try date("1899-12-31")
        var previous = day
        for _ in 0..<146_500 {
            day = day.adding(days: 1)
            #expect(previous.days(until: day) == 1)
            #expect(previous < day)
            #expect(CivilDate(day.description) == day)
            previous = day
        }
        #expect(day.description == "2301-02-07")
    }

    @Test(
        "finds the Monday of a week",
        arguments: [
            ("2026-11-23", "2026-11-23"),
            ("2026-11-27", "2026-11-23"),
            ("2026-11-29", "2026-11-23"),
            ("2026-11-30", "2026-11-30"),
            ("2027-01-01", "2026-12-28"),
            ("1970-01-01", "1969-12-29"),
            ("1969-12-28", "1969-12-22"),
        ])
    func monday(_ day: String, _ expected: String) throws {
        #expect(try date(day).mondayOfWeek.description == expected)
    }

    @Test("stops at the first and last day it represents")
    func saturates() {
        #expect(CivilDate.latest.adding(days: 1) == CivilDate.latest)
        #expect(CivilDate.earliest.adding(days: -1) == CivilDate.earliest)
        #expect(CivilDate.earliest.adding(days: Int.min) == CivilDate.earliest)
        #expect(CivilDate.latest.adding(days: Int.max) == CivilDate.latest)
        #expect(CivilDate.earliest.description == "0001-01-01")
        #expect(CivilDate.latest.description == "9999-12-31")
        #expect(CivilDate(Date.distantFuture.addingTimeInterval(1e15), in: .gmt) == CivilDate.latest)
        #expect(CivilDate(Date(timeIntervalSince1970: -.infinity), in: .gmt) == CivilDate.earliest)
        #expect(CivilDate(Date(timeIntervalSince1970: .nan), in: .gmt) == CivilDate.earliest)
    }

    @Test("orders by day")
    func orders() throws {
        let days = try ["2027-01-01", "2026-11-27", "2026-12-01", "2026-11-03"].map(date)
        #expect(days.sorted().map(\.description) == ["2026-11-03", "2026-11-27", "2026-12-01", "2027-01-01"])
    }

    @Test("places an instant on the day it falls on in a zone")
    func zones() throws {
        let toronto = try #require(TimeZone(identifier: "America/Toronto"))
        let kolkata = try #require(TimeZone(identifier: "Asia/Kolkata"))
        // 02:59 UTC is the evening before in Toronto, in standard time and in daylight time.
        #expect(CivilDate(try instant("2026-11-28T02:59:03Z"), in: toronto) == (try date("2026-11-27")))
        #expect(CivilDate(try instant("2026-07-15T02:59:03Z"), in: toronto) == (try date("2026-07-14")))
        #expect(CivilDate(try instant("2026-11-28T02:59:03Z"), in: .gmt) == (try date("2026-11-28")))
        // 19:00 UTC is already the next day in Kolkata (UTC+5:30).
        #expect(CivilDate(try instant("2026-11-27T19:00:00Z"), in: kolkata) == (try date("2026-11-28")))
        // The last second of a Toronto day, and the first of the next.
        #expect(CivilDate(try instant("2026-11-28T04:59:59Z"), in: toronto) == (try date("2026-11-27")))
        #expect(CivilDate(try instant("2026-11-28T05:00:00Z"), in: toronto) == (try date("2026-11-28")))
        // Before 1970 the count is negative and still rounds toward the earlier day.
        #expect(CivilDate(try instant("1969-12-31T23:59:59Z"), in: .gmt) == (try date("1969-12-31")))
    }

    /// Instants whose day depends on the offset in force at that instant, not today's.
    ///
    /// Each one is 04:30 UTC, which is 00:30 in daylight time and 23:30 the evening before in
    /// standard time. Whatever season the suite runs in, reading every one of them with the offset
    /// in force when the test runs puts at least one on the wrong day.
    @Test(
        "places an instant with the zone's offset at that instant, not today's",
        arguments: [
            ("2026-07-15T04:30:00Z", "2026-07-15"),  // EDT
            ("2026-11-28T04:30:00Z", "2026-11-27"),  // EST
            ("2026-03-08T04:30:00Z", "2026-03-07"),  // EST, the night before daylight time starts
            ("2026-03-09T04:30:00Z", "2026-03-09"),  // EDT, the night after it started
            ("2026-11-01T04:30:00Z", "2026-11-01"),  // EDT, the night before standard time returns
            ("2026-11-02T04:30:00Z", "2026-11-01"),  // EST, the night after it returned
        ])
    func offsetAtInstant(utc: String, expected: String) throws {
        let toronto = try #require(TimeZone(identifier: "America/Toronto"))
        #expect(CivilDate(try instant(utc), in: toronto) == (try date(expected)))
    }

    @Test("decodes from and encodes to a JSON string")
    func codes() throws {
        struct Box: Codable, Equatable {
            let day: CivilDate
        }
        let box = try JSONDecoder().decode(Box.self, from: Data(#"{"day":"2026-11-27"}"#.utf8))
        #expect(box.day == (try date("2026-11-27")))
        #expect(String(bytes: try JSONEncoder().encode(box), encoding: .utf8) == #"{"day":"2026-11-27"}"#)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(Box.self, from: Data(#"{"day":"2026-02-30"}"#.utf8))
        }
    }
}

@Suite("PlanClock")
struct PlanClockTests {
    @Test("today is where the instant falls in the clock's zone")
    func today() throws {
        let toronto = try #require(TimeZone(identifier: "America/Toronto"))
        let lateSunday = try Date("2026-11-30T04:30:00Z", strategy: .iso8601)
        #expect(FixedClock(instant: lateSunday, zone: toronto).today().description == "2026-11-29")
        #expect(FixedClock(instant: lateSunday, zone: .gmt).today().description == "2026-11-30")
    }

    @Test("the system clock reads the device's present day")
    func system() {
        let clock = SystemPlanClock()
        let before = CivilDate(Date.now, in: TimeZone.autoupdatingCurrent)
        let today = clock.today()
        let after = CivilDate(Date.now, in: TimeZone.autoupdatingCurrent)
        #expect(before <= today && today <= after)
        #expect(abs(clock.now().timeIntervalSinceNow) < 5)
    }
}
