// ABOUTME: The settings routes for what Dravr sends unprompted: notification preferences and door, check-in, brief.
// ABOUTME: Paths follow dravr-platform `pierre-routes-groups/src/notifications.rs`, `routes/check_in.rs`, `routes/coach_brief.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

private struct CheckInUpdate: Encodable {
    let cadence: CheckInCadence
    /// Left out, the hour stays as it was.
    let localHour: Int?

    private enum CodingKeys: String, CodingKey {
        case cadence
        case localHour = "local_hour"
    }
}

private struct DoorChoice: Encodable {
    let door: NotificationDoor
}

/// The routes that set when, where and whether Dravr speaks first.
///
/// Routines fire on whole hours (ADR-036). The person moves the check-in's hour and the coach the
/// brief's, each between 5 and 23.
public struct RoutineEndpoints: Sendable {
    private enum Path {
        static let notificationPreferences = "/api/notifications/preferences"
        static let notificationDoor = "/api/notifications/door"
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

    /// Reads where the person is told (`GET /api/notifications/door`).
    ///
    /// - Throws: ``AccountError``.
    public func notificationDoor() async throws(AccountError) -> PersonalNotificationDoor {
        try await Wire.read(
            PersonalNotificationDoor.self, APIRequest(.get, Path.notificationDoor), admission: .activeOnly,
            through: session)
    }

    /// Chooses where the person is told and returns the door in force
    /// (`PUT /api/notifications/door`).
    ///
    /// - Throws: ``AccountError``; a 400 for a chat door when no chat app reaches the person.
    public func chooseNotificationDoor(
        _ door: NotificationDoor
    ) async throws(AccountError) -> PersonalNotificationDoor {
        let request = APIRequest(.put, Path.notificationDoor, body: try Wire.body(DoorChoice(door: door)))
        return try await Wire.read(PersonalNotificationDoor.self, request, admission: .activeOnly, through: session)
    }

    /// Reads the check-in routine (`GET /api/me/check-in`).
    ///
    /// - Throws: ``AccountError``.
    public func checkIn() async throws(AccountError) -> CheckInPreference {
        try await Wire.read(
            CheckInPreference.self, APIRequest(.get, Path.checkIn), admission: .activeOnly, through: session)
    }

    /// Sets the check-in cadence, and its hour when `localHour` is given, and returns the routine
    /// as stored (`PUT /api/me/check-in`). The hour stays as it was when it is `nil`.
    ///
    /// - Throws: ``AccountError``; a 400 for an hour outside ``CheckInPreference/hours``.
    public func setCheckIn(
        _ cadence: CheckInCadence, localHour: Int? = nil
    ) async throws(AccountError) -> CheckInPreference {
        let update = CheckInUpdate(cadence: cadence, localHour: localHour)
        let request = APIRequest(.put, Path.checkIn, body: try Wire.body(update))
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
