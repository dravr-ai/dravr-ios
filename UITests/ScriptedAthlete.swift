// ABOUTME: One athlete on the scripted server, from sign-in to deletion: the standing, a session the server ends, home's rooms.
// ABOUTME: Serves bodies recorded from a live server (Recorded); a test changes what the server says mid-run and reads the log.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Synchronization

/// An athlete's account on the scripted server, which a test steers while the app runs.
///
/// The bodies are the live server's (``Recorded``): the token response, the session, the rooms
/// list, a group's transcript and its read, the refusals. Only the person's name and email, the
/// unread counts and the order of the rows are chosen here. A correction entry has no capture
/// yet; it is written field for field as the server's transcript serializer
/// (`crates/pierre-server/src/routes/chat/group_transcript.rs`) writes one.
final class ScriptedAthlete: Sendable {
    /// What the server says about the account.
    enum Standing: Sendable {
        /// Approved: every route answers.
        case active
        /// Waiting for approval: the token response says so and the session read answers 403.
        case pending
        /// Suspended: every API route answers 403 `AccountSuspended`.
        case suspended
    }

    /// How `GET /api/chat/conversations` answers.
    enum HomeAnswer: Sendable {
        /// The personal thread alone, which home opens as its root.
        case personalThread
        /// The personal thread and two group rooms, which home lists.
        case rooms
        /// 503 `ResourceUnavailable`, as a server whose store is down answers.
        case unavailable
        /// No answer: the connection drops, as on a device that lost its network.
        case offline
    }

    /// How the plan reads behind the Today strip answer.
    enum PlanAnswer: Sendable {
        /// The recorded athlete with no plan.
        case none
        /// The recorded plan week, dated around the account's today in `zone`, today being
        /// `dayOffset` days after the real date there (``ScriptedAthlete+Plan``).
        case zoned(TimeZone)
        /// The same plan on a day it keeps free: Today answers a rest day.
        case rest(TimeZone)
        /// A broken answer, never "no plan": the training-plan body has no `plan` key and Today's
        /// has no `sync`.
        case broken
    }

    /// The scripted person: a name and an email chosen here, the rest the recorded user.
    static let displayName = "Scripted Athlete"
    static let email = "athlete@scripted.invalid"
    /// The personal thread, as the athlete's recorded rooms list names it.
    static let personalTitle = "Ultra-Trail Agent"
    /// The group room the tests open, and the other one listed under it.
    static let openedRoom = "Route — Gran Fondo"
    static let otherRoom = "Tri — longue distance"
    /// The correction the group's coach wrote under the athlete's own reply.
    static let correction = "Plutôt deux sorties faciles cette semaine, puis on reprend les blocs."

    struct State {
        var standing: Standing
        var home: HomeAnswer
        var sessionEnded = false
        var hostedPage = false
        var unread: [String: Int]
        var requests: [ServedRequest] = []
        var plan = PlanAnswer.none
        var dayOffset = 0
        var evening = false
        var syncFailed = false
    }

    private let state: Mutex<State>
    let issuer: String
    /// The check-in's routes and what the athlete answered on them.
    let checkIn = ScriptedCheckIn(conversationID: ScriptedAthlete.personalID)

    /// Creates the account; `issuer` is the base URL the app was built against.
    init(standing: Standing = .active, home: HomeAnswer = .personalThread, issuer: String) {
        state = Mutex(
            State(
                standing: standing, home: home,
                unread: [Self.personalID: 2, Self.openedRoomID: 3, Self.otherRoomID: 0]))
        self.issuer = issuer
    }

    // MARK: - Steering

    /// Changes the account's standing from the next request on.
    func setStanding(_ standing: Standing) {
        state.withLock { $0.standing = standing }
    }

    /// Changes how home's list answers from the next read on.
    func setHome(_ home: HomeAnswer) {
        state.withLock { $0.home = home }
    }

    /// Ends the session on the server: every token it issued is refused from now on.
    func endSession() {
        state.withLock { $0.sessionEnded = true }
    }

