// ABOUTME: A coach's read of one athlete's plan: the live plan, the coach's draft over it and the dates the draft changes.
// ABOUTME: Mirrors SubjectPlanResponse and the publish answer in dravr-platform `crates/pierre-server/src/routes/chat/dto.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation

/// The athlete a coach's plan, or a plan card in the coach's thread, is about.
public struct PlanSubject: Decodable, Equatable, Sendable {
    /// The athlete's user id.
    public let userID: String
    /// The athlete's roster name.
    public let displayName: String

    /// Creates a subject.
    public init(userID: String, displayName: String) {
        self.userID = userID
        self.displayName = displayName
    }

    private enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case displayName = "display_name"
    }
}

/// One week the coach drafted that the athlete's own plan changed after the draft began.
public struct DraftConflict: Decodable, Equatable, Sendable {
    /// The week's Monday.
    public let weekStart: CivilDate

    /// Creates a conflict.
    public init(weekStart: CivilDate) {
        self.weekStart = weekStart
    }

    private enum CodingKeys: String, CodingKey {
        case weekStart = "week_start"
    }
}

/// Where the coach's open draft stands: what publishing it would collide with.
public struct DraftState: Decodable, Equatable, Sendable {
    /// The weeks both the draft and the athlete's plan changed.
    public let conflicts: [DraftConflict]
    /// Whether the athlete's season was re-laid after the draft began.
    public let seasonRelaid: Bool

    /// Creates a state.
    public init(conflicts: [DraftConflict], seasonRelaid: Bool) {
        self.conflicts = conflicts
        self.seasonRelaid = seasonRelaid
    }

    private enum CodingKeys: String, CodingKey {
        case conflicts
        case seasonRelaid = "season_relaid"
    }
}

/// The body of `GET /api/chat/conversations/{id}/subject-plan`, and of every draft write.
///
/// Both plans are the card `GET /api/me/training-plan` answers, projected on the athlete's
/// today. Which dates the draft changes is the server's one rule (`proposed_dates`); the app
/// never compares the two plans to find them.
public struct SubjectPlan: Decodable, Equatable, Sendable {
    /// Whose plan it is.
    public let athlete: PlanSubject
    /// The athlete's live plan, or `nil` when they have none.
    public let live: PlanCard?
    /// The coach's draft over it, or `nil` when the coach holds none.
    public let draft: PlanCard?
    /// Where the draft stands; `nil` with no draft.
    public let draftState: DraftState?
    /// The dates whose sessions the draft changes over the live plan, ascending; empty with no
    /// draft.
    public let proposedDates: [CivilDate]

    /// Creates a read.
    public init(
        athlete: PlanSubject, live: PlanCard?, draft: PlanCard?, draftState: DraftState?,
        proposedDates: [CivilDate]
    ) {
        self.athlete = athlete
        self.live = live
        self.draft = draft
        self.draftState = draftState
        self.proposedDates = proposedDates
    }

    private enum CodingKeys: String, CodingKey {
        case athlete
        case live
        case draft
        case draftState = "draft_state"
        case proposedDates = "proposed_dates"
    }

    /// What the draft changes, one entry per proposed date: the sessions the draft holds there
    /// and those the live plan holds. Empty with no open draft.
    public var changes: [DraftChange] {
        guard draftState != nil, let draft else {
            return []
        }
        return proposedDates.map { date in
            DraftChange(
                date: date, proposed: Self.sessions(on: date, in: draft),
                planned: live.map { Self.sessions(on: date, in: $0) } ?? [])
        }
    }

    /// The titles of the entries `plan` holds on `date`, in their order, as the server's digest
    /// names a date's sessions.
    private static func sessions(on date: CivilDate, in plan: PlanCard) -> [String] {
        plan.weeks.flatMap(\.days).filter { $0.date.civil == date }.map {
            $0.workout.trimmingCharacters(in: .whitespaces)
        }
    }
}

/// One date the coach's draft changes.
public struct DraftChange: Equatable, Identifiable, Sendable {
    /// The athlete's date.
    public let date: CivilDate
    /// The titles of the sessions the draft holds that day; empty when it holds none.
    public let proposed: [String]
    /// The titles of the sessions the live plan holds that day; empty when it holds none.
    public let planned: [String]

    /// The date: a draft changes each date once.
    public var id: CivilDate {
        date
    }
}

/// What a publish did to the athlete's calendar.
public enum CalendarPush: Equatable, Sendable {
    /// The plan went onto the athlete's calendar; `complete` is false when some days were left
    /// alone or refused.
    case pushed(complete: Bool)
    /// Nothing was written there; `reason` is the refusing gate's code, such as `no_calendar`.
    case notPushed(reason: String)
}

extension CalendarPush: Decodable {
    private enum CodingKeys: String, CodingKey {
        case status
        case report
        case reason
    }

    private enum ReportKeys: String, CodingKey {
        case skipped
        case failed
    }

    private static let pushedStatus = "pushed"

    /// Decodes the outcome its `status` names; any other status is one nothing was written for.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard try container.decode(String.self, forKey: .status) == Self.pushedStatus else {
            self = .notPushed(reason: try container.decode(String.self, forKey: .reason))
            return
        }
        let report = try container.nestedContainer(keyedBy: ReportKeys.self, forKey: .report)
        let skipped = try report.decode([JSONValue].self, forKey: .skipped)
        let failed = try report.decode([JSONValue].self, forKey: .failed)
        self = .pushed(complete: skipped.isEmpty && failed.isEmpty)
    }
}

/// The body of `POST …/subject-plan/publish` answered 200: the draft is the athlete's live plan.
public struct PublishedDraft: Decodable, Equatable, Sendable {
    /// What the publish did to the athlete's calendar.
    public let calendarPush: CalendarPush

    /// Creates an answer.
    public init(calendarPush: CalendarPush) {
        self.calendarPush = calendarPush
    }

    private enum CodingKeys: String, CodingKey {
        case calendarPush = "calendar_push"
    }
}
