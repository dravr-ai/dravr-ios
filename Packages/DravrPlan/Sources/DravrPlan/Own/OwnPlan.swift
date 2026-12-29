// ABOUTME: The athlete's own plan as they edit it: the live plan, a session as a write names it, and one written by hand.
// ABOUTME: Mirrors OwnPlanResponse, SessionExpect and HandDay in dravr-platform `routes/chat/own_plan_dto.rs` and `coach_session_editor`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The body of `GET /api/me/plan`, and of every write under it: the plan as it stands after the write.
public struct OwnPlan: Decodable, Equatable, Sendable {
    /// The athlete's civil date, which the plan is projected on. Nothing is moved before it.
    public let today: CivilDate
    /// The live plan, or `nil` when the athlete has none.
    public let live: PlanCard?

    /// The entries of `date` in the live plan, in their order.
    public func sessions(on date: CivilDate) -> [PlanDay] {
        live?.weeks.flatMap(\.days).filter { $0.date.civil == date } ?? []
    }

    /// The entry at `address`, when the live plan still holds one there.
    public func session(at address: SessionAddress) -> PlanDay? {
        live?.weeks.flatMap(\.days).first { $0.address == address }
    }
}

/// One session as a write names it: where it sits, and what the athlete saw there. The server refuses
/// the write when that place holds another session by then.
public struct SessionReference: Hashable, Sendable {
    /// Where the session sits.
    public let address: SessionAddress
    /// Its sport, exactly as the plan wrote it.
    public let sport: String
    /// Its title, exactly as the plan wrote it.
    public let workout: String

    /// Names `day` as the plan holds it.
    public init(_ day: PlanDay) {
        address = day.address
        sport = day.sport
        workout = day.workout
    }
}

/// A day the athlete writes by hand.
public enum HandWrittenDay: Equatable, Sendable {
    /// A rest day, which the server names in the athlete's language.
    case rest
    /// A session. One with steps states no length: the server takes the steps' total, and refuses a
    /// stated length that is not it.
    case session(sport: String, workout: String, durationMinutes: Int?, intensity: String, steps: [PlanStep] = [])
}

extension HandWrittenDay: Encodable {
    private enum CodingKeys: String, CodingKey {
        case rest
        case sport
        case workout
        case durationMinutes = "duration_min"
        case intensity
        case steps
    }

    /// Writes the fields the server reads for the day's kind.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .rest:
            try container.encode(true, forKey: .rest)
        case .session(let sport, let workout, let durationMinutes, let intensity, let steps):
            try container.encode(false, forKey: .rest)
            try container.encode(sport, forKey: .sport)
            try container.encode(workout, forKey: .workout)
            try container.encodeIfPresent(durationMinutes, forKey: .durationMinutes)
            try container.encode(intensity, forKey: .intensity)
            try container.encode(steps, forKey: .steps)
        }
    }
}

/// Where a move was asked from, which the server's telemetry counts apart.
public enum MoveOrigin: String, Encodable, Sendable {
    /// The session's « Déplacer ».
    case sheet
    /// « Annuler », which moves it back.
    case undo
}
