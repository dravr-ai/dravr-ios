// ABOUTME: App Attest as a boundary: generate a key, have Apple attest it, sign assertions with it.
// ABOUTME: The live conformance is DeviceCheck's DCAppAttestService; the Simulator reports unsupported.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DeviceCheck
public import Foundation

/// Why an App Attest operation produced no evidence.
public enum AppAttestError: Error, Equatable, Sendable {
    /// This device cannot attest (the Simulator, or hardware without the capability).
    case unsupported
    /// Apple no longer honours the key: the app was reinstalled or the device restored.
    case invalidKey
    /// Apple's attestation service could not be reached.
    case serviceUnavailable
    /// Any other failure, with the system's error code.
    case failed(code: Int)
}

/// The device's attestation service.
public protocol AppAttesting: Sendable {
    /// Whether this device can attest at all. `false` on the Simulator.
    var isSupported: Bool { get }

    /// Creates a key in the Secure Enclave and returns its id (standard base64).
    ///
    /// - Throws: ``AppAttestError``.
    func generateKey() async throws(AppAttestError) -> String

    /// Has Apple attest the key `keyID` over `clientDataHash`.
    ///
    /// - Throws: ``AppAttestError``.
    func attestKey(_ keyID: String, clientDataHash: Data) async throws(AppAttestError) -> Data

    /// Signs `clientDataHash` with the attested key `keyID`.
    ///
    /// - Throws: ``AppAttestError``.
    func generateAssertion(_ keyID: String, clientDataHash: Data) async throws(AppAttestError) -> Data
}

/// ``AppAttesting`` on `DCAppAttestService`.
public struct DeviceCheckAppAttest: AppAttesting {
    /// Creates the boundary over the shared attestation service.
    public init() {}

    /// Whether `DCAppAttestService` is supported on this device.
    public var isSupported: Bool {
        DCAppAttestService.shared.isSupported
    }

    /// Creates a key in the Secure Enclave.
    public func generateKey() async throws(AppAttestError) -> String {
        do {
            return try await DCAppAttestService.shared.generateKey()
        } catch {
            throw Self.classify(error)
        }
    }

    /// Has Apple attest `keyID` over `clientDataHash`.
    public func attestKey(_ keyID: String, clientDataHash: Data) async throws(AppAttestError) -> Data {
        do {
            return try await DCAppAttestService.shared.attestKey(keyID, clientDataHash: clientDataHash)
        } catch {
            throw Self.classify(error)
        }
    }

    /// Signs `clientDataHash` with `keyID`.
    public func generateAssertion(_ keyID: String, clientDataHash: Data) async throws(AppAttestError) -> Data {
        do {
            return try await DCAppAttestService.shared.generateAssertion(keyID, clientDataHash: clientDataHash)
        } catch {
            throw Self.classify(error)
        }
    }

    private static func classify(_ error: any Error) -> AppAttestError {
        guard let deviceCheckError = error as? DCError else {
            return .failed(code: (error as NSError).code)
        }
        switch deviceCheckError.code {
        case .featureUnsupported: return .unsupported
        case .invalidKey: return .invalidKey
        case .serverUnavailable: return .serviceUnavailable
        default: return .failed(code: deviceCheckError.errorCode)
        }
    }
}
