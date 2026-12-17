// ABOUTME: The scripted servers' GET /api/me/today: a day body in the server's own shape, held by an entity tag.
// ABOUTME: A request that sends the tag it was last given is answered 304, as the server answers an unchanged day.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// How the scripted servers answer `GET /api/me/today`, whose body the wire-contract suite compares
/// with the live server's (`LiveTests/WireContractTests.swift`). Bodies are built field for field
/// from `crates/pierre-server/src/routes/athlete_home/today.rs`: the keys, the nulls, and the order
/// of the timeline's kinds.
enum ScriptedToday {
    /// The path the app reads.
    static let path = "/api/me/today"

    /// The session a scripted day holds when the test does not choose one: a threshold session of
    /// 61 minutes, a warm-up, three sets of eight minutes on and four off, a cool-down.
    static func thresholdSession(placed since: String?) -> [String: Any] {
        [
            "position": 0, "title": "Threshold run", "sport": "run", "duration_seconds": 3660,
            "intensity": "Z4", "target_zones": ["Z2", "Threshold", "Z1"],
            "steps": [
                ["label": "Warm-up", "duration_seconds": 900, "target_zone": "Z2", "repeat": 1],
                [
                    "label": "Interval", "duration_seconds": 480, "target_zone": "Threshold", "repeat": 3,
                    "repeat_group": 1,
                ],
                [
                    "label": "Recovery", "duration_seconds": 240, "target_zone": "Z1", "repeat": 3,
                    "repeat_group": 1,
                ],
                ["label": "Cool-down", "duration_seconds": 600, "target_zone": "Z1", "repeat": 1],
            ],
            "placements": since.map { [["provider": "garmin", "provider_name": "Garmin Connect", "since": $0]] }
                ?? [],
        ]
    }

    /// The ride recorded on a day, as the timeline holds it.
    static func ride(startingAt start: String) -> [String: Any] {
        [
            "kind": "activity", "at": start,
            "activity": [
                "id": "4815162342", "provider": "strava", "name": "Morning ride", "sport_type": "ride",
                "start_date": start, "duration_seconds": 3600,
            ],
        ]
    }

    /// A sync that is current as of `instant`, or one that failed after a good sync at `instant`.
    static func sync(failed: Bool, asOf instant: String) -> [String: Any] {
        guard failed else {
            return ["as_of": instant, "failure": NSNull()]
        }
        return [
            "as_of": instant,
            "failure": [
                "provider": "garmin", "provider_name": "Garmin Connect", "failed_at": instant,
                "last_synced_at": instant,
            ],
        ]
    }

    /// The day the strip and the sheet read: Sunday in Toronto, 08:42 being 13:42Z. With a plan, the
    /// check-in, the coach's publish, the session on Garmin and the ride; without one, the check-in
    /// and the ride, and nothing the plan could say.
    static func sunday(hasPlan: Bool) -> [String: Any] {
        let ride = Self.ride(startingAt: "2026-11-29T14:05:00+00:00")
        let checkIn: [String: Any] = [
            "kind": "check_in", "at": "2026-11-29T13:00:00+00:00", "cadence": "daily", "local_hour": 8,
        ]
        let published: [String: Any] = [
            "kind": "plan_published", "at": "2026-11-29T13:41:00+00:00", "coach": "Marc",
        ]
        let session: [String: Any] = ["kind": "session", "position": 0]
        return [
            "time_zone": "America/Toronto", "today": "2026-11-29",
            "day": ["date": "2026-11-29", "shows": "today"], "has_plan": hasPlan, "rest_day": false,
            "sessions": hasPlan ? [thresholdSession(placed: "2026-11-29T13:42:00+00:00")] : [],
            "timeline": hasPlan ? [checkIn, published, session, ride] : [checkIn, ride],
            "sync": sync(failed: false, asOf: "2026-11-29T13:30:00+00:00"),
        ]
    }

    /// `body` with its revision, answered as the server answers: the tagged body, or `304` when the
    /// request holds the tag of this very body.
    static func answer(_ body: [String: Any], to request: ServedRequest) -> ServedResponse {
        var tagged = body
        tagged["revision"] = ""
        let revision = String(Recorded.encode(tagged).hashValue, radix: 16)
        tagged["revision"] = revision
        let etag = "\"\(revision)\""
        if request.headers["if-none-match"] == etag {
            return .notModified(etag: etag)
        }
        return .tagged(Recorded.encode(tagged), etag: etag)
    }
}
