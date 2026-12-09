// ABOUTME: The scripted athlete's Terms and Privacy Policy acceptance: the status on its user, the refusal, the accept route.
// ABOUTME: Shapes are dravr-platform's LegalStatus and refusal; an acceptance of the current versions makes the account active.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// The legal acceptance of the scripted account.
///
/// No recording carries `legal`, so each body is written field for field as dravr-platform
/// serializes it: `LegalStatus` and `LegalRequirement` in
/// `crates/pierre-core/src/models/legal_acceptance.rs`, and the server's
/// `403 LegalAcceptanceRequired`, whose `details` carry `action` and `required`.
extension ScriptedAthlete {
    /// The versions in force on the scripted server.
    static let legalVersion = "2026-12-01"
    /// The route an acceptance is posted to.
    static let legalAcceptPath = "/api/user/legal-acceptance"
    /// The `surface` an acceptance from the iOS app names.
    static let legalSurface = "ios"

    static var legalRequired: [String: Any] {
        [
            "terms_version": legalVersion, "privacy_version": legalVersion, "min_age": 16,
            "terms_url": "https://dravr.ai/terms", "privacy_url": "https://dravr.ai/privacy",
        ]
    }

    /// The account's status: owed and refusing, or settled by an acceptance just given.
    static func legalStatus(outstanding: Bool) -> [String: Any] {
        [
            "required": legalRequired,
            "accepted": outstanding
                ? NSNull()
                : [
                    "terms_version": legalVersion, "privacy_version": legalVersion,
                    "accepted_at": "2026-12-08T15:00:00Z",
                ],
            "outstanding": outstanding,
            "blocking": outstanding,
        ]
    }

    /// The recorded user for an account in `standing`, carrying its legal status when it owes one.
    static func user(for standing: Standing) -> [String: Any] {
        var user = user(status: standing == .pending ? "pending" : "active")
        if standing == .legalOutstanding {
            user["legal"] = legalStatus(outstanding: true)
        }
        return user
    }

    /// Any other API call from an account that owes an acceptance.
    static var legalRefusalBody: Data {
        var body = Recorded.object("session-pending-403")
        body["code"] = "LegalAcceptanceRequired"
        body["message"] = "Accept the current Terms of Service and Privacy Policy to continue"
        body["details"] = ["action": "accept_legal_terms", "required": legalRequired]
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
        guard body["terms_version"] as? String == Self.legalVersion,
            body["privacy_version"] as? String == Self.legalVersion, body["age_16_plus"] as? Bool == true,
            body["surface"] as? String == Self.legalSurface
        else {
            var refusal = Recorded.object("session-pending-403")
            refusal["code"] = "InvalidInput"
            refusal["details"] = ["action": "accept_legal_terms", "required": Self.legalRequired]
            return .json(400, Recorded.encode(refusal))
        }
        setStanding(.active)
        return .json(200, Recorded.encode(Self.legalStatus(outstanding: false)))
    }
}
