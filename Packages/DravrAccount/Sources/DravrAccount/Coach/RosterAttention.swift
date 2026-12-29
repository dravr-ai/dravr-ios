// ABOUTME: Why an athlete deserves the coach's look today or this week, as the server ranks and evidences it on a roster row.
// ABOUTME: Mirrors AttentionReason in dravr-platform `crates/pierre-services/src/coach_attention.rs`; keys and values, never sentences.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// A value a reason or an evidence line puts in its sentence: a count, or text such as a date or a source's name.
public enum AttentionValue: Decodable, Equatable, Sendable {
    /// A number: days, mornings, sessions, a share of fitness.
    case number(Int)
    /// Text as the server wrote it: a `YYYY-MM-DD` date, an instant, a name, the athlete's own words.
    case text(String)

    /// Reads a JSON number or string. A fractional number is rounded: the server sends whole counts,
    /// some written with a decimal point.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let text = try? container.decode(String.self) {
            // Not text is not a failure: the value is then read as a number, whose error is the one thrown.
            self = .text(text)
        } else {
            self = .number(Int(try container.decode(Double.self).rounded()))
        }
    }
}

/// The values of one sentence, by the name the catalogue gives their slot.
public typealias AttentionValues = [String: AttentionValue]

extension AttentionValues {
    /// The number named `name`, when the server sent one.
    public func number(_ name: String) -> Int? {
        guard case .number(let value) = self[name] else {
            return nil
        }
        return value
    }

    /// The text named `name`, when the server sent one.
    public func text(_ name: String) -> String? {
        guard case .text(let value) = self[name] else {
            return nil
        }
        return value
    }
}

/// One line of evidence behind a reason.
public struct AttentionEvidence: Decodable, Equatable, Sendable {
    /// The catalogue key of its sentence, under `coachHome.evidence.`.
    public let key: String
    /// The values the sentence takes.
    public let params: AttentionValues
}

/// One reason to look at an athlete.
public struct AttentionReason: Decodable, Equatable, Identifiable, Sendable {
    /// Stable while the situation lasts.
    public let id: String
    /// Its place in the coach's queue, lowest first, comparable across athletes.
    public let rank: Int
    /// The catalogue key of its one line, under `coachHome.reason.`.
    public let key: String
    /// The values the line takes.
    public let params: AttentionValues
    /// What the server read it from.
    public let evidence: [AttentionEvidence]
    /// The signal it was raised on, which « Traité » sends back: a changed signal raises it again.
    public let fingerprint: String
    /// When the coach marked it handled for this very signal; `nil` while it waits on them.
    public internal(set) var dismissedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case rank
        case key
        case params
        case evidence
        case fingerprint
        case dismissedAt = "dismissed_at"
    }
}

/// The body of `POST /api/coach/attention/dismiss`.
struct DismissAttentionRequest: Encodable, Sendable {
    let athleteUserID: String
    let reasonID: String
    let fingerprint: String

    enum CodingKeys: String, CodingKey {
        case athleteUserID = "athlete_user_id"
        case reasonID = "reason_id"
        case fingerprint
    }
}

/// The server's answer to a dismissal: when it was recorded.
struct DismissedAttention: Decodable, Sendable {
    let dismissedAt: Date

    enum CodingKeys: String, CodingKey {
        case dismissedAt = "dismissed_at"
    }
}

/// The body of `POST /api/coach/attention/restore`.
struct RestoreAttentionRequest: Encodable, Sendable {
    let athleteUserID: String
    let reasonID: String

    enum CodingKeys: String, CodingKey {
        case athleteUserID = "athlete_user_id"
        case reasonID = "reason_id"
    }
}
