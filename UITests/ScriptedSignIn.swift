// ABOUTME: The sign-in routes the scripted servers share: the authorize redirect, the token, the session and sign-out.
// ABOUTME: One place for the hosted sign-in's answers, so ScriptedPierre, ScriptedAccount and ScriptedCoach sign in alike.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// The sign-in a scripted server answers: the hosted page redirects straight back with a code, the
/// code buys tokens, and the session read names the account.
///
/// Each server names its account by a `prefix` its code and tokens carry, so a log or a failure says
/// which scripted server answered. `ScriptedAthlete` keeps its own: it scripts the hosted page, a
/// refused refresh and an ended session, which this one never does.
enum ScriptedSignIn {
    /// The answer to a sign-in route, or `nil` for any other request.
    static func answer(
        _ request: ServedRequest, issuer: String, prefix: String, user: [String: Any?]
    ) -> ServedResponse? {
        let access = "\(prefix)-access", csrf = "\(prefix)-csrf"
        switch (request.method, request.path) {
        case ("GET", "/oauth2/authorize"):
            var callback = URLComponents(string: "dravr://auth/callback")
            callback?.queryItems = [
                URLQueryItem(name: "code", value: "\(prefix)-code"),
                URLQueryItem(name: "state", value: request.query["state"]),
                URLQueryItem(name: "iss", value: issuer),
            ]
            return .redirect(callback?.string ?? "")
        case ("POST", "/oauth/token"):
            return json([
                "access_token": access, "token_type": "Bearer", "expires_in": tokenLifetime,
                "refresh_token": "\(prefix)-refresh", "scope": "offline_access", "user": user, "csrf_token": csrf,
            ])
        case ("GET", "/api/auth/session"):
            return json(["user": user, "access_token": access, "csrf_token": csrf])
        case ("POST", "/api/auth/logout"):
            return json(["message": "Logged out successfully"])
        default:
            return nil
        }
    }

    /// How long the scripted access token lives, in seconds.
    private static let tokenLifetime = 3_600

    private static func json(_ object: [String: Any?]) -> ServedResponse {
        .json(200, Data(ScriptedPierre.encode(object).utf8))
    }
}
