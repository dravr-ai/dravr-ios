// ABOUTME: The coach's morning brief routine: whether it posts, at which whole hour, what it leaves out, its last run.
// ABOUTME: Mirrors `BriefResponse` and `BriefChange` in dravr-platform `crates/pierre-server/src/routes/coach_brief.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// Whether a routine posts at its hour.
public struct RoutineState: RawRepresentable, Hashable, Codable, Sendable {
    /// The state as the server spells it.
    public let rawValue: String

    /// Creates a state from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// It posts.
    public static let active = Self(rawValue: "active")
    /// It is paused.
    public static let paused = Self(rawValue: "paused")
}

/// How a routine's run ended.
public struct RoutineOutcome: RawRepresentable, Hashable, Codable, Sendable {
    /// The outcome as the server spells it.
    public let rawValue: String

    /// Creates an outcome from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// It sent its post.
    public static let posted = Self(rawValue: "posted")
    /// Its reply was withheld by the verifier.
    public static let withheld = Self(rawValue: "withheld")
    /// There was nothing to say, so nothing was sent.
    public static let empty = Self(rawValue: "empty")
    /// A gate held it: quiet hours, a conversation under way, the daily cap.
    public static let held = Self(rawValue: "held")
    /// It did not run: a stale wake, or its window had passed.
    public static let skipped = Self(rawValue: "skipped")
}

/// The brief's most recent run.
public struct CoachBriefRun: Decodable, Equatable, Sendable {
    /// When it ran.
    public let ranAt: Date
    /// How it ended.
    public let outcome: RoutineOutcome
    /// How many athletes it named.
    public let items: Int
    /// How many it left out because they do not share with the coach.
    public let notSharing: Int
    /// How many it left out because their data could not be read.
    public let unreadable: Int
    /// How many it did not check for missed sessions because a calendar could not be read.
    public let missedUnreadable: Int
    /// How many it did not check for missed sessions because they switched the check off.
    public let missedOff: Int

    enum CodingKeys: String, CodingKey {
        case ranAt = "ran_at"
        case outcome
        case items
        case notSharing = "not_sharing"
        case unreadable
        case missedUnreadable = "missed_unreadable"
        case missedOff = "missed_off"
    }
}

/// The coach's morning brief (`GET` and `PUT /api/coach/brief`). 403 for someone who coaches
/// no one.
public struct CoachBrief: Decodable, Equatable, Sendable {
    /// Whether it posts.
    public let state: RoutineState
    /// The coach-local hour it posts at. A whole hour, 5 to 23.
    public let hour: Int
    /// The attention reasons it does not check, as the server names them.
    public let reasonsOff: [String]
    /// The athletes, by user id, it leaves out.
    public let muted: [String]
    /// Its last run; `nil` until it has run once.
    public let lastRun: CoachBriefRun?
    /// When it runs next; `nil` while paused or not scheduled.
    public let nextRun: Date?

    enum CodingKeys: String, CodingKey {
        case state
        case hour
        case reasonsOff = "reasons_off"
        case muted
        case lastRun = "last_run"
        case nextRun = "next_run"
    }
}

/// A change to the brief. A field left `nil` keeps its setting; a list replaces the stored one
/// in full.
public struct CoachBriefChange: Encodable, Equatable, Sendable {
    /// Pause (`true`) or resume (`false`).
    public var paused: Bool?
    /// The coach-local hour to post at: a whole hour, 5 to 23. The server refuses any other.
    public var hour: Int?
    /// The attention reasons not to check.
    public var reasonsOff: [String]?
    /// The athletes, by user id, to leave out.
    public var muted: [String]?

    /// Creates a change that keeps everything it does not name.
    public init(paused: Bool? = nil, hour: Int? = nil, reasonsOff: [String]? = nil, muted: [String]? = nil) {
        self.paused = paused
        self.hour = hour
        self.reasonsOff = reasonsOff
        self.muted = muted
    }

    enum CodingKeys: String, CodingKey {
        case paused
        case hour
        case reasonsOff = "reasons_off"
        case muted
    }
}
