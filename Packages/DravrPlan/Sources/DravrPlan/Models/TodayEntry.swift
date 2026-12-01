// ABOUTME: One entry of the day's timeline on GET /api/me/today: a check-in, a coach's publish, a session or a workout.
// ABOUTME: An entry kind this build does not know decodes as unrecognised, so a server that adds one never breaks Today.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// One entry of the day's timeline, in the order the server lives the day in: the check-in the
/// athlete's cadence asks, what a coach published that changed the day, the planned sessions,
/// then what the athlete recorded by start time.
public enum TodayEntry: Decodable, Equatable, Sendable {
    /// The check-in the athlete's cadence asks on this weekday. The server does not say whether it
    /// was answered, so the entry says only that it was asked.
    case checkIn(when: Date?)
    /// A coach published a draft that changed the day.
    case planPublished(when: Date, coach: String?)
    /// A planned session, at its place in the day; it has no time of its own.
    case session(position: Int)
    /// A workout the athlete recorded on the day.
    case activity(TodayActivity)
    /// An entry of a kind this build does not know.
    case unrecognised(kind: String)

    private enum CodingKeys: String, CodingKey {
        case kind
        case when = "at"
        case coach
        case position
        case activity
    }

    /// Decodes the entry by its `kind`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(String.self, forKey: .kind)
        switch kind {
        case Kind.checkIn:
            self = .checkIn(when: try container.decodeIfPresent(Date.self, forKey: .when))
        case Kind.planPublished:
            self = .planPublished(
                when: try container.decode(Date.self, forKey: .when),
                coach: try container.decodeIfPresent(String.self, forKey: .coach))
        case Kind.session:
            self = .session(position: try container.decode(Int.self, forKey: .position))
        case Kind.activity:
            self = .activity(try container.decode(TodayActivity.self, forKey: .activity))
        default:
            self = .unrecognised(kind: kind)
        }
    }

    private enum Kind {
        static let checkIn = "check_in"
        static let planPublished = "plan_published"
        static let session = "session"
        static let activity = "activity"
    }
}

/// One recorded workout on the timeline.
public struct TodayActivity: RecordedWorkout, Decodable, Equatable, Sendable, Identifiable {
    /// The pair that names a workout: a provider's id is unique only within that provider.
    public struct Identity: Hashable, Sendable {
        /// The provider's slug.
        public let provider: String
        /// The provider's id for the workout.
        public let id: String
    }

    /// The provider's id for the workout; unique only together with ``provider``.
    public let providerActivityID: String
    /// The provider the athlete knows the workout from.
    public let provider: String
    /// The workout's name.
    public let name: String
    /// The sport, as the server's activity cache spells it.
    public let sportType: String
    /// When it started.
    public let startDate: Date
    /// The elapsed time, in seconds.
    public let durationSeconds: Int

    /// The workout's identity in a list.
    public var id: Identity {
        Identity(provider: provider, id: providerActivityID)
    }

    enum CodingKeys: String, CodingKey {
        case providerActivityID = "id"
        case provider
        case name
        case sportType = "sport_type"
        case startDate = "start_date"
        case durationSeconds = "duration_seconds"
    }
}
