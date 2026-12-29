// ABOUTME: The coach's roster as the coach's page « Athlètes » lists it: each athlete, their training and why to look at them.
// ABOUTME: Mirrors the parts of RosterResponse in dravr-platform `crates/pierre-server/src/routes/coach_roster.rs` this app reads.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// Whether an athlete's training is listed to the coach, and why not when it is not.
public struct RosterStatus: RawRepresentable, Hashable, Decodable, Sendable {
    /// The status as the server spells it.
    public let rawValue: String

    /// Creates a status from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Their training is shared with the coach.
    public static let shared = Self(rawValue: "shared")
    /// They share, but no training source is connected.
    public static let noSource = Self(rawValue: "no_source")
    /// They revoked the coach's read in every group the coach holds them in.
    public static let noCoachConsent = Self(rawValue: "no_coach_consent")
    /// They have not agreed to Dravr's Terms, so nothing of theirs is read for the coach.
    public static let termsPending = Self(rawValue: "terms_pending")

    /// Whether the coach may work on the athlete: only one who shares, with or without a source
    /// connected. The server's coaching gates refuse the others (`coach_sharing_revoked`,
    /// `athlete_owes_terms`), and a status this app does not know yet is refused the same way.
    public var sharesWithCoach: Bool {
        self == .shared || self == .noSource
    }
}

/// A group of the coach's an athlete belongs to.
public struct RosterGroup: Decodable, Equatable, Identifiable, Sendable {
    /// The group's id.
    public let id: String
    /// The group's name.
    public let name: String
}

/// One athlete on the roster.
public struct RosterAthlete: Decodable, Equatable, Identifiable, Sendable {
    /// The athlete's user id.
    public let userID: String
    /// Their display name.
    public let name: String
    /// The coach's groups they belong to, in the server's order.
    public let groups: [RosterGroup]
    /// Whether their training is listed.
    public let status: RosterStatus
    /// Their training; only for ``RosterStatus/shared``.
    public let training: RosterTraining?
    /// Today's place in their live plan; `nil` with none, or for an athlete who does not share.
    public let plan: RosterPlan?
    /// The reasons to look at them, those the coach handled included.
    public internal(set) var attention: [AttentionReason]

    /// The reasons that still wait on the coach, most pressing first.
    public var openReasons: [AttentionReason] {
        attention.filter { $0.dismissedAt == nil }.sorted { $0.rank < $1.rank }
    }

    /// The athlete's user id.
    public var id: String {
        userID
    }

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case name
        case groups
        case status
        case training
        case plan
        case attention
    }
}

/// One page of the roster (`GET /api/coach/roster`).
public struct RosterPage: Decodable, Equatable, Sendable {
    /// The athletes of this page, in roster order.
    public let athletes: [RosterAthlete]
    /// The offset of the next page; `nil` on the last one.
    public let nextOffset: Int?

    enum CodingKeys: String, CodingKey {
        case athletes
        case nextOffset = "next_offset"
    }
}

/// The roster read so far: the athletes of every page, and where the next page starts.
public struct Roster: Equatable, Sendable {
    /// The athletes, in roster order.
    public let athletes: [RosterAthlete]
    /// The offset of the page after them; `nil` once the last one is read.
    public let nextOffset: Int?

    /// The roster with `reasonID` of `athleteUserID` marked handled at `date`, or waiting again when `nil`.
    func marking(_ reasonID: String, of athleteUserID: String, handledAt date: Date?) -> Self {
        let marked = athletes.map { athlete in
            guard athlete.userID == athleteUserID else {
                return athlete
            }
            var changed = athlete
            changed.attention = athlete.attention.map { reason in
                guard reason.id == reasonID else {
                    return reason
                }
                var reason = reason
                reason.dismissedAt = date
                return reason
            }
            return changed
        }
        return Self(athletes: marked, nextOffset: nextOffset)
    }

    /// The roster after `page`, read at the offset this one ended on. An athlete listed twice
    /// (the roster moved between two reads) is kept once, where it was first listed.
    func appending(_ page: RosterPage) -> Self {
        let held = Set(athletes.map(\.id))
        return Self(
            athletes: athletes + page.athletes.filter { !held.contains($0.id) }, nextOffset: page.nextOffset)
    }
}

extension Roster {
    /// The roster made of its first page.
    init(_ page: RosterPage) {
        self.init(athletes: page.athletes, nextOffset: page.nextOffset)
    }
}
