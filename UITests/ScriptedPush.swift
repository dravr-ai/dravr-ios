// ABOUTME: The scripted server's APNs device routes: PUT registers this install's device, DELETE forgets it on sign-out.
// ABOUTME: Refusals are written as dravr-platform routes-groups/notifications.rs writes them; WireContractTests compares them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Synchronization

/// The device routes of the scripted server, and the installs the app deleted on them.
///
/// The server validates as the platform does: an environment of `sandbox` or `production`, the
/// app's own bundle id and a hex token, else `422 invalid_device`. An unsigned simulator build is
/// never issued a token, so no UI test reaches the PUT; the wire contract compares its answers to
/// a live server, and the package tests cover the app's side (`PushRegistrationTests`).
final class ScriptedPush: Sendable {
    /// The bundle id the server accepts: the iOS app's.
    static let bundleID = "ai.dravr.app"
    static let prefix = "/api/notifications/devices/"

    private let deleted = Mutex<[String]>([])

    /// The installation ids the app deleted, oldest first.
    var forgotten: [String] {
        deleted.withLock { $0 }
    }

    /// Answers a device route as a router does: anything else is a 404.
    @Sendable func serve(_ request: ServedRequest) async -> ServedResponse {
        answer(request) ?? Self.refusal(404, "ResourceNotFound", "not scripted", reason: "not_scripted")
    }

    /// Answers a device route, or `nil` for any other request.
    func answer(_ request: ServedRequest) -> ServedResponse? {
        guard request.path.hasPrefix(Self.prefix) else {
            return nil
        }
        let installation = String(request.path.dropFirst(Self.prefix.count))
        switch request.method {
        case "PUT":
            return register(installation, request.json)
        case "DELETE":
            deleted.withLock { $0.append(installation) }
            return .noContent
        default:
            return nil
        }
    }

    private func register(_ installation: String, _ body: [String: Any]) -> ServedResponse {
        let environment = (body["environment"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        guard ["sandbox", "production"].contains(environment) else {
            return Self.invalid("environment: must be `sandbox` or `production`")
        }
        guard (body["bundle_id"] as? String ?? "").trimmingCharacters(in: .whitespaces) == Self.bundleID else {
            return Self.invalid("bundle_id: must be \(Self.bundleID)")
        }
        let token = body["token"] as? String ?? ""
        guard !token.isEmpty, token.allSatisfy(\.isHexDigit), !installation.isEmpty, installation.count <= 128 else {
            return Self.invalid("token: must be hexadecimal")
        }
        return .noContent
    }

    private static func invalid(_ message: String) -> ServedResponse {
        refusal(422, "InvalidInput", message, reason: "invalid_device")
    }

    /// The API error envelope with `details.reason`, as `device_refusal` writes it.
    static func refusal(_ status: Int, _ code: String, _ message: String, reason: String) -> ServedResponse {
        let body: [String: Any] = [
            "code": code, "message": message, "details": ["reason": reason], "request_id": "scripted-request",
            "timestamp": Date().formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)),
        ]
        return .json(status, (try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])) ?? Data())
    }
}
