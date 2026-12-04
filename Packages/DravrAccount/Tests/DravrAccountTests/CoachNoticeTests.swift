// ABOUTME: Tests the coach relationship's writes: which notices are due, what each answer and switch sends and confirms.
// ABOUTME: A stub server keeps the member's answers and serves the sharing and consents the way the server's rules do.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Synchronization
import Testing

@testable import DravrAccount

/// The captured group's routes.
private enum NoticeRoutes {
    static let groupID = "b4b0d3a0-5b2e-5dcc-a4d6-f30b137c5e89"
    static let group = "/api/groups/\(groupID)"
    static let sharing = "\(group)/members/me/coach-sharing"
    static let consents = "\(group)/members/me/coach-consents"
    /// The three reads of one load, in the order the model sends them.
    static let load = ["GET \(group)", "GET \(sharing)", "GET \(consents)"]
}

@Suite("Coach notices")
@MainActor
struct CoachNoticeTests {
    /// One of a notice's two buttons.
    enum Answer: CaseIterable, Sendable {
        case keepSharing, stopSharing, keepOn, turnOff, turnOn, notNow

        /// The route the answer is sent on.
        var route: String {
            switch self {
            case .keepSharing, .stopSharing: "PUT \(NoticeRoutes.sharing)"
            case .keepOn, .turnOff, .turnOn, .notNow: "PUT \(NoticeRoutes.consents)"
            }
        }

        /// The body the web sends for the same answer: one key, the others left as they stand.
        var body: [String: Bool] {
            switch self {
            case .keepSharing: ["consent": true]
            case .stopSharing: ["consent": false]
            case .keepOn: ["missed_session_check": true]
            case .turnOff: ["missed_session_check": false]
            case .turnOn: ["routine_detection": true]
            case .notNow: ["routine_detection": false]
            }
        }

        /// The notices still due once it is stored. Stopping sharing ends every one.
        var stillDue: [CoachNotice] {
            switch self {
            case .keepSharing: [.missedSessions, .routineDetection]
            case .stopSharing: []
            case .keepOn, .turnOff: [.assistant, .routineDetection]
            case .turnOn, .notNow: [.assistant, .missedSessions]
            }
        }

        /// The line confirming it once stored, as the web's toast says it.
        var confirmation: CoachWriteConfirmation {
            switch self {
            case .keepSharing: .sharingOn
            case .stopSharing: .sharingOff
            case .keepOn, .turnOff, .turnOn, .notNow: .consentsSaved
            }
        }

        @MainActor
        func send(through model: CoachRelationshipModel) async -> Bool {
            switch self {
            case .keepSharing: await model.answerAssistantNotice(keepSharing: true)
            case .stopSharing: await model.answerAssistantNotice(keepSharing: false)
            case .keepOn: await model.answerMissedSessionNotice(keepOn: true)
            case .turnOff: await model.answerMissedSessionNotice(keepOn: false)
            case .turnOn: await model.answerRoutineDetectionNotice(turnOn: true)
            case .notNow: await model.answerRoutineDetectionNotice(turnOn: false)
            }
        }
    }

    @Test("a member who shares and never answered is due all three notices, in the web's order")
    func allDue() async throws {
        let server = NoticeServer()
        let harness = try AccountHarness { server.answer($0) }
        let model = CoachRelationshipModel(session: harness.session, groupID: NoticeRoutes.groupID)
        await model.load()
        let relationship = try #require(model.relationship.value)
        #expect(relationship.consents.missedSessionNoticeDue)
        #expect(relationship.dueNotices == [.assistant, .missedSessions, .routineDetection])
    }

    @Test("coach consents without missed_session_notice_due do not decode")
    func missingNoticeFlagRefused() async throws {
        let captured = try JSONSerialization.jsonObject(with: Fixture.coachConsents.data())
        var consents = try #require(captured as? [String: Any])
        consents["missed_session_notice_due"] = nil
        let body = try JSONSerialization.data(withJSONObject: consents)
        let harness = try AccountHarness(routes: [
            "GET \(NoticeRoutes.group)": try .capture(200, .group),
            "GET \(NoticeRoutes.sharing)": try .capture(200, .coachSharing),
            "GET \(NoticeRoutes.consents)": StubResponse(status: 200, body: body),
        ])
        let model = CoachRelationshipModel(session: harness.session, groupID: NoticeRoutes.groupID)
        await model.load()
        #expect(model.relationship.value == nil)
        guard case .decoding? = model.relationship.error?.apiError else {
            Issue.record("A body missing the flag was not refused as undecodable")
            return
        }
    }

