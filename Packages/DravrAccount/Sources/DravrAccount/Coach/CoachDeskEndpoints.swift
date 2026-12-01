// ABOUTME: The routes of a coach's desk: the morning digest, a decision on one proposal, the roster, an athlete opened.
// ABOUTME: Paths follow dravr-platform `crates/pierre-server/src/routes/coach_brief.rs` and `coach_roster.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// The reads and writes of the coach's two tabs. Each refuses with 403 a person who coaches no
/// active group, which is how the shell learns that an account is not a coach's.
public struct CoachDeskEndpoints: Sendable {
    private enum Path {
        static let digest = "/api/coach/brief/digest"
        static let decisions = "/api/coach/brief/decisions"
        static let opened = "/api/coach/brief/opened"
        static let roster = "/api/coach/roster"
    }

    private enum Query {
        static let offset = "offset"
        static let limit = "limit"
    }

    private let session: SessionManager

    /// Creates the routes over the signed-in session.
    public init(session: SessionManager) {
        self.session = session
    }

    /// Reads the digest as it stands now, in the coach's language.
    ///
    /// - Throws: ``AccountError``; 403 for a person who coaches no one.
    public func digest() async throws(AccountError) -> CoachDigest {
        try await Wire.read(CoachDigest.self, APIRequest(.get, Path.digest), admission: .activeOnly, through: session)
    }

    /// Sends the coach's call on one athlete's proposal and returns what it did.
    ///
    /// - Throws: ``AccountError``: 404 `nothing_pending` when nothing waits on the coach for the
    ///   athlete any more, 403 `not_coached` when the coach may no longer act for them, 409 when
    ///   the athlete's plan moved under the draft (nothing was published).
    public func decide(_ call: DigestCall, for athleteUserID: String) async throws(AccountError)
        -> DigestDecisionOutcome
    {
        let body = try Wire.body(DigestDecisionRequest(athleteUserID: athleteUserID, decision: call))
        return try await Wire.read(
            DigestDecisionOutcome.self, APIRequest(.post, Path.decisions, body: body), admission: .activeOnly,
            through: session)
    }

    /// Tells the server the coach opened an athlete, which counts as acting on that athlete's
    /// item of the morning brief when a brief in the last day listed them. Answered 204 either way.
    ///
    /// - Throws: ``AccountError``.
    public func opened(_ athleteUserID: String) async throws(AccountError) {
        let body = try Wire.body(OpenedAthlete(athleteUserID: athleteUserID))
        try await Wire.perform(APIRequest(.post, Path.opened, body: body), admission: .activeOnly, through: session)
    }

    /// Reads one page of the roster.
    ///
    /// - Parameters:
    ///   - offset: the first athlete of the page, in roster order.
    ///   - limit: how many athletes the page holds; `nil` leaves the server's own page size.
    /// - Returns: the page, with the offset of the next one.
    /// - Throws: ``AccountError``; 403 for a person who coaches no one.
    public func roster(offset: Int, limit: Int? = nil) async throws(AccountError) -> RosterPage {
        var query = [FormField(Query.offset, String(offset))]
        if let limit {
            query.append(FormField(Query.limit, String(limit)))
        }
        return try await Wire.read(
            RosterPage.self, APIRequest(.get, Path.roster, query: query), admission: .activeOnly, through: session)
    }
}

/// The body of `POST /api/coach/brief/opened`.
private struct OpenedAthlete: Encodable, Sendable {
    let athleteUserID: String

    enum CodingKeys: String, CodingKey {
        case athleteUserID = "athlete_user_id"
    }
}
