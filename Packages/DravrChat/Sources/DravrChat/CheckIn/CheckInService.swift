// ABOUTME: The check-in boundary: the day's state, an answer, and its change, as one protocol with a live conformance.
// ABOUTME: LiveCheckInService is the conformance on the session; the outbox and the store receive a service in their initializers.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// The check-in routes (`/api/me/check-in/today`, `/api/me/check-in/answers`).
public protocol CheckInService: Sendable {
    /// The athlete's day: its answer, the pause standing and last night as a source measured it.
    func today() async throws(APIError) -> CheckInToday

    /// Gives the day's answer. The server refuses a second one with a 409: the first is changed.
    func answer(_ answer: CheckInAnswer) async throws(APIError) -> StoredCheckIn

    /// Changes the answer `id` while its window runs; a 409 says the window closed.
    func change(_ id: String, to answer: CheckInAnswer) async throws(APIError) -> StoredCheckIn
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
    public func answer(_ answer: CheckInAnswer) async throws(APIError) -> StoredCheckIn {
        try await session.send(APIRequest(.post, Path.answers, body: try .json(encoding: answer)))
            .decode(StoredCheckIn.self)
    }

    /// Changes the answer `id`.
    public func change(_ id: String, to answer: CheckInAnswer) async throws(APIError) -> StoredCheckIn {
        try await session.send(APIRequest(.put, Path.answer(id), body: try .json(encoding: answer)))
            .decode(StoredCheckIn.self)
    }
}
