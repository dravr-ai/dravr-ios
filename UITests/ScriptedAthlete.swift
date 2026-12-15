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
        /// Owes a first acceptance of the Terms and Privacy Policy: the user says so, every other
        /// API route answers 403 `LegalAcceptanceRequired`, and an acceptance makes it active.
        case legalOutstanding
        /// Owes new versions of the Terms and Privacy Policy in their notice period: the user says
        /// so and every route answers, as for an active account.
        case legalNotice
        /// Existed before the Terms were required and never accepted: asked, never refused, with
        /// no day to meet. The user says so and every route answers, as for an active account.
        case legalAsked
    }

    /// How `GET /api/chat/conversations` answers.
    ///
    /// The athlete is a member of the coached group `GET /api/groups/mine` lists. Except in
    /// ``unfiledRoom``, the list holds their room in it archived, as a `/reset` leaves one: the app
    /// opens no room for a group it holds a row of, and home keeps the rows each test reads.
    enum HomeAnswer: Sendable {
        /// The personal thread alone, which home opens as its root.
        case personalThread
        /// The personal thread and two group rooms, which home lists.
        case rooms
        /// The personal thread alone, and no row for the coached group until the app opens the
        /// athlete's room in it (`POST /api/chat/groups/{id}/room`); the list then holds it too.
        case unfiledRoom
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
        /// Whether the app opened the athlete's room in the coached group.
        var filedRoom = false
        /// Where the Strava card stands.
        var strava = StravaCard.connected
        /// Whether the sign-in catalogue names the providers' pages (``offerProviderPage()``).
        var providerPage = false
    }

    /// Where the athlete's Strava card stands.
    enum StravaCard: Sendable {
        /// Connected and healthy, as recorded.
        case connected
        /// Its connection died: the card asks for a reconnect, an authorization seat is free, and
        /// the sign-in service is down, so the sign-in cannot complete.
        case needsReconnect
        /// The authorization the reconnect fell back to went through.
        case reauthorized
    }

    private let state: Mutex<State>
    let issuer: String
    /// The check-in's routes and what the athlete answered on them.
    let checkIn = ScriptedCheckIn(conversationID: ScriptedAthlete.personalID)
    /// The APNs device routes, which sign-in and sign-out reach.
    let push = ScriptedPush()
    /// The coach relationship's one-time notices and the answers given to them.
    let coachNotices = ScriptedCoachNotices()
    /// The session's token lifetime: a lapsed access token, a refused refresh.
    let tokenLifetime = ScriptedTokens()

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

    /// Makes the Strava card ask for a reconnect while the sign-in service is down.
    func breakStrava() {
        state.withLock { $0.strava = .needsReconnect }
    }

    /// Makes the sign-in catalogue name Garmin's and Strava's own pages, served by this server
    /// (``ScriptedAthlete/providerPagePath``), as the deployed catalogue names Garmin's.
    func offerProviderPage() {
        state.withLock { $0.providerPage = true }
    }

    /// Whether the sign-in catalogue names the providers' pages.
    var offersProviderPage: Bool {
        state.withLock { $0.providerPage }
    }

    /// Where the Strava card stands now.
    var stravaCard: StravaCard {
        state.withLock { $0.strava }
    }

    /// Records that Strava's authorization went through.
    func reauthorizeStrava() {
        state.withLock { $0.strava = .reauthorized }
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
        if let acceptance = legalAcceptance(request) {
            return acceptance
        }
        if let refusal = refusal(request, current) {
            return refusal
        }
        if request.method == "GET", request.path == "/api/chat/conversations/\(Self.personalID)/messages",
            let thread = threadWithCheckInCard()
        {
            return thread
        }
        return checkIn.answer(request) ?? push.answer(request) ?? home(request, current) ?? room(request) ?? settings(
            request)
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

    /// A code redeemed, or a refresh token renewed. A refresh after the session ended is refused,
    /// and so is one for a suspended account or one denied the grant, naming why; the suspended
    /// account's refresh token stays good, as the server keeps it.
    private func token(_ request: ServedRequest, _ current: State) -> ServedResponse {
        let refreshing = request.text.contains("grant_type=refresh_token")
        if refreshing {
            if current.sessionEnded {
                return .json(400, Data(Self.invalidGrant.utf8))
            }
            if let refusal = tokenLifetime.refusal {
                return .json(400, refusal)
            }
            if current.standing == .suspended {
                return .json(400, ScriptedTokens.accessDenied(reason: "account_suspended"))
            }
            tokenLifetime.renewed()
        } else {
            // A new sign-in is a new session, whatever became of the one before.
            state.withLock { $0.sessionEnded = false }
            tokenLifetime.signedIn()
        }
        return .json(200, Recorded.encode(tokens(current.standing)))
    }

    /// The session read, as the account's standing answers it.
    private func sessionRead(_ current: State) -> ServedResponse {
        if current.sessionEnded || tokenLifetime.accessLapsed {
            return .json(401, Recorded.data("rooms-list-pending-401"))
        }
        switch current.standing {
        case .pending:
            return .json(403, Recorded.data("session-pending-403"))
        case .suspended:
            return .json(403, Self.suspendedBody)
        case .active, .legalOutstanding, .legalNotice, .legalAsked:
            var body = Recorded.object("session-active")
            body["user"] = Self.user(for: current.standing)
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
        if current.sessionEnded || tokenLifetime.accessLapsed {
            return .json(401, Recorded.data("rooms-list-pending-401"))
        }
        switch current.standing {
        case .active, .legalNotice, .legalAsked: return nil
        case .pending: return .json(401, Recorded.data("rooms-list-pending-401"))
        case .suspended: return .json(403, Self.suspendedBody)
        case .legalOutstanding: return .json(403, Self.legalRefusalBody)
        }
    }

    private func home(_ request: ServedRequest, _ current: State) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("GET", "/api/chat/conversations"):
            return list(current)
        case ("POST", "/api/chat/groups/\(Self.coachedGroupID)/room"):
            // Opened now the first time, held after: 201, then 200, as the server answers.
            let opened = state.withLock { state in
                defer { state.filedRoom = true }
                return !state.filedRoom
            }
            return .json(opened ? 201 : 200, Recorded.encode(Self.coachedRoom()))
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

    /// Home's list, as `GET /api/chat/conversations` answers it in the test's ``HomeAnswer``.
    private func list(_ current: State) -> ServedResponse {
        switch current.home {
        case .unavailable: return .json(503, Self.unavailableBody)
        case .offline: return .drop
        case .personalThread:
            let rows = [personalRow(current), coachedRoomRow(current, archived: true)]
            return .json(200, Recorded.encode(["conversations": rows, "total": rows.count]))
        case .rooms:
            let rows = [
                personalRow(current), openedRoomRow(current), otherRoomRow(current),
                coachedRoomRow(current, archived: true),
            ]
            return .json(200, Recorded.encode(["conversations": rows, "total": rows.count]))
        case .unfiledRoom:
            let rows =
                [personalRow(current)] + (current.filedRoom ? [coachedRoomRow(current, archived: false)] : [])
            return .json(200, Recorded.encode(["conversations": rows, "total": rows.count]))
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