    @Test(
        "an answer sends the web's write, clears its notice and reads the relationship again",
        arguments: Answer.allCases)
    func answerWrites(_ answer: Answer) async throws {
        let server = NoticeServer()
        let harness = try AccountHarness { server.answer($0) }
        let model = CoachRelationshipModel(session: harness.session, groupID: NoticeRoutes.groupID)
        await model.load()

        #expect(await answer.send(through: model))

        #expect(harness.server.routes == NoticeRoutes.load + [answer.route] + NoticeRoutes.load)
        let sent = try #require(harness.server.requests.first { $0.route == answer.route })
        #expect(sent.jsonBody as? [String: Bool] == answer.body)
        #expect(model.relationship.value?.dueNotices == answer.stillDue)
        #expect(!model.answering.isSaving)
        #expect(model.answering.error == nil)
        #expect(model.confirmation == answer.confirmation)
    }

    @Test("the assistant read switch sends assistant_read alone and is confirmed as the web confirms it")
    func assistantReadSwitch() async throws {
        let server = NoticeServer()
        let harness = try AccountHarness { server.answer($0) }
        let model = CoachRelationshipModel(session: harness.session, groupID: NoticeRoutes.groupID)
        await model.load()
        let row = try #require(model.relationship.value?.consentRows.first { $0.kind == .assistant })
        let answer = try #require(row.answer(granting: !row.granted))

        #expect(await model.setCoachConsent(answer))

        let sent = try #require(harness.server.requests.first { $0.route == "PUT \(NoticeRoutes.consents)" })
        #expect(sent.jsonBody as? [String: Bool] == ["assistant_read": !row.granted])
        #expect(model.relationship.value?.consents.assistantRead.granted == !row.granted)
        #expect(model.confirmation == .consentsSaved)
    }

