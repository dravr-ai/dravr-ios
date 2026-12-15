// ABOUTME: The scripted athlete's Terms and Privacy Policy acceptance: the status on its user, the refusal, the accept route.
// ABOUTME: Shapes are dravr-platform's LegalStatus and refusal; an acceptance of the current versions makes the account active.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// The legal acceptance of the scripted account: its status is ``ScriptedLegal``'s, and the
/// refusal is the server's `403 LegalAcceptanceRequired`, whose `details` carry `action` and
/// `required`.
extension ScriptedAthlete {
    /// The route an acceptance is posted to.
    static let legalAcceptPath = "/api/user/legal-acceptance"
    /// The `surface` an acceptance from the iOS app names.
    static let legalSurface = "ios"

    /// The recorded user for an account in `standing`, with the legal status the server carries
    /// on every signed-in user: owed for an account that has not accepted, settled otherwise.
    static func user(for standing: Standing) -> [String: Any] {
        var user = user(status: standing == .pending ? "pending" : "active")
        user["legal"] =
            switch standing {
            case .legalNotice: ScriptedLegal.noticeStatus
            case .legalAsked: ScriptedLegal.askedStatus
            default: ScriptedLegal.status(outstanding: standing == .legalOutstanding)
            }
        return user
    }

    /// Any other API call from an account that owes an acceptance.
    static var legalRefusalBody: Data {
        var body = Recorded.object("session-pending-403")
        body["code"] = "LegalAcceptanceRequired"
        body["message"] = "Accept the current Terms of Service and Privacy Policy to continue"
        body["details"] = ["action": "accept_legal_terms", "required": ScriptedLegal.required]
        return Recorded.encode(body)
    }

    /// `POST /api/user/legal-acceptance`: the current versions with the age confirmed make the
    /// account active and answer with its settled status; anything else is the stale refusal.
    func legalAcceptance(_ request: ServedRequest) -> ServedResponse? {
        guard request.method == "POST", request.path == Self.legalAcceptPath else {
            return nil
        }
        // A body that is not JSON names no versions, so it gets the same refusal as a stale one.
        let body = (try? JSONSerialization.jsonObject(with: Data(request.text.utf8))) as? [String: Any] ?? [:]
        guard body["terms_version"] as? String == ScriptedLegal.version,
            body["privacy_version"] as? String == ScriptedLegal.version, body["age_16_plus"] as? Bool == true,
            body["surface"] as? String == Self.legalSurface
        else {
            var refusal = Recorded.object("session-pending-403")
            refusal["code"] = "InvalidInput"
            refusal["details"] = ["action": "accept_legal_terms", "required": ScriptedLegal.required]
            return .json(400, Recorded.encode(refusal))
        }
        setStanding(.active)
        return .json(200, Recorded.encode(ScriptedLegal.status(outstanding: false)))
    }
}
