// ABOUTME: The observable health check (PAR-Q+): its questions, the answers being given, and their one write.
// ABOUTME: Nothing is preselected and nothing is sent until every question has an answer, or none applies.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// The seven health questions and the answers to them.
///
/// Most people answer no to all seven, so ``submitNone()`` sends that in one tap. Otherwise the
/// person answers each (``isAnsweringEach``), and ``submit()`` waits until every one is answered.
///
/// ```swift
/// @State private var check = HealthCheckModel(session: session)
/// ...
/// .task { await check.load() }
/// Button(...) { Task { if await check.submitNone() { close() } } }
/// ```
@MainActor
@Observable
public final class HealthCheckModel {
    /// The questions, in the server's order.
    public private(set) var questions = Loadable<[HealthQuestion]>()
    /// The write in flight, or why the last one failed.
    public private(set) var saving = SaveState()
    /// Whether the person answers question by question.
    public private(set) var isAnsweringEach = false
    /// The answers given so far, by question: `true` is a yes. A question absent here has none.
    public private(set) var answers: [HealthQuestion.ID: Bool] = [:]

    private let endpoints: HealthCheckEndpoints

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.endpoints = HealthCheckEndpoints(session: session)
    }

    /// Whether every question has an answer.
    public var isComplete: Bool {
        guard let asked = questions.value, !asked.isEmpty else {
            return false
        }
        return asked.allSatisfy { answers[$0.id] != nil }
    }

    /// Whether a question was answered yes.
    public var hasYes: Bool {
        answers.values.contains(true)
    }

    /// Reads the questions. Call it again after a failed read.
    public func load() async {
        let ticket = questions.begin()
        do {
            questions.succeed(try await endpoints.questions(), for: ticket)
        } catch {
            questions.fail(error, for: ticket)
        }
    }

    /// Goes to answering each question.
    public func answerEach() {
        isAnsweringEach = true
    }

    /// Goes back to « none of these apply », and forgets the answers given.
    public func backToNone() {
        isAnsweringEach = false
        answers = [:]
    }

    /// Answers one question; `nil` changes nothing, since a question is never un-answered.
    public func answer(_ question: HealthQuestion.ID, yes: Bool?) {
        guard let yes else {
            return
        }
        answers[question] = yes
    }

    /// Sends a no to every question. Returns whether the server stored them.
    @discardableResult
    public func submitNone() async -> Bool {
        await send(yes: [])
    }

    /// Sends the answers given. Does nothing until every question has one. Returns whether the
    /// server stored them.
    @discardableResult
    public func submit() async -> Bool {
        guard isComplete else {
            return false
        }
        return await send(yes: Set(answers.filter(\.value).keys))
    }

    private func send(yes: Set<HealthQuestion.ID>) async -> Bool {
        guard let asked = questions.value, !asked.isEmpty, saving.begin() else {
            return false
        }
        do {
            try await endpoints.submit(yes: yes, to: asked)
        } catch {
            saving.fail(error)
            return false
        }
        saving.succeed()
        return true
    }
}
