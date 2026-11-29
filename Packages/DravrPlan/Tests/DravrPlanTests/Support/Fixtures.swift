// ABOUTME: Response bodies of the two plan reads: recorded from a live server, read from the Captures folder.
// ABOUTME: A test that needs a key no capture holds adds it to a captured body, and says so.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation

/// Bodies as the server sends them.
///
/// `Captures/` holds response bodies recorded on 2026-11-28 from a local dravr-platform server
/// with its seeded demo accounts, pretty-printed and otherwise unchanged:
///
/// | File | Request | Account |
/// |---|---|---|
/// | `training-plan.json` | `GET /api/me/training-plan?locale=en` | no active plan |
/// | `athlete.training-plan.json` | the same | a coached athlete whose season has phases and no week |
/// | `planathlete.training-plan.json` | the same | the athlete the `coach-plan-thread` seeder lays one week for |
/// | `calendar.json` | `GET /api/me/calendar?from=2026-11-23&to=2026-12-06&locale=en` | no active plan |
/// | `athlete.calendar.json` | the same | the coached athlete with phases and no week |
/// | `planathlete.calendar-this-week.json` | `GET /api/me/calendar?from=2026-11-23&to=2026-11-29&locale=en` | the athlete with one week |
/// | `planathlete.calendar-next-week.json` | `GET /api/me/calendar?from=2026-11-30&to=2026-12-06&locale=en` | the same athlete |
/// | `error-404-conversation.json` | `GET /api/chat/conversations/{unknown}` | the API's error envelope |
/// | `athlete.user.json` | `user` of the athlete's `/oauth/token` answer | the signed-in user |
///
/// The four calendar bodies carry one key the server added after they were recorded:
/// `"time_zone": "UTC"`, what dravr-platform main a2308f83a answered on 2026-11-29 for the same
/// seeded accounts and spans, none of which stores a zone. Everything else in those answers was
/// unchanged but `today` and `history_start`, a day later.
///
/// The captured week holds three run sessions and nothing else: the seeder wrote no rest entry,
/// no structure, no fuelling and no evidence. A test of a key the capture lacks decodes an entry
/// it writes to the server's `DayCard`; ``capturedWeek(adding:)`` puts such entries in the
/// captured week, so a test of what a date holds still reads the server's week around them.
enum Fixture {
    /// A capture's body, exactly as recorded.
    static func capture(_ name: String) throws -> String {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Captures") else {
            throw CaptureMissing(name: name)
        }
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The captured plan week (Monday 2026-11-23, `planathlete.calendar-this-week`), with `entries`
    /// added to its days and the days ordered by date, then position, as the server orders them.
    static func capturedWeek(adding entries: [String] = []) throws -> String {
        let calendar = try object(try capture("planathlete.calendar-this-week"))
        guard let weeks = calendar["plan_weeks"] as? [[String: Any]], var week = weeks.first,
            let days = week["days"] as? [[String: Any]]
        else {
            throw CaptureMissing(name: "planathlete.calendar-this-week plan_weeks[0]")
        }
        let added = try entries.map { try object($0) }
        week["days"] = (days + added).sorted { left, right in
            let (leftDate, rightDate) = (left["date"] as? String ?? "", right["date"] as? String ?? "")
            return leftDate == rightDate
                ? (left["position"] as? Int ?? 0) < (right["position"] as? Int ?? 0) : leftDate < rightDate
        }
        return try text(week)
    }

    /// The captured week's calendar answer with `planathlete`'s empty `activities` replaced by
    /// the coached athlete's six captured workouts of the same days (`athlete.calendar`): a day
    /// with a planned session and a recorded workout side by side.
    static func capturedWeekWithWorkouts() throws -> String {
        var calendar = try object(try capture("planathlete.calendar-this-week"))
        calendar["activities"] = try object(try capture("athlete.calendar"))["activities"]
        return try text(calendar)
    }

    /// The athlete's today in every capture.
    static let capturedToday = "2026-11-28"

    /// The account's zone in every calendar capture.
    static let capturedTimeZone = "UTC"

    /// `body` with its `today` replaced, as the server answers on another day.
    static func replacingToday(in body: String, with today: String) throws -> String {
        try replacing(key: "today", in: body, with: today)
    }

    /// `body` with every string value of `key` replaced, however the body is spaced.
    static func replacing(key: String, in body: String, with value: String) throws -> String {
        body.replacing(try Regex(#""\#(key)"\s*:\s*"[^"]*""#), with: #""\#(key)": "\#(value)""#)
    }

    /// Decodes `json` the way an API response is decoded.
    static func decode<Value: Decodable>(_ type: Value.Type, from json: String) throws -> Value {
        try WireCoding.makeDecoder().decode(type, from: Data(json.utf8))
    }

    private static func object(_ json: String) throws -> [String: Any] {
        guard let value = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else {
            throw CaptureMissing(name: "a JSON object")
        }
        return value
    }

    private static func text(_ value: [String: Any]) throws -> String {
        guard
            let text = String(
                bytes: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]), encoding: .utf8)
        else {
            throw CaptureMissing(name: "a UTF-8 body")
        }
        return text
    }
}

/// A capture the test bundle does not hold.
struct CaptureMissing: Error {
    let name: String
}