    /// Makes the authorize route show the hosted sign-in page instead of signing the person in.
    func showHostedPage(_ shown: Bool) {
        state.withLock { $0.hostedPage = shown }
    }

    /// Changes how the plan reads answer from the next read on.
    func setPlan(_ plan: PlanAnswer) {
        state.withLock { $0.plan = plan }
    }

    /// Makes Today show tomorrow, as it does from the evening on the account's clock.
    func setEvening(_ evening: Bool) {
        state.withLock { $0.evening = evening }
    }

    /// Makes the last provider refresh fail, or not, in what Today says about the sync.
    func setSyncFailed(_ failed: Bool) {
        state.withLock { $0.syncFailed = failed }
    }

    /// The `If-None-Match` of every Today read, oldest first; `nil` for a read that held no tag.
    func todayTags() -> [String?] {
        state.withLock { $0.requests.filter { $0.path == ScriptedToday.path }.map { $0.headers["if-none-match"] } }
    }

    /// Moves the account's today one day on, as the account's midnight passing does.
    func turnTheDay() {
        state.withLock { $0.dayOffset += 1 }
    }

    /// The query of every request to `path`, oldest first.
    func queries(of path: String) -> [[String: String]] {
        state.withLock { $0.requests.filter { $0.path == path }.map(\.query) }
    }

    /// Every request so far, oldest first, as `METHOD /path`.
    var requests: [String] {
        state.withLock { $0.requests.map { "\($0.method) \($0.path)" } }
    }

    /// The bodies of the requests to `path` made with `method`, oldest first, as text.
    func bodies(of method: String, _ path: String) -> [String] {
        state.withLock { $0.requests.filter { $0.method == method && $0.path == path }.map(\.text) }
    }

    /// How many requests reached `METHOD /path`.
    func count(_ request: String) -> Int {
        requests.filter { $0 == request }.count
    }

    // MARK: - Routing

    /// Answers one request: sign-in and the session, then the routes an active account reaches.
    @Sendable func answer(_ request: ServedRequest) async -> ServedResponse {
        let current = state.withLock { state in
            state.requests.append(request)
            return state
        }
        if let session = session(request, current) {
            return session
        }
        if let refusal = refusal(request, current) {
            return refusal
        }
        if request.method == "GET", request.path == "/api/chat/conversations/\(Self.personalID)/messages",
            let thread = threadWithCheckInCard()
        {
            return thread
        }
        return checkIn.answer(request) ?? home(request, current) ?? room(request) ?? settings(request)
            ?? plan(request, answer: current.plan, dayOffset: current.dayOffset)
            ?? today(request, current)
            ?? .json(404, Recorded.data("athlete.group-now"))
    }

