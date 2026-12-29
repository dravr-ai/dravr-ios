// ABOUTME: What a roster row says of an athlete who shares: their form, their last session and today's place in their plan.
// ABOUTME: Mirrors RosterReading and RosterPlan in dravr-platform; the server reads the form's band, the app only names it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// Form on the athlete's own scale, and the day it was read.
public struct RosterForm: Decodable, Equatable, Sendable {
    /// The band as the server spells it (`deep_fatigue`, `heavy_block`, `productive`, `balanced`, …).
    public let band: String
    /// The athlete's civil day the band was read for, `YYYY-MM-DD`.
    public let asOf: String

    /// Creates a reading of form.
    public init(band: String, asOf: String) {
        self.band = band
        self.asOf = asOf
    }

    enum CodingKeys: String, CodingKey {
        case band
        case asOf = "as_of"
    }
}

/// The training of an athlete who shares it.
public struct RosterTraining: Decodable, Equatable, Sendable {
    /// Their form; `nil` when it could not be computed.
    public let form: RosterForm?
    /// Days since their last session; `nil` with none in the period read.
    public let daysSinceLastActivity: Int?
    /// Whether the data came from a cache that could not be refreshed: quiet days then prove nothing.
    public let isStale: Bool

    /// Creates a reading of an athlete's training.
    public init(form: RosterForm?, daysSinceLastActivity: Int?, isStale: Bool) {
        self.form = form
        self.daysSinceLastActivity = daysSinceLastActivity
        self.isStale = isStale
    }

    enum CodingKeys: String, CodingKey {
        case form
        case daysSinceLastActivity = "days_since_last_activity"
        case isStale = "stale"
    }
}

/// A race on an athlete's plan.
public struct RosterRace: Decodable, Equatable, Sendable {
    /// The race's name.
    public let name: String
    /// The race day, `YYYY-MM-DD`.
    public let date: String
}

/// Today's place in an athlete's plan.
public struct RosterPlan: Decodable, Equatable, Sendable {
    /// The phase today falls in, as the server spells it; `nil` between phases.
    public let phase: String?
    /// The week of the season today falls in, from 1; `nil` outside it.
    public let week: Int?
    /// How many weeks the season spans.
    public let weeksTotal: Int
    /// The race the season is built for; `nil` while it has none.
    public let goalRace: RosterRace?

    /// Creates a place in a plan.
    public init(phase: String?, week: Int?, weeksTotal: Int, goalRace: RosterRace?) {
        self.phase = phase
        self.week = week
        self.weeksTotal = weeksTotal
        self.goalRace = goalRace
    }

    enum CodingKeys: String, CodingKey {
        case phase
        case week
        case weeksTotal = "weeks_total"
        case goalRace = "goal_race"
    }
}
