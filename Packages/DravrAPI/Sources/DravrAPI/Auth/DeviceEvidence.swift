// ABOUTME: This install's App Attest evidence for one code exchange, bound to the authorization code.
// ABOUTME: An attested key asserts; an install without one attests a new key; no support means no evidence.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import CryptoKit
import DravrFoundation
import Foundation
import OSLog

/// The evidence parameters the server accepts on a code exchange. Values are standard base64.
public enum DeviceEvidence: Equatable, Sendable {
    /// A new key and Apple's attestation of it: an install's first sign-in.
    case attestation(keyID: String, attestation: String)
    /// An assertion by the key the server already registered: every later sign-in.
    case assertion(keyID: String, assertion: String)

    /// Whether this is an assertion, the one kind worth a retry with a fresh key when refused.
    var isAssertion: Bool {
        if case .assertion = self {
            return true
        }
        return false
    }
}

/// Evidence for one exchange, and the key to keep once the server has accepted it.
public struct DeviceEvidenceAttempt: Equatable, Sendable {
    /// What to send with the code.
    public let evidence: DeviceEvidence
    /// The newly attested key to remember after a successful exchange, if this attempt made one.
    let keyToRemember: String?
}

/// Produces the evidence a code exchange carries.
///
/// The rules are the ones the server was built against:
///
/// - A device that cannot attest (the Simulator) sends no evidence.
/// - An install holding a registered key asserts with it. If the assertion cannot be made (Apple
///   no longer honours the key), the key is dropped and a new one is attested instead.
/// - An install without a key generates one and has Apple attest it. The key id is stored only
///   after the server accepted the exchange.
/// - If Apple cannot be reached, the exchange carries no evidence.
///
/// Evidence binds the authorization code: the client data hash is the SHA-256 of the code's
/// UTF-8 bytes, which the server recomputes from the code it redeems.
public struct DeviceEvidenceProvider: Sendable {
    private let service: any AppAttesting
    private let store: any SecureStore

    /// Creates a provider over the device's attestation service and the store that keeps the
    /// attested key's id.
    public init(service: any AppAttesting, store: any SecureStore) {
        self.service = service
        self.store = store
    }

    /// Produces the evidence for redeeming `code`.
    ///
    /// - Parameters:
    ///   - code: the authorization code the evidence is bound to.
    ///   - freshKey: skip the registered key and attest a new one. Used after the server refused
    ///     the registered key's assertion.
    /// - Returns: the evidence, or `nil` when this device has none to give.
    public func evidence(for code: String, freshKey: Bool) async -> DeviceEvidenceAttempt? {
        guard service.isSupported else {
            return nil
        }
        let clientDataHash = Data(SHA256.hash(data: Data(code.utf8)))
        if !freshKey, let keyID = storedKeyID() {
            do {
                let assertion = try await service.generateAssertion(keyID, clientDataHash: clientDataHash)
                return DeviceEvidenceAttempt(
                    evidence: .assertion(keyID: keyID, assertion: assertion.base64EncodedString()),
                    keyToRemember: nil)
            } catch {
                Log.logger(.session).notice(
                    "App Attest assertion failed (\(String(describing: error), privacy: .public)); attesting a new key")
                forgetKey()
            }
        }
        do {
            let keyID = try await service.generateKey()
            let attestation = try await service.attestKey(keyID, clientDataHash: clientDataHash)
            return DeviceEvidenceAttempt(
                evidence: .attestation(keyID: keyID, attestation: attestation.base64EncodedString()),
                keyToRemember: keyID)
        } catch {
            Log.logger(.session).notice(
                "App Attest attestation failed (\(String(describing: error), privacy: .public)); signing in without evidence"
            )
            return nil
        }
    }

    /// Records that the server accepted `attempt`: a newly attested key is kept for the next
    /// sign-in.
    public func accepted(_ attempt: DeviceEvidenceAttempt) {
        guard let keyID = attempt.keyToRemember else {
            return
        }
        do {
            try store.set(Data(keyID.utf8), for: .appAttestKeyID)
        } catch {
            // Without the stored id the next sign-in attests another key, which the server
            // accepts: nothing is lost but one attestation.
            Log.logger(.session).error(
                "App Attest key id not stored (\(String(describing: error), privacy: .public))")
        }
    }

    /// Drops the install's key: the server refused it, or Apple no longer honours it.
    public func forgetKey() {
        do {
            try store.remove(.appAttestKeyID)
        } catch {
            Log.logger(.session).error(
                "App Attest key id not removed (\(String(describing: error), privacy: .public))")
        }
    }

    private func storedKeyID() -> String? {
        // An unreadable store is the same as no key: the install attests a new one.
        guard let data = try? store.data(for: .appAttestKeyID),
            let keyID = String(bytes: data, encoding: .utf8)
        else {
            return nil
        }
        return keyID.isEmpty ? nil : keyID
    }
}
