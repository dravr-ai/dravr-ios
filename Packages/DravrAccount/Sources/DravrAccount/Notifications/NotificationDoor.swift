// ABOUTME: Where Dravr reaches the person: this app, their chat apps, or both, and the choices the server offers.
// ABOUTME: Mirrors dravr-platform `routes/messaging/notification_doors.rs`, the caller's door for their own room.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// Where the person is told. Open-ended so a door this build does not know still decodes.
public struct NotificationDoor: RawRepresentable, Hashable, Codable, Sendable {
    /// The door as the server spells it.
    public let rawValue: String

    /// Creates a door from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Dravr's app, never a chat app.
    public static let app = Self(rawValue: "app")
    /// The person's chat apps; this app is not notified.
    public static let chat = Self(rawValue: "chat")
    /// Both, for a notice. The agent's own messages, check-ins included, go to one place: the chat
    /// last written on among those that can take one, else this app.
    public static let both = Self(rawValue: "both")

    /// Whether a notification can reach this app through the door.
    public var reachesApp: Bool {
        self != .chat
    }
}

/// The person's door for their own room (`GET /api/notifications/door`).
public struct PersonalNotificationDoor: Decodable, Equatable, Sendable {
    /// The door in force, the server's default while the person never chose.
    public let door: NotificationDoor
    /// The doors the person may choose: the app alone while no chat app is linked.
    public let choices: [NotificationDoor]

    /// Whether there is anything to choose.
    public var offersChoice: Bool {
        choices.count > 1
    }
}
