// ABOUTME: The session's side of the Terms and Privacy acceptance: the status an acceptance answered with, the versions a refusal named.
// ABOUTME: Both are written onto the stored user, so the standing follows them without waiting for the next session read.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

extension SessionManager {
    /// Records the legal status an acceptance answered with on the signed-in user, so the
    /// standing leaves the accept screen without waiting for the next session read.
    public func adoptLegalStatus(_ legal: LegalStatus) {
        loadIfNeeded()
        guard var current = session else {
            return
        }
        current.user.legal = legal
        adopt(current)
    }

    /// Records the requirement a refused acceptance named as current: the versions moved while
    /// the accept screen was open. The account still owes an acceptance, now of these versions,
    /// and is refused or not as it was.
    public func adoptLegalRequirement(_ required: LegalRequirement) {
        loadIfNeeded()
        guard var current = session else {
            return
        }
        let previous = current.user.legal
        let refused: Bool =
            if case .legalAcceptanceRequired = standing { true } else { previous?.isBlocking ?? true }
        current.user.legal = LegalStatus(
            required: required, accepted: previous?.accepted, outstanding: true, blocking: refused,
            askOnly: previous?.askOnly)
        adopt(current)
    }
}