    @Test("only the consents the web's Sharing writes have a write; wellness and health records are shown only")
    func writableRows() {
        let rows = CoachConsentKind.allCases.map { CoachConsentRow(kind: $0, granted: false) }
        #expect(
            rows.map { $0.answer(granting: true) } == [
                nil, .assistantRead(true), .missedSessionCheck(true), .routineDetection(true), nil,
            ])
    }

    @Test("the controls stay disabled until the relationship read after an answer lands")
    func savingUntilReloaded() async throws {
        let server = NoticeServer()
        let gate = AnswerGate()
        let harness = try AccountHarness(
            transport: { HeldTransport(base: $0, gate: gate, route: "GET \(NoticeRoutes.consents)", heldArrival: 2) },
            { server.answer($0) })
        let model = CoachRelationshipModel(session: harness.session, groupID: NoticeRoutes.groupID)
        await model.load()

        async let stored = model.answerRoutineDetectionNotice(turnOn: false)
        try await eventually { await gate.isHolding }
        #expect(harness.server.routes.contains("PUT \(NoticeRoutes.consents)"))
        #expect(model.answering.isSaving)
        #expect(model.confirmation == nil)
        await gate.open()
        #expect(await stored)

        #expect(!model.answering.isSaving)
        #expect(model.confirmation == .consentsSaved)
    }

    @Test("a failed answer's line ends once the relationship is read again")
    func failureClearedByLoad() async throws {
        let server = NoticeServer(refusing: true)
        let harness = try AccountHarness { server.answer($0) }
        let model = CoachRelationshipModel(session: harness.session, groupID: NoticeRoutes.groupID)
        await model.load()
        #expect(!(await model.setCoachSharing(false)))
        #expect(model.answering.error != nil)

        await model.load()

        #expect(model.answering.error == nil)
        #expect(model.relationship.value?.dueNotices == [.assistant, .missedSessions, .routineDetection])
    }

    @Test("a refused answer keeps the notice, says why and reads nothing again")
    func refusedAnswer() async throws {
        let server = NoticeServer(refusing: true)
        let harness = try AccountHarness { server.answer($0) }
        let model = CoachRelationshipModel(session: harness.session, groupID: NoticeRoutes.groupID)
        await model.load()

        #expect(!(await model.answerRoutineDetectionNotice(turnOn: true)))

        #expect(harness.server.routes == NoticeRoutes.load + ["PUT \(NoticeRoutes.consents)"])
        #expect(model.answering.error?.apiError?.status == 403)
        #expect(model.confirmation == nil)
        #expect(!model.answering.isSaving)
        #expect(model.relationship.value?.dueNotices == [.assistant, .missedSessions, .routineDetection])
    }

    @Test("a stored answer whose read after fails hides the held notices and says so; a read restores them")
    func failedReadAfterAnswer() async throws {
        let server = NoticeServer(failingReadsAfterAWrite: true)
        let harness = try AccountHarness { server.answer($0) }
        let model = CoachRelationshipModel(session: harness.session, groupID: NoticeRoutes.groupID)
        await model.load()
        #expect(model.dueNotices == [.assistant, .missedSessions, .routineDetection])

        #expect(await model.answerMissedSessionNotice(keepOn: true))

        // The held flags predate the answer; none is shown until a read lands.
        #expect(model.dueNotices.isEmpty)
        #expect(model.relationship.error?.apiError?.status == 500)
        #expect(model.relationship.value != nil)
        #expect(model.confirmation == .consentsSaved)
        #expect(!model.answering.isSaving)

        server.serveReads()
        await model.load()

        #expect(model.relationship.error == nil)
        #expect(model.dueNotices == [.assistant, .routineDetection])
    }

    @Test("a failed read after an answer that a newer load overtook leaves that load's notices shown")
    func overtakenReadAfterAnswer() async throws {
        let server = NoticeServer(failingReadsAfterAWrite: true)
        let gate = AnswerGate()
        let harness = try AccountHarness(
            transport: { HeldTransport(base: $0, gate: gate, route: "GET \(NoticeRoutes.group)", heldArrival: 2) },
            { server.answer($0) })
        let model = CoachRelationshipModel(session: harness.session, groupID: NoticeRoutes.groupID)
        await model.load()

        // The read after the answer fails, and its failure is held until a newer load has landed.
        async let stored = model.answerMissedSessionNotice(keepOn: true)
        try await eventually { await gate.isHolding }
        server.serveReads()
        await model.load()
        #expect(model.dueNotices == [.assistant, .routineDetection])
        await gate.open()
        #expect(await stored)

        #expect(model.relationship.error == nil)
        #expect(model.dueNotices == [.assistant, .routineDetection])
    }

    @Test("while one answer is in flight, another sends nothing")
    func oneAnswerAtATime() async throws {
        let server = NoticeServer()
        let gate = AnswerGate()
        let harness = try AccountHarness(
            transport: { HeldTransport(base: $0, gate: gate, route: "PUT \(NoticeRoutes.sharing)", heldArrival: 1) },
            { server.answer($0) })
        let model = CoachRelationshipModel(session: harness.session, groupID: NoticeRoutes.groupID)
        await model.load()

        async let kept = model.answerAssistantNotice(keepSharing: true)
        try await eventually { await gate.isHolding }
        #expect(model.answering.isSaving)
        #expect(!(await model.answerMissedSessionNotice(keepOn: false)))
        await gate.open()
        #expect(await kept)

        #expect(!harness.server.routes.contains("PUT \(NoticeRoutes.consents)"))
        #expect(model.relationship.value?.dueNotices == [.missedSessions, .routineDetection])
    }
}

/// The member's answers as the server keeps them, and the sharing and consents it then serves.
///
/// A test double. It exists because a real server answers these writes once per member: an answer
/// clears its notice for good, so a seeded member is due a notice only until the first run answers
/// it, and a refused write needs an account the server refuses. The double gives every test a
/// member who was never answered, a refusal on demand, and a read that fails after a stored write
/// (a real server fails a read only when something breaks). It starts from the captured documents
/// (`coach-sharing`, `coach-consents`) and applies the server's rules
/// (`pierre-services/src/coach_consents.rs`): every answer is stamped, which clears its notice, and
/// no notice is due to a member who stopped sharing. The live write is exercised by
/// `LiveCoachedAthleteTests` against a real server.
private final class NoticeServer: Sendable {
    private struct Answers: Sendable {
        var sharing: Bool?
        var assistantRead: Bool?
        var missedSessionCheck: Bool?
        var routineDetection: Bool?
    }

