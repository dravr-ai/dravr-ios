// ABOUTME: The network boundary of the athlete's edits to their own plan: read it, move, rewrite, restore and remove a session.
// ABOUTME: OwnPlanClient is the live conformance; each write lands on the live plan at once and answers with the plan after it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// Reads and edits the athlete's own live plan.
///
/// Every write names the session as the athlete saw it. When the plan changed since, the server
/// writes nothing and answers 409 `session_moved`.
public protocol OwnPlanEditing: Sendable {
    /// Reads the plan.
    ///
    /// - Throws: ``APIError``. No plan is not an error: ``OwnPlan/live`` is `nil`.
    func ownPlan() async throws(APIError) -> OwnPlan

    /// Moves a session to another date, after the entries that date holds.
    ///
    /// - Throws: ``APIError``; 422 `past_date`, `date_full` or `same_date`.
    func move(_ session: SessionReference, to date: CivilDate, from origin: MoveOrigin)
        async throws(APIError) -> OwnPlan

    /// Writes a session by hand over the one named.
    ///
    /// - Throws: ``APIError``; 400 `invalid_session`.
    func write(_ day: HandWrittenDay, over session: SessionReference) async throws(APIError) -> OwnPlan

    /// Puts a session back as it stood before the athlete's first edit of it.
    ///
    /// - Throws: ``APIError``; 422 `nothing_to_restore`.
    func restore(_ session: SessionReference) async throws(APIError) -> OwnPlan

    /// Removes a session from a date that holds others.
    ///
    /// - Throws: ``APIError``; 422 `last_session` for a date's only entry.
    func remove(_ session: SessionReference) async throws(APIError) -> OwnPlan
}

/// The own-plan routes, `crates/pierre-server/src/routes/chat/own_plan_days.rs` in dravr-platform.
public enum OwnPlanEndpoints {
    private static let planPath = "/api/me/plan"
    private static let localeField = "locale"

    /// `GET /api/me/plan`, its labels in `locale`.
    public static func ownPlan(locale: String?) -> APIRequest {
        APIRequest(.get, planPath, query: localeQuery(locale))
    }

    /// `POST /api/me/plan/days/{date}/{n}/move`.
    public static func move(
        _ session: SessionReference, to date: CivilDate, from origin: MoveOrigin, locale: String?
    ) throws(APIError) -> APIRequest {
        APIRequest(
            .post, path(session, "move"), query: localeQuery(locale),
            body: try .json(encoding: MoveBody(expect: Expect(session), toDate: date.description, origin: origin)))
    }

    /// `PUT /api/me/plan/days/{date}/{n}/session`.
    public static func write(
        _ day: HandWrittenDay, over session: SessionReference, locale: String?
    ) throws(APIError) -> APIRequest {
        APIRequest(
            .put, path(session, "session"), query: localeQuery(locale),
            body: try .json(encoding: WriteBody(expect: Expect(session), day: day)))
    }

    /// `POST /api/me/plan/days/{date}/{n}/restore`.
    public static func restore(_ session: SessionReference, locale: String?) throws(APIError) -> APIRequest {
        try naming(session, "restore", locale: locale)
    }

    /// `POST /api/me/plan/days/{date}/{n}/remove`.
    public static func remove(_ session: SessionReference, locale: String?) throws(APIError) -> APIRequest {
        try naming(session, "remove", locale: locale)
    }

    private static func naming(
        _ session: SessionReference, _ action: String, locale: String?
    ) throws(APIError) -> APIRequest {
        APIRequest(
            .post, path(session, action), query: localeQuery(locale),
            body: try .json(encoding: NameBody(expect: Expect(session))))
    }

    private static func path(_ session: SessionReference, _ action: String) -> String {
        "\(planPath)/days/\(session.address.date.text)/\(session.address.position)/\(action)"
    }

    private static func localeQuery(_ locale: String?) -> [FormField] {
        locale.map { [FormField(localeField, $0)] } ?? []
    }
}

/// The session as the athlete saw it, as each write's body names it.
private struct Expect: Encodable {
    let sport: String
    let workout: String

    init(_ session: SessionReference) {
        sport = session.sport
        workout = session.workout
    }
}

private struct NameBody: Encodable {
    let expect: Expect
}

private struct WriteBody: Encodable {
    let expect: Expect
    let day: HandWrittenDay
}

private struct MoveBody: Encodable {
    let expect: Expect
    let toDate: String
    let origin: MoveOrigin

    enum CodingKeys: String, CodingKey {
        case expect
        case toDate = "to_date"
        case origin
    }
}

/// ``OwnPlanEditing`` over the signed-in session.
///
/// ```swift
/// let plan = OwnPlanClient(session: session, locale: clientLocale.uiLocale)
/// let after = try await plan.move(SessionReference(day), to: friday, from: .sheet)
/// ```
public struct OwnPlanClient: OwnPlanEditing {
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

    /// Reads the plan.
    public func ownPlan() async throws(APIError) -> OwnPlan {
        try await answer(OwnPlanEndpoints.ownPlan(locale: locale))
    }

    /// Moves a session.
    public func move(_ session: SessionReference, to date: CivilDate, from origin: MoveOrigin)
        async throws(APIError) -> OwnPlan
    {
        try await answer(try OwnPlanEndpoints.move(session, to: date, from: origin, locale: locale))
    }

    /// Writes a session by hand.
    public func write(_ day: HandWrittenDay, over session: SessionReference) async throws(APIError) -> OwnPlan {
        try await answer(try OwnPlanEndpoints.write(day, over: session, locale: locale))
    }

    /// Puts a session back.
    public func restore(_ session: SessionReference) async throws(APIError) -> OwnPlan {
        try await answer(try OwnPlanEndpoints.restore(session, locale: locale))
    }

    /// Removes a session.
    public func remove(_ session: SessionReference) async throws(APIError) -> OwnPlan {
        try await answer(try OwnPlanEndpoints.remove(session, locale: locale))
    }

    private func answer(_ request: APIRequest) async throws(APIError) -> OwnPlan {
        try await session.send(request).decode(OwnPlan.self)
    }
}
