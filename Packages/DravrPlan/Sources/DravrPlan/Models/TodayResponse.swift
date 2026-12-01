// ABOUTME: The body of GET /api/me/today: the day shown, its sessions with their placements, its timeline and the sync state.
// ABOUTME: Mirrors `TodayResponse` in dravr-platform `crates/pierre-server/src/routes/athlete_home/today.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The body of `GET /api/me/today`: the one read behind the Today strip, the Today sheet and the
/// widgets.
///
/// Which day it shows is the server's call, made on the athlete's own clock: their civil today,
/// or tomorrow from the evening on. A client never computes it, so this app and a widget refreshed
/// at 19:00 in Toronto agree whatever either device's clock says.
public struct TodayResponse: Decodable, Equatable, Sendable {
    /// A hash of the answer: two equal revisions are two equal answers.
    public let revision: String
    /// The zone the day is computed in, the account's own; a name this device's zone database does
    /// not know reads as UTC, as the server reads an unknown one.
    public let timeZone: TimeZone
    /// The athlete's civil today, whichever day is shown.
    public let today: CivilDate
    /// The day shown.
    public let day: TodayDay
    /// Whether the athlete has an active plan.
    public let hasPlan: Bool
    /// Whether the plan says rest on the day shown, and nothing else.
    public let isRestDay: Bool
    /// The plan's sessions on the day shown, in the plan's order.
    public let sessions: [TodaySession]
    /// What the day holds, in the order it is lived.
    public let timeline: [TodayEntry]
    /// Whether the athlete's data is current.
    public let sync: TodaySync

    enum CodingKeys: String, CodingKey {
        case revision
        case timeZone = "time_zone"
        case today
        case day
        case hasPlan = "has_plan"
        case isRestDay = "rest_day"
        case sessions
        case timeline
        case sync
    }

    /// Decodes the answer, reading `time_zone` as a zone.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        revision = try container.decode(String.self, forKey: .revision)
        timeZone = TimeZone(identifier: try container.decode(String.self, forKey: .timeZone)) ?? .gmt
        today = try container.decode(CivilDate.self, forKey: .today)
        day = try container.decode(TodayDay.self, forKey: .day)
        hasPlan = try container.decode(Bool.self, forKey: .hasPlan)
        isRestDay = try container.decode(Bool.self, forKey: .isRestDay)
        sessions = try container.decode([TodaySession].self, forKey: .sessions)
        timeline = try container.decode([TodayEntry].self, forKey: .timeline)
        sync = try container.decode(TodaySync.self, forKey: .sync)
    }
}

/// The day Today shows and why it is that one.
public struct TodayDay: Decodable, Equatable, Sendable {
    /// The civil date shown.
    public let date: CivilDate
    /// Whether that date is today or, in the evening, tomorrow.
    public let shows: TodayShows
}

/// Which of two days Today shows. Open-ended: a value this build does not know still decodes.
public struct TodayShows: RawRepresentable, Hashable, Codable, Sendable {
    /// The value as the server spells it.
    public let rawValue: String

    /// Creates a value from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The athlete's civil today.
    public static let today = Self(rawValue: "today")
    /// Tomorrow: it is the evening on the athlete's clock.
    public static let tomorrow = Self(rawValue: "tomorrow")
}

/// One planned session of the day shown.
public struct TodaySession: Decodable, Equatable, Sendable, Identifiable {
    /// The session's position among the entries on its date, as the plan card counts it.
    public let position: Int
    /// The session in the plan's words.
    public let title: String
    /// The sport, as a free plan word.
    public let sport: String
    /// How long it asks, in seconds: its steps' total, or the plan's stated minutes when it has no
    /// timed steps; `nil` when the plan states neither.
    public let durationSeconds: Int?
    /// The intensity as the plan wrote it; empty when it wrote none.
    public let intensity: String
    /// The zones the steps target, each once, in the order they first appear.
    public let targetZones: [String]
    /// The session's steps, when the plan states them.
    public let steps: [PlanStep]
    /// Every calendar the session is live on, oldest write first.
    public let placements: [TodayPlacement]

    /// The session's identity among the day's: its position.
    public var id: Int {
        position
    }

    enum CodingKeys: String, CodingKey {
        case position
        case title
        case sport
        case durationSeconds = "duration_seconds"
        case intensity
        case targetZones = "target_zones"
        case steps
        case placements
    }
}

/// One calendar that holds a session, and since when.
public struct TodayPlacement: Decodable, Equatable, Sendable {
    /// The provider, by its user-facing slug.
    public let provider: String
    /// The provider's name as the athlete reads it ("Garmin Connect").
    public let providerName: String
    /// When the version of the session now on that calendar was written there.
    public let since: Date

    enum CodingKeys: String, CodingKey {
        case provider
        case providerName = "provider_name"
        case since
    }
}

/// What a client needs to say whether the athlete's data is current.
public struct TodaySync: Decodable, Equatable, Sendable {
    /// When a provider fetch last succeeded, across every provider; `nil` when none ever has.
    public let asOf: Date?
    /// The newest refresh that failed while no good sync of the same provider has come since.
    public let failure: TodaySyncFailure?

    enum CodingKeys: String, CodingKey {
        case asOf = "as_of"
        case failure
    }
}

/// A provider refresh that failed.
public struct TodaySyncFailure: Decodable, Equatable, Sendable {
    /// The provider, by its user-facing slug.
    public let provider: String
    /// The provider's name as the athlete reads it.
    public let providerName: String
    /// When the refresh failed.
    public let failedAt: Date
    /// When that provider last synced well; `nil` when it never has.
    public let lastSyncedAt: Date?

    enum CodingKeys: String, CodingKey {
        case provider
        case providerName = "provider_name"
        case failedAt = "failed_at"
        case lastSyncedAt = "last_synced_at"
    }
}