    /// When the stub stamps an answer.
    private static let answeredAt = "2026-12-04T15:00:00Z"

    private let answers = Mutex(Answers())
    private let refusing: Bool
    private let failingReadsAfterAWrite: Bool
    /// Whether reads answer 500: set by a stored write when `failingReadsAfterAWrite`.
    private let readsFail = Mutex(false)

    /// Creates the server; `refusing` answers every write 403, as a refused grant is answered, and
    /// `failingReadsAfterAWrite` answers every read 500 once a write is stored, until
    /// ``serveReads()``.
    init(refusing: Bool = false, failingReadsAfterAWrite: Bool = false) {
        self.refusing = refusing
        self.failingReadsAfterAWrite = failingReadsAfterAWrite
    }

    /// Answers reads again.
    func serveReads() {
        readsFail.withLock { $0 = false }
    }

    /// Answers one request.
    func answer(_ request: RecordedRequest) -> StubResponse {
        if request.method == "GET", readsFail.withLock({ $0 }) {
            return .status(500)
        }
        if request.method == "PUT", !refusing, failingReadsAfterAWrite {
            readsFail.withLock { $0 = true }
        }
        switch (request.method, request.path) {
        case ("GET", NoticeRoutes.group):
            return (try? .capture(200, .group)) ?? .status(500)
        case ("GET", NoticeRoutes.sharing):
            return sharing()
        case ("GET", NoticeRoutes.consents):
            return consents()
        case ("PUT", NoticeRoutes.sharing):
            guard !refusing, let consent = request.jsonBody?["consent"] as? Bool else {
                return .status(403)
            }
            answers.withLock { $0.sharing = consent }
            return sharing()
        case ("PUT", NoticeRoutes.consents):
            guard !refusing, let body = request.jsonBody else {
                return .status(403)
            }
            store(body)
            return consents()
        default:
            return .status(404)
        }
    }

    /// Keeps each consent the body answers; one it leaves out stays as it stands.
    private func store(_ body: [String: Any]) {
        answers.withLock { answers in
            if let assistant = body["assistant_read"] as? Bool {
                answers.assistantRead = assistant
            }
            if let missed = body["missed_session_check"] as? Bool {
                answers.missedSessionCheck = missed
            }
            if let routine = body["routine_detection"] as? Bool {
                answers.routineDetection = routine
            }
        }
    }

    private func sharing() -> StubResponse {
        let answered = answers.withLock { $0.sharing }
        return encode(.coachSharing) { document in
            document["consent"] = answered ?? true
            document["assistant_notice_due"] = answered == nil
        }
    }

    private func consents() -> StubResponse {
        let current = answers.withLock { $0 }
        let shares = current.sharing ?? true
        return encode(.coachConsents) { document in
            if let assistant = current.assistantRead {
                document["assistant_read"] = assistant
                document["assistant_read_at"] = Self.stamp(assistant)
            }
            document["missed_session_check"] = current.missedSessionCheck ?? true
            document["missed_session_check_at"] = Self.stamp(current.missedSessionCheck)
            document["missed_session_notice_due"] = shares && current.missedSessionCheck == nil
            document["routine_detection"] = current.routineDetection ?? false
            document["routine_detection_at"] = Self.stamp(current.routineDetection)
            document["routine_detection_notice_due"] = shares && current.routineDetection == nil
        }
    }

    /// When an answer was stamped, as the document carries it: `null` while there is none.
    private static func stamp(_ answer: Bool?) -> Any {
        if answer == nil {
            return NSNull()
        }
        return answeredAt
    }

    /// The captured `fixture`, changed by `edit`.
    private func encode(_ fixture: Fixture, _ edit: (inout [String: Any]) -> Void) -> StubResponse {
        guard let data = try? fixture.data(),
            var document = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
            !document.isEmpty
        else {
            return .status(500)
        }
        edit(&document)
        guard let body = try? JSONSerialization.data(withJSONObject: document) else {
            return .status(500)
        }
        return StubResponse(status: 200, body: body)
    }
}
