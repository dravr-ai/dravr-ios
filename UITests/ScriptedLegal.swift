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

    /// What every account must accept: the versions, the age and the two documents' pages.
    static var required: [String: Any] {
        [
            "terms_version": version, "privacy_version": version, "min_age": 16,
            "terms_url": "https://dravr.ai/terms", "privacy_url": "https://dravr.ai/privacy",
        ]
    }

    /// An account's status: one that owes its first acceptance, or one that accepted the
    /// versions in force.
    static func status(outstanding: Bool) -> [String: Any] {
        [
            "required": required,
            "accepted": outstanding
                ? NSNull()
                : ["terms_version": version, "privacy_version": version, "accepted_at": "2026-12-08T15:00:00Z"],
            "outstanding": outstanding,
        ]
    }
}
