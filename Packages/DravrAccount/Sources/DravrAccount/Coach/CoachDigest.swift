// ABOUTME: The coach's morning digest as the server words it: the day's check-ins and each proposal waiting on the coach.
// ABOUTME: Mirrors DigestView and DecisionResponse in dravr-platform `crates/pierre-server/src/services/coach_digest.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// An athlete as the digest names them.
public struct DigestAthlete: Decodable, Equatable, Identifiable, Sendable {
    /// The athlete's user id.
    public let athleteUserID: String
    /// Their roster name.
    public let name: String

    /// The athlete's user id.
    public var id: String {
        athleteUserID
    }

    /// Creates an athlete reference.
    public init(athleteUserID: String, name: String) {
        self.athleteUserID = athleteUserID
        self.name = name
    }

    enum CodingKeys: String, CodingKey {
        case athleteUserID = "athlete_user_id"
        case name
    }
}

/// An athlete who reported pain, illness or a pause, which the server told the coach at once: what they
/// reported, in the coach's words, and when the coach was told.
public struct AlertedAthlete: Decodable, Equatable, Identifiable, Sendable {
    /// The athlete's user id.
    public let athleteUserID: String
    /// Their roster name.
    public let name: String
    /// Their answer in the coach's words, « Douleur forte · plan en pause ».
    public let report: String
    /// When the coach was told.
    public let alertedAt: Date

    /// The athlete's user id.
    public var id: String {
        athleteUserID
    }

    /// Creates an alerted athlete.
    public init(athleteUserID: String, name: String, report: String, alertedAt: Date) {
        self.athleteUserID = athleteUserID
        self.name = name
        self.report = report
        self.alertedAt = alertedAt
    }

    enum CodingKeys: String, CodingKey {
        case athleteUserID = "athlete_user_id"
        case name
        case report
        case alertedAt = "alerted_at"
    }
}

/// The day's check-ins across the athletes who share with the coach.
public struct CheckInTally: Decodable, Equatable, Sendable {
    /// How many athletes share their training with the coach.
    public let sharing: Int
    /// How many of them answered today's check-in.
    public let answered: Int
    /// How many answered that the plan works for them.
    public let planOK: Int
    /// Who has not answered yet, in roster order.
    public let waiting: [DigestAthlete]
    /// Who reported pain, illness or a pause: the server told the coach at once.
    public let alerted: [AlertedAthlete]

    enum CodingKeys: String, CodingKey {
        case sharing
        case answered
        case planOK = "plan_ok"
        case waiting
        case alerted
    }
}

/// One date of a proposal: what the athlete's live plan holds and what the draft holds instead,
/// each already in the coach's words.
public struct ProposedDate: Decodable, Equatable, Sendable {
    /// The athlete's civil date, `YYYY-MM-DD`.
    public let date: String
    /// Whether it is the athlete's today.
    public let isToday: Bool
    /// The sessions the live plan holds, in words.
    public let planned: String
    /// The sessions the draft proposes, in words.
    public let proposed: String

    enum CodingKeys: String, CodingKey {
        case date
        case isToday = "today"
        case planned
        case proposed
    }
}

/// One athlete's proposal as the coach decides it.
public struct DigestDecision: Decodable, Equatable, Identifiable, Sendable {
    /// The athlete's user id.
    public let athleteUserID: String
    /// Their roster name.
    public let name: String
    /// Each proposed date, ascending.
    public let dates: [ProposedDate]
    /// The answer in the coach's words and last night as a source measured it; `nil` with neither.
    public let evidence: String?
    /// « Valider 3 × 8 »: the server's label for publishing the proposal.
    public let validateLabel: String
    /// « Garder 4 × 8 »: the server's label for keeping the coach's plan.
    public let keepLabel: String
    /// When the coach's plan stays on its own, when one of the dates is the athlete's today.
    public let decideBy: Date?

    /// The athlete's user id.
    public var id: String {
        athleteUserID
    }

    enum CodingKeys: String, CodingKey {
        case athleteUserID = "athlete_user_id"
        case name
        case dates
        case evidence
        case validateLabel = "validate_label"
        case keepLabel = "keep_label"
        case decideBy = "decide_by"
    }
}

/// The digest as it stands now (`GET /api/coach/brief/digest`).
public struct CoachDigest: Decodable, Equatable, Sendable {
    /// The day's check-ins.
    public let checkIns: CheckInTally
    /// The proposals that wait on the coach, one per athlete.
    public let decisions: [DigestDecision]

    /// The earliest moment a proposal for an athlete's today stops waiting on the coach, when any
    /// does: the time the "before" heading and the default note name.
    public var earliestDecideBy: Date? {
        decisions.compactMap(\.decideBy).min()
    }

    /// Whether something waits on the coach: an athlete who reported pain, illness or a pause, or
    /// a proposal to decide. A check-in not answered yet waits on the athlete, not on the coach.
    public var waitsOnCoach: Bool {
        !checkIns.alerted.isEmpty || !decisions.isEmpty
    }

    enum CodingKeys: String, CodingKey {
        case checkIns = "check_ins"
        case decisions
    }
}

/// The coach's call on one athlete's proposal.
public enum DigestCall: String, Codable, Equatable, Sendable {
    /// « Valider »: the proposal becomes the athlete's plan.
    case validate
    /// « Garder »: the coach's plan stays on every proposed date.
    case keep
}

/// What a decision did (`POST /api/coach/brief/decisions`): the call as it landed, and the
/// digest as it stands after it.
public struct DigestDecisionOutcome: Decodable, Equatable, Sendable {
    /// The call as the server recorded it.
    public let decision: DigestCall
    /// The digest after the call.
    public let digest: CoachDigest
}

/// The body of `POST /api/coach/brief/decisions`.
struct DigestDecisionRequest: Encodable, Sendable {
    let athleteUserID: String
    let decision: DigestCall
    /// The version of the proposal decided, as a lock-screen push named it; absent from a call
    /// made in the app, which decides the proposal waiting.
    let proposal: String?

    enum CodingKeys: String, CodingKey {
        case athleteUserID = "athlete_user_id"
        case decision
        case proposal
    }
}
