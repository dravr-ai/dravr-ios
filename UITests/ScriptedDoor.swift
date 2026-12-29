// ABOUTME: The scripted server's notification-door route: where the athlete, reached on Messenger, is told.
// ABOUTME: Bodies follow dravr-platform routes/messaging/notification_doors.rs; WireContractTests compares them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Synchronization

/// The personal notification door of the scripted server: the default « both » until one is chosen.
final class ScriptedDoor: Sendable {
    static let path = "/api/notifications/door"
    private static let choices = ["app", "chat", "both"]

    private let stored = Mutex<String?>(nil)

    /// The door the app chose, `nil` while it never chose.
    var chosen: String? {
        stored.withLock { $0 }
    }

    /// Answers the door as a router does: anything else is a 404.
    @Sendable func serve(_ request: ServedRequest) async -> ServedResponse {
        answer(request) ?? ScriptedPush.refusal(404, "ResourceNotFound", "not scripted", reason: "not_scripted")
    }

    /// Answers the door route, or `nil` for any other request.
    func answer(_ request: ServedRequest) -> ServedResponse? {
        guard request.path == Self.path else {
            return nil
        }
        switch request.method {
        case "GET":
            return .json(200, body())
        case "PUT":
            guard let door = request.json["door"] as? String, Self.choices.contains(door) else {
                return ScriptedPush.refusal(400, "InvalidInput", "Unknown door", reason: "unknown_door")
            }
            stored.withLock { $0 = door }
            return .json(200, body())
        default:
            return nil
        }
    }

    private func body() -> Data {
        let chosen = chosen
        let door = chosen ?? "both"
        return Recorded.encode([
            "room": "personal", "door": door, "chosen": chosen as Any? ?? NSNull(), "choices": Self.choices,
            "chat_channel": "messenger", "chat_reachable": true, "app_quiet_until": NSNull(),
            "reach": ["push": door != "chat", "chat": door != "app"],
        ])
    }
}