    private func session(_ request: ServedRequest, _ current: State) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("GET", "/oauth2/authorize"):
            return current.hostedPage
                ? .html(200, Recorded.data("hosted-sign-in", extension: "html"))
                : .redirect(callback(state: request.query["state"] ?? ""))
        case ("POST", "/oauth/token"):
            return token(request, current)
        case ("GET", "/api/auth/session"):
            return sessionRead(current)
        case ("POST", "/api/auth/logout"):
            return .noContent
        default:
            return nil
        }
    }

    /// A code redeemed, or a refresh token renewed; a refresh after the session ended is refused.
    private func token(_ request: ServedRequest, _ current: State) -> ServedResponse {
        let refreshing = request.text.contains("grant_type=refresh_token")
        if refreshing, current.sessionEnded {
            return .json(400, Data(Self.invalidGrant.utf8))
        }
        if !refreshing {
            // A new sign-in is a new session, whatever became of the one before.
            state.withLock { $0.sessionEnded = false }
        }
        return .json(200, Recorded.encode(tokens(current.standing)))
    }

    /// The session read, as the account's standing answers it.
    private func sessionRead(_ current: State) -> ServedResponse {
        if current.sessionEnded {
            return .json(401, Recorded.data("rooms-list-pending-401"))
        }
        switch current.standing {
        case .pending:
            return .json(403, Recorded.data("session-pending-403"))
        case .suspended:
            return .json(403, Self.suspendedBody)
        case .active:
            var body = Recorded.object("session-active")
            body["user"] = Self.user(status: "active")
            body["access_token"] = Self.accessToken
            return .json(200, Recorded.encode(body))
        }
    }

    /// What the server answers on any other API route for a session it ended or an account it
    /// does not let in. The deletion routes answer in every standing (`admission: .anyStanding`).
    private func refusal(_ request: ServedRequest, _ current: State) -> ServedResponse? {
        guard request.path.hasPrefix("/api/") else {
            return nil
        }
        if current.sessionEnded {
            return .json(401, Recorded.data("rooms-list-pending-401"))
        }
        switch current.standing {
        case .active: return nil
        case .pending: return .json(401, Recorded.data("rooms-list-pending-401"))
        case .suspended: return .json(403, Self.suspendedBody)
        }
    }

    private func home(_ request: ServedRequest, _ current: State) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("GET", "/api/chat/conversations"):
            switch current.home {
            case .unavailable: return .json(503, Self.unavailableBody)
            case .offline: return .drop
            case .personalThread:
                return .json(200, Recorded.encode(["conversations": [personalRow(current)], "total": 1]))
            case .rooms:
                let rows = [personalRow(current), openedRoomRow(current), otherRoomRow(current)]
                return .json(200, Recorded.encode(["conversations": rows, "total": rows.count]))
            }
        case ("GET", "/api/chat/personal"):
            return .json(200, Recorded.encode(["conversation": personalRow(current)]))
        case ("GET", "/api/chat/conversations/\(Self.personalID)/messages"):
            return .json(200, Recorded.data("conversation-messages-after-send"))
        case ("POST", let path) where path.hasSuffix("/read"):
            let id = path.split(separator: "/").dropLast().last.map(String.init) ?? ""
            state.withLock { $0.unread[id] = 0 }
            return .noContent
        default:
            return nil
        }
    }

    private func room(_ request: ServedRequest) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("GET", "/api/chat/conversations/\(Self.openedRoomID)/messages"):
            return .json(200, Recorded.data("coach.group-messages-after-send"))
        case ("GET", "/api/chat/conversations/\(Self.otherRoomID)/messages"):
            return .json(200, Recorded.data("conversation-messages"))
        case ("GET", "/api/chat/groups/\(Self.openedRoomGroupID)/transcript"):
            return .json(200, Recorded.encode(Self.openedRoomTranscript()))
        case ("GET", "/api/groups/\(Self.openedRoomGroupID)"):
            return .json(200, Recorded.data("coach.group"))
        default:
            return nil
        }
    }

    /// The hosted page sends the person back with a code for the `state` the app sent.
    private func callback(state: String) -> String {
        var components = URLComponents()
        components.scheme = "dravr"
        components.host = "auth"
        components.path = "/callback"
        components.queryItems = [
            URLQueryItem(name: "code", value: "scripted-code"), URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "iss", value: issuer),
        ]
        return components.string ?? ""
    }
}

// MARK: - Recorded bodies

extension ScriptedAthlete {
    static let accessToken = "scripted-access"
    static let refreshToken = "scripted-refresh"
    /// The live server's refusal of a refresh token it no longer honours (the live suite's capture).
    static let invalidGrant = #"{"error":"invalid_grant","error_description":"Invalid or expired refresh token"}"#
    /// The 403 of an account that is not let in, in the envelope the pending capture shows, with the
    /// server's `AccountSuspended` code and message (`crates/pierre-core/src/errors/mod.rs`).
    static var suspendedBody: Data {
        var body = Recorded.object("session-pending-403")
        body["code"] = "AccountSuspended"
        body["message"] = "Account has been suspended"
        return Recorded.encode(body)
    }
    /// A 503 in the server's error envelope, with the code and message a down store answers.
    static var unavailableBody: Data {
        var body = Recorded.object("session-pending-403")
        body["code"] = "ResourceUnavailable"
        body["message"] = "The resource is temporarily unavailable"
        return Recorded.encode(body)
    }

