// ABOUTME: The plan card as the server projects it: the season, its phases and the weeks worth showing.
// ABOUTME: Mirrors `PlanCard` in dravr-platform `crates/pierre-services/src/plan_card.rs`; absent keys are optionals.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// A date the plan stores as text.
///
/// The server validates a race date and a week's Monday when a plan is saved, but it sends a
/// phase's `start` and the season's bounds exactly as stored, and tolerates one that is not a
/// calendar day. So the text is kept as it arrived and ``civil`` says whether it names a day: a
/// card with one odd date still decodes, and that date simply matches no day.
public struct PlanDate: Hashable, Sendable {
    /// The date as the server sent it.
    public let text: String
    /// The day it names, or `nil` when the text is not a `YYYY-MM-DD` calendar date.
    public let civil: CivilDate?

    /// Reads a date from its wire text.
    public init(_ text: String) {
        self.text = text
        self.civil = CivilDate(text)
    }
}

extension PlanDate: Decodable {
    /// Decodes the string, whatever it holds.
    public init(from decoder: any Decoder) throws {
        self.init(try decoder.singleValueContainer().decode(String.self))
    }
}

/// The athlete's one active season, projected on their today.
///
/// `GET /api/me/training-plan` answers it as `plan`. It holds the whole season outline and only
/// the weeks worth acting on: the current week and the next. Any other span of days is read
/// with the calendar (``CalendarResponse``).
public struct PlanCard: Equatable, Sendable {
    /// The race the season is aimed at.
    public let goalRace: GoalRace
    /// The other races still ahead of today. Omitted on the wire when there are none.
    public let races: [GoalRace]
    /// The first day of the season, when the outline states one.
    public let seasonStart: PlanDate?
    /// The day after the last day of the season, when the outline states one.
    public let seasonEnd: PlanDate?
    /// The flavour the season runs on.
    public let flavour: PlanFlavour?
    /// The season's phases in order.
    public let phases: [PlanPhase]
    /// The index in ``phases`` of the one covering today, when one does. The server omits the
    /// key when none does, a season saved without a phase list included.
    public let currentPhaseIndex: Int?
    /// The weeks worth showing today, in calendar order.
    public let weeks: [PlanWeek]
    /// How many future weeks the plan holds beyond ``weeks``.
    public let weeksDeferred: Int

    /// The phase covering today, when one does.
    public var currentPhase: PlanPhase? {
        guard let currentPhaseIndex, phases.indices.contains(currentPhaseIndex) else {
            return nil
        }
        return phases[currentPhaseIndex]
    }

    enum CodingKeys: String, CodingKey {
        case goalRace = "goal_race"
        case races
        case seasonStart = "season_start"
        case seasonEnd = "season_end"
        case flavour
        case phases
        case currentPhaseIndex = "current_phase_index"
        case weeks
        case weeksDeferred = "weeks_deferred"
    }
}

extension PlanCard: Decodable {
    /// Decodes the card, reading an omitted `races` as none.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        goalRace = try container.decode(GoalRace.self, forKey: .goalRace)
        races = try container.omittedWhenEmpty([GoalRace].self, forKey: .races)
        seasonStart = try container.decodeIfPresent(PlanDate.self, forKey: .seasonStart)
        seasonEnd = try container.decodeIfPresent(PlanDate.self, forKey: .seasonEnd)
        flavour = try container.decodeIfPresent(PlanFlavour.self, forKey: .flavour)
        phases = try container.decode([PlanPhase].self, forKey: .phases)
        currentPhaseIndex = try container.decodeIfPresent(Int.self, forKey: .currentPhaseIndex)
        weeks = try container.decode([PlanWeek].self, forKey: .weeks)
        weeksDeferred = try container.decode(Int.self, forKey: .weeksDeferred)
    }
}

/// A race in the plan's calendar.
public struct GoalRace: Decodable, Equatable, Sendable {
    /// The race as the athlete calls it.
    public let name: String
    /// The race day.
    public let date: PlanDate
    /// The discipline, in free words ("gravel", "trail run").
    public let discipline: String
    /// Its priority in the athlete's calendar.
    public let priority: RacePriority
}

/// The flavour a season runs on.
public struct PlanFlavour: Decodable, Equatable, Sendable {
    /// The catalogue id.
    public let id: String
    /// The label in the athlete's locale, or the id when the catalogue has no words for it.
    public let label: String
    /// Who chose it.
    public let selectedBy: FlavourSelection

    enum CodingKeys: String, CodingKey {
        case id
        case label
        case selectedBy = "selected_by"
    }
}

/// One phase on the season timeline.
public struct PlanPhase: Decodable, Equatable, Sendable {
    /// The phase kind.
    public let kind: PlanPhaseKind
    /// The first day.
    public let start: PlanDate
    /// The day after the last day. Omitted when ``start`` is not a calendar day.
    public let end: PlanDate?
    /// The length in weeks.
    public let weeks: Int
    /// What the phase is for.
    public let purpose: String
    /// The agent's intent for it.
    public let intent: String
    /// The weekly hours the phase targets, when stated.
    public let targetHours: Double?
    /// The hard sessions a week the phase allows, when stated.
    public let hardSessionsMax: Int?
    /// Whether the phase covers today.
    public let current: Bool

    enum CodingKeys: String, CodingKey {
        case kind
        case start
        case end
        case weeks
        case purpose
        case intent
        case targetHours = "target_hours"
        case hardSessionsMax = "hard_sessions_max"
        case current
    }
}

/// One week of the plan.
public struct PlanWeek: Decodable, Equatable, Sendable {
    /// The week's Monday.
    public let weekStart: PlanDate
    /// The week's focus, in the words of whoever wrote the week.
    public let focus: String
    /// The index of the week's phase in the season's phases, when the week names it.
    public let phaseIndex: Int?
    /// Whether today falls in this week.
    public let current: Bool
    /// The week's entries in order. Two sessions on one date are two entries with that date. A
    /// date with no entry is one the week says nothing about, not a rest day: a plan may list
    /// its training days only.
    public let days: [PlanDay]

    enum CodingKeys: String, CodingKey {
        case weekStart = "week_start"
        case focus
        case phaseIndex = "phase_index"
        case current
        case days
    }
}

extension KeyedDecodingContainer {
    /// Reads a list the server leaves out when it is empty (`skip_serializing_if = "Vec::is_empty"`).
    func omittedWhenEmpty<Element: Decodable>(_ type: [Element].Type, forKey key: Key) throws -> [Element] {
        try decodeIfPresent(type, forKey: key) ?? []
    }

    /// Reads a flag the server leaves out when it is false (`skip_serializing_if = "Not::not"`).
    func omittedWhenFalse(forKey key: Key) throws -> Bool {
        try decodeIfPresent(Bool.self, forKey: key) ?? false
    }
}
