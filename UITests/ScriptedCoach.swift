// ABOUTME: A coach on the scripted server: the canvas's morning digest, a roster, Léa's room, its private lane and draft.
// ABOUTME: Keeps what the app decided and sent, so a test reads the digest change and the lane fill, and logs every request.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Synchronization

/// A coach of two groups on the scripted server: Léa's room of one athlete, and a marathon group.
///
/// Its bodies keep the live server's shapes (``ScriptedCoachRoster``, `ScriptedCoachBodies`), which
/// the wire contract holds to a real stack (`LiveTests/WireContractCoachTests.swift`). Léa and Tom
/// wait on the coach's call; Inès reported pain; Jade, Noah and Sami have not answered. The agent's
/// draft of Léa's plan proposes her Thursday in the private lane (`ScriptedCoach+Draft.swift`).
final class ScriptedCoach: Sendable {
    /// How the roster answers the coach's first read.
    enum Access: Sendable {
        /// The roster answers: the account coaches.
        case coach
        /// 403: the account has coach access and no group to coach, so it is an athlete's.
        case noGroup
    }

    /// How the digest answers.
    enum DigestAnswer: Sendable {
        /// The canvas's morning.
        case morning
        /// 503: the digest cannot be read.
        case unavailable
        /// The canvas's morning, once the test opens ``ScriptedCoach/digestAnswer``.
        case held
    }

    struct State {
        var access: Access
        var digest: DigestAnswer
        /// The calls made, by athlete id.
        var decided: [String: String] = [:]
        /// The rows of the coach's work threads and own room conversation, by conversation id.
        var rows: [String: [ScriptedPierre.Row]]
        var requests: [ServedRequest] = []
        var serial = 0
        /// The read-marker moves refused because they named a row of another conversation or an
        /// entry of another room.
        var refusedMarks = 0
        /// The athletes `GET /api/coach/unread` counts, each with the room holding their unread
        /// words: Léa, until the coach's marker in her room passes her newest words.
        var unread = [ScriptedCoach.leaID: ScriptedCoach.leaGroupID]
        /// Where Léa's draft stands, and how its publish answers.
        var draftStage = DraftStage()
        var publishAnswer: PublishAnswer
        /// Whether the coach trains too, and where their health check stands.
        var training: Training
    }

    let state: Mutex<State>
    let issuer: String
    /// Whether the coach owes new Terms in their notice period, so the app offers the notice.
    let noticeOwed: Bool
    /// The APNs device routes, which a coach's sign-in reaches as an athlete's does.
    let push = ScriptedPush()
    /// Holds a digest that answers as ``DigestAnswer/held`` until the test opens it.
    let digestAnswer = Gate()
    /// Holds the reply that creates a group until the test opens it.
    let groupReply = Gate()
    /// The coach's own check-in, whose turning on is where the app asks to notify.
    let checkIn = ScriptedCheckIn(conversationID: ScriptedCoach.leaWorkThreadID)

    /// Creates the coach; `issuer` is the base URL the app was built against.
    init(
        access: Access = .coach, digest: DigestAnswer = .morning, publish: PublishAnswer = .lands,
        noticeOwed: Bool = false, training: Training = Training(), ownThread: OwnThread = .listed,
        issuer: String
    ) {
        self.noticeOwed = noticeOwed
        var rows: [String: [ScriptedPierre.Row]] = [Self.leaRoomID: [], Self.leaWorkThreadID: [Self.privateNote]]
        if case .listed = ownThread {
            rows[Self.ownThreadID] = Self.ownRows(issuer: issuer)
        }
        state = Mutex(
            State(access: access, digest: digest, rows: rows, publishAnswer: publish, training: training))
        self.issuer = issuer
    }

    // MARK: - Reading the log

    /// Every request so far, oldest first, as `METHOD /path`.
    var requests: [String] {
        state.withLock { $0.requests.map { "\($0.method) \($0.path)" } }
    }

    /// The bodies of the requests to `path` made with `method`, oldest first, as text.
    func bodies(of method: String, _ path: String) -> [String] {
        state.withLock { $0.requests.filter { $0.method == method && $0.path == path }.map(\.text) }
    }

    /// How many read-marker moves the server refused for naming a row the conversation does not hold.
    var refusedMarks: Int {
        state.withLock { $0.refusedMarks }
    }

    /// How many requests reached `METHOD /path`.
    func count(_ request: String) -> Int {
        requests.filter { $0 == request }.count
    }

    // MARK: - Routing

    /// Answers one request: sign-in and the session, the coach's desk, then the chat routes.
    @Sendable func answer(_ request: ServedRequest) async -> ServedResponse {
        let current = state.withLock { state in
            state.requests.append(request)
            return state
        }
        if current.digest == .held, request.method == "GET", request.path == "/api/coach/brief/digest" {
            await digestAnswer.wait()
        }
        return ScriptedSignIn.answer(request, issuer: issuer, prefix: "coach", user: Self.user(noticeOwed: noticeOwed))
            ?? desk(request, current) ?? attention(request) ?? push.answer(request) ?? checkIn.answer(request)
            ?? routine(request)
            ?? providers(request) ?? training(request)
            ?? draft(request) ?? own(request) ?? chat(request)
            ?? json(["code": "ResourceNotFound", "message": "not scripted"], status: Self.notFound)
    }