    static let personalID = "e9a9701c-8479-4b28-ba1c-c319e996214f"
    static let openedRoomID = "de19f551-e5a0-4ad2-8786-83ed4beeaafd"
    static let openedRoomGroupID = "e7eafbe0-daf2-5cda-bc43-55e8fd75afeb"
    static let otherRoomID = "40cb5428-1e49-4a1c-b8f8-8c5958f4a51b"

    /// The recorded user with the scripted name and email, in `status`.
    static func user(status: String) -> [String: Any] {
        var user = (Recorded.object("session-active")["user"] as? [String: Any]) ?? [:]
        user["display_name"] = displayName
        user["email"] = email
        user["manages_roster"] = false
        user["user_status"] = status
        user["activation"] = status == "pending" ? "review" : "active"
        return user
    }

    /// The recorded token response of a pending account, for an account in `standing`.
    private func tokens(_ standing: Standing) -> [String: Any] {
        var body = Recorded.object("token-response-pending")
        body["access_token"] = Self.accessToken
        body["refresh_token"] = Self.refreshToken
        body["user"] = Self.user(status: standing == .pending ? "pending" : "active")
        return body
    }

    /// A row of the athlete's recorded rooms list with the unread count the test holds.
    private func row(_ capture: String, id: String, _ current: State, updatedAt: String) -> [String: Any] {
        let rows = Recorded.object(capture)["conversations"] as? [[String: Any]] ?? []
        var row = rows.first { $0["id"] as? String == id } ?? [:]
        row["unread_count"] = current.unread[id] ?? 0
        row["updated_at"] = updatedAt
        return row
    }

    /// The personal thread, the newest row.
    private func personalRow(_ current: State) -> [String: Any] {
        row("athlete.rooms-list-after", id: Self.personalID, current, updatedAt: "2026-11-28T10:05:00+00:00")
    }

    /// The group room the tests open, second: its last message is the coach's correction.
    private func openedRoomRow(_ current: State) -> [String: Any] {
        var room = row("coach.rooms-list-after", id: Self.openedRoomID, current, updatedAt: "2026-11-28T10:00:00+00:00")
        room["last_message"] = [
            "preview": Self.correction, "role": "assistant", "created_at": "2026-11-28T10:00:00+00:00",
        ]
        return room
    }

    /// A quiet group room, the oldest row, with nothing said in it yet.
    private func otherRoomRow(_ current: State) -> [String: Any] {
        row("athlete.rooms-list-after", id: Self.otherRoomID, current, updatedAt: "2026-11-28T09:57:43+00:00")
    }

    /// The group's recorded transcript, then the coach's correction of the athlete's own reply.
    private static func openedRoomTranscript() -> [String: Any] {
        var transcript = Recorded.object("coach.group-transcript-after-send")
        var entries = transcript["entries"] as? [[String: Any]] ?? []
        guard let reply = entries.last(where: { $0["own"] as? Bool == true && $0["speaker"] as? String == "coach" })
        else {
            return transcript
        }
        entries.append([
            "id": "c0a80000-0000-4000-8000-00000000c0e1", "speaker": "correction", "withheld": false, "own": true,
            "author_user_id": reply["author_user_id"] ?? NSNull(),
            "author_display_name": reply["author_display_name"] ?? NSNull(),
            "content": correction, "message_id": NSNull(),
            "corrects": [
                "entry_id": reply["id"] ?? "", "message_id": reply["message_id"] ?? NSNull(),
                "excerpt": reply["content"] ?? "",
            ],
            "corrector": ["user_id": "81114cf4-34b0-4f66-96ad-349720a05f12", "display_name": "Coach Home"],
            "created_at": "2026-11-28T10:00:00+00:00",
        ])
        transcript["entries"] = entries
        return transcript
    }
}
