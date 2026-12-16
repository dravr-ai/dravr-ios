// ABOUTME: The Terms and Privacy Policy status every scripted user carries, in the shape dravr-platform sends it.
// ABOUTME: One body for the scripted servers and the live wire contract, so a change to the server's shape is one edit.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// `user.legal` as the server serializes it on the sign-in and session answers.
///
/// No recording carries `legal`, so the body is written field for field as dravr-platform
/// serializes `LegalStatus`, `LegalRequirement` and `LegalAcceptedVersions`
/// (`crates/pierre-core/src/models/legal_acceptance.rs`). The wire contract
/// (`LiveTests/WireContractTests.swift`) holds it to the live server's.
enum ScriptedLegal {
    /// The Terms and Privacy Policy versions in force on the scripted servers.
    static let version = "2026-12-01"

    /// What every account must accept: the versions, the age, the two documents' pages and the day
    /// the versions took effect.
    static var required: [String: Any] {
        [
            "terms_version": version, "privacy_version": version, "min_age": 16,
            "terms_url": "https://dravr.ai/terms", "privacy_url": "https://dravr.ai/privacy",
            "effective_at": version,
        ]
    }

    /// A new account's status: one that owes its first acceptance, and is refused until it gives
    /// it, or one that accepted the versions in force.
    static func status(outstanding: Bool) -> [String: Any] {
        [
            "required": required,
            "accepted": outstanding
                ? NSNull()
                : ["terms_version": version, "privacy_version": version, "accepted_at": "2026-12-08T15:00:00Z"],
            "outstanding": outstanding,
            "blocking": outstanding,
            "ask_only": false,
        ]
    }

    /// The day new versions start refusing an account, during ``noticeStatus``'s notice period.
    static let noticeEffectiveDay = "2099-01-15"

    /// An account in a notice period: it accepted versions the ones in force replaced, owes the new
    /// ones, and is not refused until ``noticeEffectiveDay``, as dravr-platform sends `blocking`
    /// and `required.effective_at` once a bump gives notice.
    static var noticeStatus: [String: Any] {
        var owed = required
        owed["effective_at"] = noticeEffectiveDay
        return [
            "required": owed,
            "accepted": [
                "terms_version": "2026-06-01", "privacy_version": "2026-06-01", "accepted_at": "2026-06-02T15:00:00Z",
            ],
            "outstanding": true,
            "blocking": false,
            "ask_only": false,
        ]
    }

    /// An account that existed before the Terms were required and never accepted them: it owes an
    /// acceptance, is never refused for it, and has no day to meet, as dravr-platform sends
    /// `ask_only` with `blocking` false and `required.effective_at` written as null.
    static var askedStatus: [String: Any] {
        var owed = required
        owed["effective_at"] = NSNull()
        return [
            "required": owed,
            "accepted": NSNull(),
            "outstanding": true,
            "blocking": false,
            "ask_only": true,
        ]
    }
}
