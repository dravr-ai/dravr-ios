// ABOUTME: The network boundary of a coach's draft of an athlete's plan: read it, publish it, put a date back to the live plan.
// ABOUTME: PlanDraftClient is the live conformance over the subject-plan routes of a coach's thread about one athlete.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// Reads and decides a coach's draft of the athlete their thread is about.
///
/// Every call names the coach's own thread about the athlete (the work thread a room's private
/// lane reads): the server re-runs the coaching gates on each request, so a consent the athlete
/// withdrew refuses the next one.
public protocol PlanDrafting: Sendable {
    /// Reads the athlete's live plan, the coach's draft over it and the dates it changes.
    ///
    /// - Throws: ``APIError``; 403 `coach_sharing_revoked` once the athlete stopped sharing.
    func subjectPlan(conversationID: String) async throws(APIError) -> SubjectPlan

    /// Publishes the coach's draft as the athlete's live plan; the server tells the athlete.
    ///
    /// - Parameters:
    ///   - conversationID: the coach's thread about the athlete.
    ///   - overwrite: publish over the weeks the athlete changed since the draft began.
    /// - Returns: what the publish did to the athlete's calendar.
    /// - Throws: ``APIError``; 409 when the athlete's plan moved under the draft and `overwrite`
    ///   is false (nothing is written), 404 `no_draft` when the coach holds none.
    func publish(conversationID: String, overwrite: Bool) async throws(APIError) -> PublishedDraft

    /// Puts the live plan's entries back on `date` of the coach's draft, whole.
    ///
    /// - Returns: the read as it stands after the write.
    /// - Throws: ``APIError``.
    func revert(conversationID: String, date: CivilDate) async throws(APIError) -> SubjectPlan
}

/// The subject-plan routes, `crates/pierre-server/src/routes/chat/subject_plan.rs` and
/// `subject_session.rs` in dravr-platform.
public enum PlanDraftEndpoints {
    private static let localeField = "locale"

    /// `GET /api/chat/conversations/{id}/subject-plan`, its labels in `locale`.
    public static func subjectPlan(conversationID: String, locale: String?) -> APIRequest {
        APIRequest(.get, base(conversationID), query: localeQuery(locale))
    }

    /// `POST /api/chat/conversations/{id}/subject-plan/publish`.
    ///
    /// - Throws: ``APIError/encoding(type:)`` when the body cannot be written.
    public static func publish(conversationID: String, overwrite: Bool) throws(APIError) -> APIRequest {
        APIRequest(
            .post, "\(base(conversationID))/publish",
            body: try .json(encoding: PublishRequest(overwriteAthleteChanges: overwrite)))
    }

    /// `POST /api/chat/conversations/{id}/subject-plan/draft/dates/{date}/revert`, no body.
    public static func revert(conversationID: String, date: CivilDate, locale: String?) -> APIRequest {
        APIRequest(.post, "\(base(conversationID))/draft/dates/\(date)/revert", query: localeQuery(locale))
    }

    private static func base(_ conversationID: String) -> String {
        "/api/chat/conversations/\(conversationID)/subject-plan"
    }

    private static func localeQuery(_ locale: String?) -> [FormField] {
        locale.map { [FormField(localeField, $0)] } ?? []
    }
}

/// The publish body.
private struct PublishRequest: Encodable {
    let overwriteAthleteChanges: Bool

    enum CodingKeys: String, CodingKey {
        case overwriteAthleteChanges = "overwrite_athlete_changes"
    }
}

/// ``PlanDrafting`` over the signed-in session.
///
/// ```swift
/// let drafts = PlanDraftClient(session: session, locale: clientLocale.uiLocale)
/// let read = try await drafts.subjectPlan(conversationID: workThreadID)
/// ```
public struct PlanDraftClient: PlanDrafting {
    private let session: SessionManager
    private let locale: String?

    /// Creates the client.
    ///
    /// - Parameters:
    ///   - session: the owner of the session, which adds the token and renews it.
    ///   - locale: the language the app is displayed in, so the plan's labels match the screen.
    public init(session: SessionManager, locale: String?) {
        self.session = session
        self.locale = locale
    }

    /// Reads the athlete's plan and the coach's draft over it.
    public func subjectPlan(conversationID: String) async throws(APIError) -> SubjectPlan {
        try await session.send(PlanDraftEndpoints.subjectPlan(conversationID: conversationID, locale: locale))
            .decode(SubjectPlan.self)
    }

    /// Publishes the coach's draft.
    public func publish(conversationID: String, overwrite: Bool) async throws(APIError) -> PublishedDraft {
        try await session.send(try PlanDraftEndpoints.publish(conversationID: conversationID, overwrite: overwrite))
            .decode(PublishedDraft.self)
    }

    /// Puts the live plan back on one date of the draft.
    public func revert(conversationID: String, date: CivilDate) async throws(APIError) -> SubjectPlan {
        try await session.send(PlanDraftEndpoints.revert(conversationID: conversationID, date: date, locale: locale))
            .decode(SubjectPlan.self)
    }
}
