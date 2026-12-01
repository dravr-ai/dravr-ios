// ABOUTME: The network boundary of the plan domain: reading the athlete's season and their days.
// ABOUTME: PlanClient is the live conformance, sending both reads through the signed-in session.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// Reads the athlete's plan from the server.
///
/// DravrPlan is the plan domain layer. It depends on DravrAPI (requests, the session),
/// DravrFoundation (logging) and DravrStrings (the catalogue's words), and is used by the screens,
/// the widgets and the watch app that show the plan. It holds models, the two reads, what is
/// derived from them and the words they are shown in; it has no UI.
public protocol PlanReading: Sendable {
    /// Reads the athlete's active season and the weeks worth showing today.
    ///
    /// - Throws: ``APIError``. A missing plan is not an error: the answer's `plan` is `nil`.
    func trainingPlan() async throws(APIError) -> TrainingPlanResponse

    /// Reads the athlete's days in `span`: the plan's entries and the recorded workouts.
    ///
    /// - Throws: ``APIError``.
    func calendar(_ span: CalendarSpan) async throws(APIError) -> CalendarResponse

    /// Reads the athlete's Today: the day the server says to show, with its sessions, its timeline
    /// and the sync state.
    ///
    /// - Parameter ifNoneMatch: the entity tag of the answer held, so the server can say that it
    ///   is still current.
    /// - Returns: the day held fresh with its entity tag, or ``TodayAnswer/unchanged`` on a 304.
    /// - Throws: ``APIError``.
    func today(ifNoneMatch: String?) async throws(APIError) -> TodayAnswer
}

/// What a read of Today answers: the day, or that the day held is still current.
public enum TodayAnswer: Equatable, Sendable {
    /// The athlete's Today, with the entity tag to hold it by.
    case fresh(TodayResponse, entityTag: String?)
    /// The answer the caller holds is still current (`304 Not Modified`).
    case unchanged
}

/// ``PlanReading`` over the signed-in session.
///
/// ```swift
/// let plans = PlanClient(session: session, locale: clientLocale.uiLocale)
/// let week = try await plans.calendar(.week(containing: today))
/// ```
public struct PlanClient: PlanReading {
    private let session: SessionManager
    private let locale: String?

    /// Creates the client.
    ///
    /// - Parameters:
    ///   - session: the owner of the session, which adds the token and renews it.
    ///   - locale: the language the app is displayed in (`ClientLocale.uiLocale`), so the labels
    ///     the server words are in the language of the screen around them.
    public init(session: SessionManager, locale: String?) {
        self.session = session
        self.locale = locale
    }

    /// Reads the athlete's active season and the weeks worth showing today.
    public func trainingPlan() async throws(APIError) -> TrainingPlanResponse {
        try await session.send(PlanEndpoints.trainingPlan(locale: locale)).decode(TrainingPlanResponse.self)
    }

    /// Reads the athlete's days in `span`.
    public func calendar(_ span: CalendarSpan) async throws(APIError) -> CalendarResponse {
        try await session.send(PlanEndpoints.calendar(span, locale: locale)).decode(CalendarResponse.self)
    }

    /// Reads the athlete's Today, revalidating the answer held.
    public func today(ifNoneMatch: String?) async throws(APIError) -> TodayAnswer {
        let response = try await session.send(PlanEndpoints.today(locale: locale, ifNoneMatch: ifNoneMatch))
        if response.isNotModified {
            return .unchanged
        }
        return .fresh(try response.decode(TodayResponse.self), entityTag: response.entityTag)
    }
}
