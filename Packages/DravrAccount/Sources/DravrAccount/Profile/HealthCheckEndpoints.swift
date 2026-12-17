// ABOUTME: The health check (PAR-Q+) as requests: its seven questions, the answers, and the step that records it as done.
// ABOUTME: Mirrors the `/api/me/parq` routes of dravr-platform `crates/pierre-server/src/routes/onboarding.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// One question of the health check, worded by the server in the account's language. The wording
/// is the instrument: a screen shows it unchanged.
public struct HealthQuestion: Decodable, Equatable, Identifiable, Sendable {
    /// The question's id, sent back with its answer.
    public let id: String
    /// The question.
    public let text: String

    /// Creates a question.
    public init(id: String, text: String) {
        self.id = id
        self.text = text
    }
}

private struct HealthQuestions: Decodable {
    let questions: [HealthQuestion]
}

private struct HealthAnswers: Encodable {
    struct Answer: Encodable {
        let id: String
        let yes: Bool
    }

    let answers: [Answer]
}

private struct StepBody: Encodable {
    let status: OnboardingStepStatus
}

/// The health check's routes.
public struct HealthCheckEndpoints: Sendable {
    /// The onboarding step the health check completes.
    static let stepID = "parq"

    private enum Path {
        static let questions = "/api/me/parq"
        static let step = "/api/me/onboarding/steps/\(HealthCheckEndpoints.stepID)"
    }

    private let session: SessionManager

    /// Creates the routes over the signed-in session.
    public init(session: SessionManager) {
        self.session = session
    }

    /// Reads the questions (`GET /api/me/parq`).
    ///
    /// - Throws: ``AccountError``.
    public func questions() async throws(AccountError) -> [HealthQuestion] {
        try await Wire.read(
            HealthQuestions.self, APIRequest(.get, Path.questions), admission: .activeOnly, through: session
        ).questions
    }

    /// Stores one answer per question (`POST /api/me/parq`), then records the step as done
    /// (`PUT /api/me/onboarding/steps/parq`). A yes tells the person's agent where to take care
    /// and blocks nothing. Sending the same answers again changes nothing, so a call whose second
    /// request failed is safe to repeat.
    ///
    /// - Throws: ``AccountError``.
    public func submit(yes: Set<HealthQuestion.ID>, to questions: [HealthQuestion]) async throws(AccountError) {
        let answers = HealthAnswers(answers: questions.map { .init(id: $0.id, yes: yes.contains($0.id)) })
        try await Wire.perform(
            APIRequest(.post, Path.questions, body: try Wire.body(answers)), admission: .activeOnly, through: session)
        try await Wire.perform(
            APIRequest(.put, Path.step, body: try Wire.body(StepBody(status: .complete))), admission: .activeOnly,
            through: session)
    }
}
