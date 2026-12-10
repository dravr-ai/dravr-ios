// ABOUTME: The check-in boundary: the day's state, an answer, and its change, as one protocol with a live conformance.
// ABOUTME: LiveCheckInService is the conformance on the session; the outbox and the store receive a service in their initializers.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import DravrPlan

/// The check-in routes (`/api/me/check-in/today`, `/api/me/check-in/answers`).
///
/// `forDate` is the day the answer is for when the app knows it: the `check_in_date` of the push
/// whose action gave it. The server refuses an answer naming a day that is no longer the athlete's
/// today with `409` `stale_check_in` (``CheckInStaleness/reason``); `nil` answers today.
public protocol CheckInService: Sendable {
    /// The athlete's day: its answer, the pause standing and last night as a source measured it.
    func today() async throws(APIError) -> CheckInToday

    /// Gives the day's answer. The server refuses a second one with a 409: the first is changed.
    func answer(_ answer: CheckInAnswer, forDate: CivilDate?) async throws(APIError) -> StoredCheckIn

    /// Changes the answer `id` while its window runs; a 409 says the window closed.
    func change(_ id: String, to answer: CheckInAnswer, forDate: CivilDate?) async throws(APIError) -> StoredCheckIn
}

/// The refusal of an answer whose day has passed.
public enum CheckInStaleness {
    /// `details.reason` of the `409` an answer naming a day that is no longer today gets.
    public static let reason = "stale_check_in"
}

/// The body of an answer or its change: the answer's own fields, and the day it is for when the
/// app knows it, as `AnswerRequest` in dravr-platform `routes/check_in_answers.rs` reads it.
struct CheckInSubmission: Encodable, Sendable {
    let answer: CheckInAnswer
    let forDate: CivilDate?

    private enum CodingKeys: String, CodingKey {
        case forDate = "for_date"
    }

    func encode(to encoder: any Encoder) throws {
        try answer.encode(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(forDate, forKey: .forDate)
    }
}

/// ``CheckInService`` on the signed-in session.
public struct LiveCheckInService: CheckInService {
    private enum Path {
        static let today = "/api/me/check-in/today"
        static let answers = "/api/me/check-in/answers"

        static func answer(_ id: String) -> String {
            "\(answers)/\(id)"
        }
    }

    private let session: SessionManager

    /// Creates the service over the session that owns the tokens.
    public init(session: SessionManager) {
        self.session = session
    }

    /// The athlete's day.
    public func today() async throws(APIError) -> CheckInToday {
        try await session.send(APIRequest(.get, Path.today)).decode(CheckInToday.self)
    }

    /// Gives the day's answer.
    public func answer(_ answer: CheckInAnswer, forDate: CivilDate?) async throws(APIError) -> StoredCheckIn {
        let body = CheckInSubmission(answer: answer, forDate: forDate)
        return try await session.send(APIRequest(.post, Path.answers, body: try .json(encoding: body)))
            .decode(StoredCheckIn.self)
    }

    /// Changes the answer `id`.
    public func change(_ id: String, to answer: CheckInAnswer, forDate: CivilDate?) async throws(APIError)
        -> StoredCheckIn
    {
        let body = CheckInSubmission(answer: answer, forDate: forDate)
        return try await session.send(APIRequest(.put, Path.answer(id), body: try .json(encoding: body)))
            .decode(StoredCheckIn.self)
    }
}
