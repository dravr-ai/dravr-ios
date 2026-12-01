// ABOUTME: Bodies of GET /api/me/today, written field for field from the server's `TodayResponse` serializer.
// ABOUTME: No capture of the route exists yet; the wire-contract suite compares the app's scripted body with the live one.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrPlan
import Foundation

/// Today bodies as `crates/pierre-server/src/routes/athlete_home/today.rs` writes them: keys, nulls
/// and the order of the timeline's kinds. The account is in Toronto and its day is Sunday
/// 2026-11-29, so 13:42Z is 08:42 on its clock.
enum TodayFixture {
    /// A threshold session: warm-up, three sets of eight minutes on and four off, cool-down. 61 min.
    static let session = """
        {"position": 0, "title": "Threshold run", "sport": "run", "duration_seconds": 3660,
         "intensity": "Z4", "target_zones": ["Z2", "Threshold", "Z1"], "steps": [
           {"label": "Warm-up", "duration_seconds": 900, "target_zone": "Z2", "repeat": 1},
           {"label": "Interval", "duration_seconds": 480, "target_zone": "Threshold", "repeat": 3, "repeat_group": 1},
           {"label": "Recovery", "duration_seconds": 240, "target_zone": "Z1", "repeat": 3, "repeat_group": 1},
           {"label": "Cool-down", "duration_seconds": 600, "target_zone": "Z1", "repeat": 1}],
         "placements": [{"provider": "garmin", "provider_name": "Garmin Connect", "since": "2026-11-29T13:42:00+00:00"}]}
        """

    /// The day's timeline: the check-in, the coach's publish, the session, then the recorded ride.
    static let timeline = """
        [{"kind": "check_in", "at": "2026-11-29T13:00:00+00:00", "cadence": "daily", "local_hour": 8},
         {"kind": "plan_published", "at": "2026-11-29T13:41:00+00:00", "coach": "Marc"},
         {"kind": "session", "position": 0},
         {"kind": "activity", "at": "2026-11-29T12:05:00+00:00", "activity": {"id": "ride-1", "provider": "strava",
           "name": "Morning ride", "sport_type": "ride", "start_date": "2026-11-29T12:05:00+00:00",
           "duration_seconds": 3600}}]
        """

    /// A sync with a refresh that failed after a good one.
    static let failedSync = """
        {"as_of": "2026-11-29T10:00:00+00:00", "failure": {"provider": "garmin", "provider_name": "Garmin Connect",
          "failed_at": "2026-11-29T13:30:00+00:00", "last_synced_at": "2026-11-28T22:15:00+00:00"}}
        """

    /// A sync that is current.
    static let currentSync = #"{"as_of": "2026-11-29T13:30:00+00:00", "failure": null}"#

    /// A body for `plan` on `shows`, with every part a test changes.
    static func body(
        revision: String = "rev-1", shows: String = "today", date: String = "2026-11-29", today: String = "2026-11-29",
        zone: String = "America/Toronto", hasPlan: Bool = true, restDay: Bool = false, sessions: [String] = [session],
        timeline: String = timeline, sync: String = currentSync
    ) -> String {
        """
        {"revision": "\(revision)", "time_zone": "\(zone)", "today": "\(today)",
         "day": {"date": "\(date)", "shows": "\(shows)"}, "has_plan": \(hasPlan), "rest_day": \(restDay),
         "sessions": [\(sessions.joined(separator: ","))], "timeline": \(timeline), "sync": \(sync)}
        """
    }

    /// The decoded body.
    static func response(_ json: String = body()) throws -> TodayResponse {
        try Fixture.decode(TodayResponse.self, from: json)
    }
}
