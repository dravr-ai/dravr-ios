// ABOUTME: The observable settings for what Dravr sends unprompted: notification categories, check-in, morning brief.
// ABOUTME: Each write publishes the row the server stored, never the row the screen asked for.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// What a notification-preferences screen renders from and writes through.
@MainActor
@Observable
public final class NotificationPreferencesModel {
    /// The account's preferences. Ask it for any category with `preference(for:)`.
    public private(set) var preferences = Loadable<NotificationPreferences>()
    /// The write in flight, or why the last one failed.
    public private(set) var saving = SaveState()

    private let endpoints: RoutineEndpoints

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.endpoints = RoutineEndpoints(session: session)
    }

    /// Loads the preferences. Call it again to refresh.
    public func load() async {
        let ticket = preferences.begin()
        do {
            preferences.succeed(try await endpoints.notificationPreferences(), for: ticket)
        } catch {
            preferences.fail(error, for: ticket)
        }
    }

    /// Stores `preference`, whole. Build it from `preferences.value?.preference(for:)` and
    /// change what the person changed: the server erases every member the write leaves `nil`.
    ///
    /// Nothing is written before the preferences have loaded, because a row built on a default
    /// would erase quiet hours the screen has not seen. Returns whether the server stored it.
    @discardableResult
    public func save(_ preference: NotificationPreference) async -> Bool {
        guard preferences.value != nil, saving.begin() else {
            return false
        }
        do {
            let stored = try await endpoints.setNotificationPreference(preference)
            // Merged into the preferences as they are once the write answers, not as they were
            // when it started: a load may have answered while the write was in flight.
            preferences.store { $0.store(stored) }
            saving.succeed()
            return true
        } catch {
            saving.fail(error)
            return false
        }
    }
}

/// What a check-in settings screen renders from and writes through.
@MainActor
@Observable
public final class CheckInModel {
    /// The check-in routine.
    public private(set) var checkIn = Loadable<CheckInPreference>()
    /// The write in flight, or why the last one failed.
    public private(set) var saving = SaveState()

    private let endpoints: RoutineEndpoints

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.endpoints = RoutineEndpoints(session: session)
    }

    /// Loads the routine. Call it again to refresh.
    public func load() async {
        let ticket = checkIn.begin()
        do {
            checkIn.succeed(try await endpoints.checkIn(), for: ticket)
        } catch {
            checkIn.fail(error, for: ticket)
        }
    }

    /// Sets the cadence. Returns whether the server stored it.
    @discardableResult
    public func setCadence(_ cadence: CheckInCadence) async -> Bool {
        guard saving.begin() else {
            return false
        }
        do {
            checkIn.store(try await endpoints.setCheckIn(cadence))
            saving.succeed()
            return true
        } catch {
            saving.fail(error)
            return false
        }
    }

    /// Moves the hour a running cadence goes out from. The hour belongs to a cadence the server
    /// stores with it, so nothing is written before the routine has loaded with one; a person who
    /// never chose a cadence has none to move. Returns whether the server stored it.
    @discardableResult
    public func setHour(_ hour: Int) async -> Bool {
        guard let cadence = checkIn.value?.cadence, saving.begin() else {
            return false
        }
        do {
            checkIn.store(try await endpoints.setCheckIn(cadence, localHour: hour))
            saving.succeed()
            return true
        } catch {
            saving.fail(error)
            return false
        }
    }
}

/// What a coach's morning-brief settings render from and write through.
///
/// A person who coaches no one gets a 403 on load: `brief.error?.apiError?.refusal` says so, and the
/// screen is not shown.
@MainActor
@Observable
public final class CoachBriefModel {
    /// The brief.
    public private(set) var brief = Loadable<CoachBrief>()
    /// The write in flight, or why the last one failed.
    public private(set) var saving = SaveState()

    private let endpoints: RoutineEndpoints

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.endpoints = RoutineEndpoints(session: session)
    }

    /// Loads the brief. Call it again to refresh.
    public func load() async {
        let ticket = brief.begin()
        do {
            brief.succeed(try await endpoints.coachBrief(), for: ticket)
        } catch {
            brief.fail(error, for: ticket)
        }
    }

    /// Applies `change`. Returns whether the server stored it.
    @discardableResult
    public func apply(_ change: CoachBriefChange) async -> Bool {
        guard saving.begin() else {
            return false
        }
        do {
            brief.store(try await endpoints.changeCoachBrief(change))
            saving.succeed()
            return true
        } catch {
            saving.fail(error)
            return false
        }
    }
}
