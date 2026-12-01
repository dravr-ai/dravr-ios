// ABOUTME: The bodies of the two athlete plan reads: GET /api/me/training-plan and GET /api/me/calendar.
// ABOUTME: Mirrors `TrainingPlanResponse`, `CalendarResponse` and `HomeActivity` in dravr-platform's athlete_home routes.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The body of `GET /api/me/training-plan`.
public struct TrainingPlanResponse: Decodable, Equatable, Sendable {
    /// The athlete's active season, or `nil` when they have none. A store the server could not
    /// read is an error, never `nil`.
    public let plan: PlanCard?
    /// The athlete's civil day the plan is projected on.
    public let today: CivilDate

    private enum CodingKeys: String, CodingKey {
        case plan
        case today
    }

    /// Decodes the answer. The server writes `"plan": null` for an athlete with no season, so a
    /// body without the key is broken and throws, rather than reading as no plan.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        plan = try container.decode(PlanCard?.self, forKey: .plan)
        today = try container.decode(CivilDate.self, forKey: .today)
    }
}

/// The body of `GET /api/me/calendar`: the athlete's days between two dates.
///
/// The server answers it from its activity cache and the plan store alone. It never calls a
/// provider and never starts a refresh, so it is safe to read from a widget timeline.
public struct CalendarResponse: Decodable, Equatable, Sendable {
    /// The athlete's civil today.
    public let today: CivilDate
    /// The zone ``today`` and every workout's day are computed in: the one stored on the account,
    /// UTC when it holds none or one the server does not know (`time_zone`). A name this device's
    /// zone database does not know reads as UTC too.
    public let timeZone: TimeZone
    /// The first day read, as asked (`from`).
    public let first: CivilDate
    /// The last day read, as asked (`to`).
    public let last: CivilDate
    /// The first day whose workouts the server still holds in full. A day before it is unknown,
    /// never a day without training.
    public let historyStart: CivilDate
    /// The workouts recorded on the days read, oldest first.
    public let activities: [CalendarActivity]
    /// The plan's weeks overlapping the days read, past weeks included, in calendar order. `nil`
    /// when the athlete has no active plan; empty when the plan says nothing about these days.
    public let planWeeks: [PlanWeek]?
    /// What Garmin-sourced data contributed to ``activities``, for a view that sums them. `nil`
    /// when none carries such data.
    public let garminContribution: GarminContribution?

    enum CodingKeys: String, CodingKey {
        case today
        case timeZone = "time_zone"
        case first = "from"
        case last = "to"
        case historyStart = "history_start"
        case activities
        case planWeeks = "plan_weeks"
        case garminContribution = "garmin_contribution"
    }

    /// Decodes the answer, reading `time_zone` as a zone.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        today = try container.decode(CivilDate.self, forKey: .today)
        timeZone = TimeZone(identifier: try container.decode(String.self, forKey: .timeZone)) ?? .gmt
        first = try container.decode(CivilDate.self, forKey: .first)
        last = try container.decode(CivilDate.self, forKey: .last)
        historyStart = try container.decode(CivilDate.self, forKey: .historyStart)
        activities = try container.decode([CalendarActivity].self, forKey: .activities)
        planWeeks = try container.decodeIfPresent([PlanWeek].self, forKey: .planWeeks)
        garminContribution = try container.decodeIfPresent(GarminContribution.self, forKey: .garminContribution)
    }
}

/// One recorded workout, on the athlete's day it belongs to.
public struct CalendarActivity: Decodable, Equatable, Sendable {
    /// The athlete's civil date of the workout's start.
    public let date: CivilDate
    /// The workout.
    public let activity: HomeActivity
}

/// What a surface needs to word a recorded workout: its name, when it started and how long it took.
public protocol RecordedWorkout: Sendable {
    /// The workout's name.
    var name: String { get }
    /// When it started.
    var startDate: Date { get }
    /// The elapsed time, in seconds.
    var durationSeconds: Int { get }
}

/// One recorded workout as the athlete's Home lists it.
public struct HomeActivity: RecordedWorkout, Decodable, Equatable, Sendable, Identifiable {
    /// The pair that names a workout: a provider's id is unique only within that provider.
    public struct Identity: Hashable, Sendable {
        /// The provider's slug.
        public let provider: String
        /// The provider's id for the workout.
        public let id: String
    }

    /// The provider's id for the workout; unique only together with ``provider``.
    public let providerActivityID: String
    /// The provider the athlete knows the workout from, by its user-facing slug.
    public let provider: String
    /// The workout's name, as the athlete or their device wrote it.
    public let name: String
    /// The sport, as the server's activity cache spells it.
    public let sportType: String
    /// When the workout started.
    public let startDate: Date
    /// The elapsed time, in seconds.
    public let durationSeconds: Int
    /// The distance in metres, when recorded.
    public let distanceMeters: Double?
    /// The elevation gained in metres, when recorded.
    public let elevationGainMeters: Double?
    /// `false` only when the server knows the workout has no GPS track to ask for.
    public let hasGPS: Bool
    /// The route overview as a Google encoded polyline at precision 5, with the neighbourhoods
    /// of its two ends removed.
    public let summaryPolyline: String?
    /// The attribution the workout must be shown with, beside its title ("Garmin Forerunner 965").
    public let attribution: String?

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
        case distanceMeters = "distance_meters"
        case elevationGainMeters = "elevation_gain_meters"
        case hasGPS = "has_gps"
        case summaryPolyline = "summary_polyline"
        case attribution
    }
}