    private func desk(_ request: ServedRequest, _ current: State) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("GET", "/api/coach/roster"):
            guard current.access == .coach else {
                return json(Self.notACoach, status: Self.forbidden)
            }
            return json(Self.roster)
        case ("GET", "/api/coach/brief/digest"):
            guard current.digest != .unavailable else {
                return json(["code": "ResourceUnavailable", "message": "unavailable"], status: Self.unavailable)
            }
            return json(Self.digest(decided: current.decided))
        case ("POST", "/api/coach/brief/decisions"):
            return decide(request)
        case ("POST", "/api/coach/brief/opened"):
            return .noContent
        case ("GET", "/api/coach/unread"):
            guard current.access == .coach else {
                return json(Self.notACoach, status: Self.forbidden)
            }
            return json(Self.unread(current.unread))
        default:
            return nil
        }
    }

    /// « Traité » on one reason, and its undo, as `coach_attention.rs` answers them.
    private func attention(_ request: ServedRequest) -> ServedResponse? {
        let reason = request.json["reason_id"] as? String
        switch (request.method, request.path) {
        case ("POST", "/api/coach/attention/dismiss"):
            return json([
                "reason_id": reason, "fingerprint": request.json["fingerprint"] as? String,
                "dismissed_at": ScriptedPierre.timestamp(.now),
            ])
        case ("POST", "/api/coach/attention/restore"):
            return json(["reason_id": reason, "restored": true])
        default:
            return nil
        }
    }

    /// The coach's check-in routine before the app wrote one: the recorded server body, as
    /// Settings reads it for an athlete.
    private func routine(_ request: ServedRequest) -> ServedResponse? {
        guard request.method == "GET", request.path == "/api/me/check-in" else {
            return nil
        }
        return .json(200, Recorded.data("check-in"))
    }

    /// The coach's own data sources, the recorded athlete's cards: a connect link opens them.
    private func providers(_ request: ServedRequest) -> ServedResponse? {
        guard request.method == "GET", request.path == "/api/providers" else {
            return nil
        }
        return .json(200, Recorded.data("providers-athlete"))
    }

    /// What a decision meets on the scripted server.
    private enum DecisionAnswer {
        /// Recorded: every call made so far, by athlete.
        case decided([String: String])
        /// Nothing waits on the coach for that athlete.
        case nothingPending
        /// The version the request names is not the one waiting.
        case changed
    }

    /// Records the coach's call and answers with the digest after it.
    private func decide(_ request: ServedRequest) -> ServedResponse {
        let athlete = request.json["athlete_user_id"] as? String ?? ""
        let call = request.json["decision"] as? String ?? ""
        let offered = request.json["proposal"] as? String
        // As the platform's `decide`: nothing waiting answers 404 first, then a version that is
        // not the waiting one answers 409, and only a match is recorded.
        let answer: DecisionAnswer = state.withLock { state in
            guard Self.proposals.contains(where: { $0.athlete == athlete }), state.decided[athlete] == nil else {
                return .nothingPending
            }
            if let offered, athlete != Self.leaID || offered != Self.leaProposal {
                return .changed
            }
            state.decided[athlete] = call
            return .decided(state.decided)
        }
        let decided: [String: String]
        switch answer {
        case .nothingPending: return json(Self.nothingPending, status: Self.notFound)
        case .changed: return json(Self.proposalChanged, status: Self.conflict)
        case .decided(let all): decided = all
        }
        var body: [String: Any?] = [
            "decision": call, "dates": [Self.today], "digest": Self.digest(decided: decided),
        ]
        if call == "validate" {
            body["athlete_notified"] = true
            body["posted_in_room"] = true
        }
        return json(body)
    }

    private func chat(_ request: ServedRequest) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("GET", "/api/groups/mine"):
            // The coach is a member of no group: a coach is attached to a group, not enrolled in it.
            return json(["groups": [Any?]()])
        case ("GET", "/api/groups/\(Self.leaGroupID)"):
            return json(Self.leaGroup)
        case ("GET", "/api/chat/groups/\(Self.leaGroupID)/transcript"):
            return json(Self.leaTranscript)
        case ("POST", let path) where path.hasPrefix(Self.athletesPath) && path.hasSuffix("/thread"):
            let athlete = Self.conversation(in: path)
            guard let thread = Self.workThread(of: athlete) else {
                return json(["code": "ResourceNotFound", "message": "not a member"], status: Self.notFound)
            }
            state.withLock { state in
                if state.rows[thread.id] == nil {
                    state.rows[thread.id] = []
                }
            }
            return json(thread.body)
        default:
            return conversation(request)
        }
    }

    /// The routes of one of the coach's conversations: its read marker, its rows and its turns.
    private func conversation(_ request: ServedRequest) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("POST", let path) where path.hasSuffix("/read"):
            let messageID = request.json["up_to_message_id"] as? String
            let entryID = request.json["up_to_entry_id"] as? String
            switch (messageID, entryID) {
            case (.some, .some):
                return json(["code": "InvalidInput", "message": "one of the two"], status: Self.badRequest)
            case (_, .some(let entryID)):
                return mark(in: Self.conversation(in: path), upToEntry: entryID)
            case (let messageID, .none):
                return mark(in: Self.conversation(in: path), upTo: messageID)
            }
        case ("GET", let path) where path.hasSuffix("/messages"):
            let id = Self.conversation(in: path)
            let rows = state.withLock { $0.rows[id] }
            guard let rows else {
                return nil
            }
            return json(["messages": rows.map(\.json), "feedback": [Any?](), "has_more": false, "awaiting_reply": nil])
        case ("POST", let path) where path.hasSuffix("/messages"):
            return turn(in: Self.conversation(in: path), question: request.json["content"] as? String ?? "")
        default:
            return nil
        }
    }

    /// Moves a conversation's read marker. As the server does (`read_marker.rs`), a message id the
    /// conversation does not hold is refused with 404, and counted, so a test sees a marker sent
    /// to the wrong conversation.
    private func mark(in conversationID: String, upTo messageID: String?) -> ServedResponse {
        let held = state.withLock { state in
            guard let messageID else {
                return true
            }
            guard state.rows[conversationID]?.contains(where: { $0.id == messageID }) == true else {
                state.refusedMarks += 1
                return false
            }
            return true
        }
        return held
            ? .noContent : json(["code": "ResourceNotFound", "message": "message not found"], status: Self.notFound)
    }

    /// Moves a conversation's read marker up to a room entry. As the server does, an entry that is
    /// not of the conversation's own room is refused with 404, and counted. Passing Léa's newest
    /// words in her room reads her: `GET /api/coach/unread` stops counting her.
    private func mark(in conversationID: String, upToEntry entryID: String) -> ServedResponse {
        let held = state.withLock { state in
            guard conversationID == Self.leaRoomID, let reached = Self.leaEntryIDs.firstIndex(of: entryID) else {
                state.refusedMarks += 1
                return false
            }
            if reached >= Self.leaNewestWordsIndex {
                state.unread[Self.leaID] = nil
            }
            return true
        }
        return held
            ? .noContent : json(["code": "ResourceNotFound", "message": "entry not found"], status: Self.notFound)
    }

    /// A turn in one of the coach's conversations: the question and the agent's one-line answer,
    /// stored, then streamed as the server streams a model turn.
    private func turn(in conversationID: String, question: String) -> ServedResponse? {
        let now = Date.now
        let stored: (ScriptedPierre.Row, ScriptedPierre.Row)? = state.withLock { state in
            guard state.rows[conversationID] != nil else {
                return nil
            }
            state.serial += 1
            let asked = ScriptedPierre.Row(
                id: "coach-q\(state.serial)", role: "user", content: question, createdAt: now)
            let answered = ScriptedPierre.Row(
                id: "coach-a\(state.serial)", role: "assistant", content: Self.answer, createdAt: now,
                turnAttemptedWrite: false)
            state.rows[conversationID, default: []] += [asked, answered]
            return (asked, answered)
        }
        guard let (asked, answered) = stored else {
            return nil
        }
        var envelope: [String: Any?] = [
            "turn_id": "coach-turn-\(asked.id)", "user_message": asked.json,
            "assistant": [
                "message": answered.json, "blocks": [ScriptedPierre.prose(Self.answer)], "finish_reason": "STOP",
            ] as [String: Any?],
            "conversation_updated_at": ScriptedPierre.timestamp(now),
            "telemetry": [
                "model": "scripted", "provider_name": "scripted", "tool_calls_count": 0, "tools_called": [Any?](),
                "tool_steps": [Any?](), "execution_time_ms": 1,
            ] as [String: Any?],
        ]
        if question == Self.createGroup {
            return createsGroup(envelope: &envelope)
        }
        return .eventStream([
            .frame(event: "delta", data: ScriptedPierre.encode(["delta": Self.answer])),
            .frame(event: "block", data: ScriptedPierre.encode(ScriptedPierre.prose(Self.answer))),
            .frame(event: "done", data: ScriptedPierre.encode(envelope)),
        ])
    }

    /// The conversation id of a `/api/chat/conversations/{id}/…` path.
    private static func conversation(in path: String) -> String {
        path.split(separator: "/").dropLast().last.map(String.init) ?? ""
    }

    func json(_ object: [String: Any?], status: Int = 200) -> ServedResponse {
        .json(status, Data(ScriptedPierre.encode(object).utf8))
    }

    private static let athletesPath = "/api/chat/athletes/"
    private static let badRequest = 400
    private static let notFound = 404
    private static let forbidden = 403
    private static let conflict = 409
    private static let unavailable = 503
}
