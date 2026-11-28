// ABOUTME: The settings routes for what Dravr sends unprompted: notification preferences, check-in, morning brief.
// ABOUTME: Paths follow dravr-platform `pierre-routes-groups/src/notifications.rs`, `routes/check_in.rs`, `routes/coach_brief.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

private struct CheckInUpdate: Encodable {
    let cadence: CheckInCadence
}

/// The routes that set when and whether Dravr speaks first.
///
/// Routines fire on whole hours (ADR-036). The check-in's hour is the server's; the brief's is
/// the coach's to move, between 5 and 23.
public struct RoutineEndpoints: Sendable {
    private enum Path {
        static let notificationPreferences = "/api/notifications/preferences"
        static let checkIn = "/api/me/check-in"
        static let coachBrief = "/api/coach/brief"
    }

    private let session: SessionManager

    /// Creates the routes over the signed-in session.
    public init(session: SessionManager) {
        self.session = session
    }

    /// Reads the categories the person changed (`GET /api/notifications/preferences`).
    ///
    /// - Throws: ``AccountError``.
    public func notificationPreferences() async throws(AccountError) -> NotificationPreferences {
        try await Wire.read(
            NotificationPreferences.self, APIRequest(.get, Path.notificationPreferences), admission: .activeOnly,
            through: session)
    }

    /// Stores one category's preference and returns the stored row
    /// (`PUT /api/notifications/preferences`).
    ///
    /// The server replaces the whole row: a member left `nil` is omitted from the body, which the
    /// server's upsert stores as no value, so pass the whole row and not only what changed.
    ///
    /// - Throws: ``AccountError``. A `maxPerDay` outside 0...1000 is a 400.
    public func setNotificationPreference(
        _ preference: NotificationPreference
    ) async throws(AccountError) -> NotificationPreference {
        let request = APIRequest(.put, Path.notificationPreferences, body: try Wire.body(preference))
        return try await Wire.read(NotificationPreference.self, request, admission: .activeOnly, through: session)
    }

    /// Reads the check-in routine (`GET /api/me/check-in`).
    ///
    /// - Throws: ``AccountError``.
    public func checkIn() async throws(AccountError) -> CheckInPreference {
        try await Wire.read(
            CheckInPreference.self, APIRequest(.get, Path.checkIn), admission: .activeOnly, through: session)
    }

    /// Sets the check-in cadence and returns the routine as stored (`PUT /api/me/check-in`).
    ///
    /// - Throws: ``AccountError``.
    public func setCheckInCadence(_ cadence: CheckInCadence) async throws(AccountError) -> CheckInPreference {
        let request = APIRequest(.put, Path.checkIn, body: try Wire.body(CheckInUpdate(cadence: cadence)))
        return try await Wire.read(CheckInPreference.self, request, admission: .activeOnly, through: session)
    }

    /// Reads the coach's morning brief (`GET /api/coach/brief`).
    ///
    /// - Throws: ``AccountError``; a 403 for someone who coaches no one.
    public func coachBrief() async throws(AccountError) -> CoachBrief {
        try await Wire.read(
            CoachBrief.self, APIRequest(.get, Path.coachBrief), admission: .activeOnly, through: session)
    }

    /// Changes the coach's morning brief and returns it as stored (`PUT /api/coach/brief`).
    ///
    /// - Throws: ``AccountError``; a 400 for an hour outside 5...23.
    public func changeCoachBrief(_ change: CoachBriefChange) async throws(AccountError) -> CoachBrief {
        let request = APIRequest(.put, Path.coachBrief, body: try Wire.body(change))
        return try await Wire.read(CoachBrief.self, request, admission: .activeOnly, through: session)
    }
}
