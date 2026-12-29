// ABOUTME: The routes of a coach's desk: the morning digest, a decision, the roster, an athlete opened, the unread.
// ABOUTME: Paths follow dravr-platform `routes/coach_brief.rs`, `routes/coach_roster.rs`, `routes/coach_unread.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
import Foundation

/// The reads and writes of the coach's day and roster. Each refuses with 403 a person who coaches no
/// active group, which is how the shell learns that an account is not a coach's.
public struct CoachDeskEndpoints: Sendable {
    private enum Path {
        static let digest = "/api/coach/brief/digest"
        static let decisions = "/api/coach/brief/decisions"
        static let opened = "/api/coach/brief/opened"
        static let roster = "/api/coach/roster"
        static let unread = "/api/coach/unread"
        static let dismiss = "/api/coach/attention/dismiss"
        static let restore = "/api/coach/attention/restore"
    }

    private enum Query {
        static let offset = "offset"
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
    /// - Parameters:
    ///   - call: « Valider » or « Garder ».
    ///   - athleteUserID: the athlete whose proposal it is.
    ///   - proposal: the version of the proposal the call is on, as a decision push named it
    ///     (`dravr.proposal`); `nil` decides the one waiting, as the app's own buttons do.
    /// - Returns: the decision as it landed, with the digest after it.
    /// - Throws: ``AccountError``: 404 `nothing_pending` when nothing waits on the coach for the
    ///   athlete any more, 403 `not_coached` when the coach may no longer act for them, 409
    ///   `plan_publish_conflict` when the athlete's plan moved under the draft (nothing was
    ///   published), 409 `proposal_changed` when `proposal` is no longer the version waiting.
    public func decide(
        _ call: DigestCall, for athleteUserID: String, proposal: String? = nil
    ) async throws(AccountError) -> DigestDecisionOutcome {
        let body = try Wire.body(
            DigestDecisionRequest(athleteUserID: athleteUserID, decision: call, proposal: proposal))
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

    /// Reads one page of the roster, of the server's own page size.
    ///
    /// - Parameter offset: the first athlete of the page, in roster order.
    /// - Returns: the page, with the offset of the next one.
    /// - Throws: ``AccountError``; 403 for a person who coaches no one.
    public func roster(offset: Int) async throws(AccountError) -> RosterPage {
        let query = [FormField(Query.offset, String(offset))]
        return try await Wire.read(
            RosterPage.self, APIRequest(.get, Path.roster, query: query), admission: .activeOnly, through: session)
    }

    /// Marks one reason of an athlete's row handled, for the signal it was raised on.
    ///
    /// - Returns: when the server recorded it.
    /// - Throws: ``AccountError``; 404 for an athlete who left the coach's roster.
    func dismiss(_ reason: AttentionReason, of athleteUserID: String) async throws(AccountError) -> Date {
        let body = try Wire.body(
            DismissAttentionRequest(
                athleteUserID: athleteUserID, reasonID: reason.id, fingerprint: reason.fingerprint))
        let answer = try await Wire.read(
            DismissedAttention.self, APIRequest(.post, Path.dismiss, body: body), admission: .activeOnly,
            through: session)
        return answer.dismissedAt
    }

    /// Puts a reason marked handled back in front of the coach.
    ///
    /// - Throws: ``AccountError``.
    func restore(_ reasonID: String, of athleteUserID: String) async throws(AccountError) {
        let body = try Wire.body(RestoreAttentionRequest(athleteUserID: athleteUserID, reasonID: reasonID))
        try await Wire.perform(APIRequest(.post, Path.restore, body: body), admission: .activeOnly, through: session)
    }

    /// Reads which athletes have room words the coach has not read: the dots of the roster.
    ///
    /// - Throws: ``AccountError``; 403 for a person who coaches no one.
    public func unread() async throws(AccountError) -> CoachUnread {
        try await Wire.read(CoachUnread.self, APIRequest(.get, Path.unread), admission: .activeOnly, through: session)
    }
}

/// The body of `POST /api/coach/brief/opened`.
private struct OpenedAthlete: Encodable, Sendable {
    let athleteUserID: String

    enum CodingKeys: String, CodingKey {
        case athleteUserID = "athlete_user_id"
    }
}
