// ABOUTME: The observable setting for where Dravr reaches the person, read and written for their own room.
// ABOUTME: A write publishes the door the server put in force, never the one the screen asked for.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import Observation

/// What the notification-door section renders from and writes through.
@MainActor
@Observable
public final class NotificationDoorModel {
    /// The door in force and the choices.
    public private(set) var door = Loadable<PersonalNotificationDoor>()
    /// The write in flight, or why the last one failed.
    public private(set) var saving = SaveState()

    private let endpoints: RoutineEndpoints

    /// Creates the model over the signed-in session.
    public init(session: SessionManager) {
        self.endpoints = RoutineEndpoints(session: session)
    }

    /// Loads the door. Call it again to refresh.
    public func load() async {
        let ticket = door.begin()
        do {
            door.succeed(try await endpoints.notificationDoor(), for: ticket)
        } catch {
            door.fail(error, for: ticket)
        }
    }

    /// Chooses `choice`, one of the loaded choices; any other is not written, since the server
    /// refuses it. Returns whether the server stored it.
    @discardableResult
    public func choose(_ choice: NotificationDoor) async -> Bool {
        guard door.value?.choices.contains(choice) == true, saving.begin() else {
            return false
        }
        do {
            door.store(try await endpoints.chooseNotificationDoor(choice))
            saving.succeed()
            return true
        } catch {
            saving.fail(error)
            return false
        }
    }
}
