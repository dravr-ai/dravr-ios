// ABOUTME: Redeems an authorization code with this install's App Attest evidence, retrying once with a fresh key.
// ABOUTME: The retry rule is the one the server was built against: only a refused assertion is worth a second try.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The code exchange of a sign-in.
///
/// The server verifies device evidence before it spends the code, and answers refused evidence
/// with `400 invalid_client`, leaving the code good. So when it refuses an assertion (it lost the
/// key to a database reset, or the key was registered with another server), the install drops the
/// key and redeems the same code once more with a freshly attested one. A refused attestation is
/// already a fresh key and is not retried. A refused code answers `invalid_client` as a 401, which
/// fresh evidence cannot change.
struct CodeExchange: Sendable {
    let endpoints: AuthEndpoints
    let evidence: DeviceEvidenceProvider

    /// Redeems `code`, remembering a newly attested key once the server accepted it.
    func redeem(code: String, codeVerifier: String) async throws(APIError) -> TokenResponse {
        let attempt = await evidence.evidence(for: code, freshKey: false)
        do {
            let response = try await endpoints.redeem(
                code: code, codeVerifier: codeVerifier, evidence: attempt?.evidence)
            if let attempt {
                evidence.accepted(attempt)
            }
            return response
        } catch {
            guard let attempt, attempt.evidence.isAssertion, Self.isRefusedEvidence(error) else {
                throw error
            }
        }
        evidence.forgetKey()
        let retry = await evidence.evidence(for: code, freshKey: true)
        let response = try await endpoints.redeem(code: code, codeVerifier: codeVerifier, evidence: retry?.evidence)
        if let retry {
            evidence.accepted(retry)
        }
        return response
    }

    /// Whether `error` is the server refusing device evidence, or a sign-in that carried none.
    static func isRefusedEvidence(_ error: APIError) -> Bool {
        guard case .oauth(let refusal) = error else {
            return false
        }
        return refusal.status == HTTPStatus.badRequest && refusal.code == .invalidClient
    }
}
