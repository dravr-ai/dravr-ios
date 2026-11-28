// ABOUTME: The test doubles for the device boundaries: Keychain, App Attest, the web sheet, randomness.
// ABOUTME: Each says why it exists; the live implementations have their own tests where a host can run them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Synchronization

/// A `SecureStore` held in memory.
///
/// A test double. It exists to make the Keychain fail on demand (a read before first unlock, a
/// refused write), which the real Keychain cannot be asked to do, and to keep the many session
/// tests from writing to the login keychain of the machine that runs them. It behaves like the
/// Keychain: a missing item reads as `nil`, a write replaces, removing a missing item succeeds.
/// `KeychainStoreTests` exercises the live `KeychainStore`.
final class InMemorySecureStore: SecureStore, Sendable {
    private struct State {
        var items: [SecureStoreKey: Data] = [:]
        var failsReads = false
        var failsWrites = false
        var writes: [SecureStoreKey] = []
    }

    /// The status the Keychain reports before the device's first unlock.
    static let interactionNotAllowed: Int32 = -25308

    private let state = Mutex(State())

    var failsReads: Bool {
        get { state.withLock { $0.failsReads } }
        set { state.withLock { $0.failsReads = newValue } }
    }

    var failsWrites: Bool {
        get { state.withLock { $0.failsWrites } }
        set { state.withLock { $0.failsWrites = newValue } }
    }

    /// The keys written, in order.
    var writes: [SecureStoreKey] {
        state.withLock { $0.writes }
    }

    func string(for key: SecureStoreKey) -> String? {
        state.withLock { $0.items[key] }.flatMap { String(bytes: $0, encoding: .utf8) }
    }

    func data(for key: SecureStoreKey) throws(SecureStoreError) -> Data? {
        let (fails, data) = state.withLock { ($0.failsReads, $0.items[key]) }
        if fails {
            throw .keychain(status: Self.interactionNotAllowed)
        }
        return data
    }

    func set(_ data: Data, for key: SecureStoreKey) throws(SecureStoreError) {
        let fails = state.withLock { state in
            if !state.failsWrites {
                state.items[key] = data
                state.writes.append(key)
            }
            return state.failsWrites
        }
        if fails {
            throw .keychain(status: Self.interactionNotAllowed)
        }
    }

    func remove(_ key: SecureStoreKey) throws(SecureStoreError) {
        let fails = state.withLock { state in
            if !state.failsWrites {
                state.items[key] = nil
            }
            return state.failsWrites
        }
        if fails {
            throw .keychain(status: Self.interactionNotAllowed)
        }
    }
}

/// An `AppAttesting` whose answers are scripted.
///
/// A test double. App Attest needs a physical device and Apple's servers: neither the Mac that
/// runs `swift test` nor the Simulator can attest, so the only live behaviour reachable here is
/// "not supported", which `DeviceEvidenceTests` checks against the real `DeviceCheckAppAttest`.
/// This double stands in for a device that can attest, and for one whose key Apple dropped.
final class ScriptedAppAttest: AppAttesting, Sendable {
    struct Script: Sendable {
        var isSupported = true
        var generatedKeyIDs = ["key-1", "key-2"]
        var attestation: Result<Data, AppAttestError> = .success(Data("attestation".utf8))
        var assertion: Result<Data, AppAttestError> = .success(Data("assertion".utf8))
    }

    enum Call: Equatable, Sendable {
        case generateKey
        case attestKey(keyID: String, clientDataHash: Data)
        case generateAssertion(keyID: String, clientDataHash: Data)
    }

    private let script: Mutex<Script>
    private let recorded = Mutex<[Call]>([])

    init(_ script: Script = Script()) {
        self.script = Mutex(script)
    }

    var calls: [Call] {
        recorded.withLock { $0 }
    }

    var isSupported: Bool {
        script.withLock { $0.isSupported }
    }

    func generateKey() async throws(AppAttestError) -> String {
        recorded.withLock { $0.append(.generateKey) }
        let keyID = script.withLock { $0.generatedKeyIDs.isEmpty ? nil : $0.generatedKeyIDs.removeFirst() }
        guard let keyID else {
            throw .serviceUnavailable
        }
        return keyID
    }

    func attestKey(_ keyID: String, clientDataHash: Data) async throws(AppAttestError) -> Data {
        recorded.withLock { $0.append(.attestKey(keyID: keyID, clientDataHash: clientDataHash)) }
        return try script.withLock { $0.attestation }.get()
    }

    func generateAssertion(_ keyID: String, clientDataHash: Data) async throws(AppAttestError) -> Data {
        recorded.withLock { $0.append(.generateAssertion(keyID: keyID, clientDataHash: clientDataHash)) }
        return try script.withLock { $0.assertion }.get()
    }
}

/// A `WebAuthenticating` that answers as the hosted page would, without showing a sheet.
///
/// A test double. The real web authentication session needs a window and a person typing a
/// password, so it is covered by the app's UI tests and the live suite's scripted sign-in, not by
/// `swift test`. This double receives the authorize URL and returns the callback a test chose.
struct ScriptedWebAuthentication: WebAuthenticating {
    let respond: @MainActor (URL) throws(WebAuthenticationError) -> URL

    @MainActor
    func authenticate(at url: URL, callbackScheme: String) async throws(WebAuthenticationError) -> URL {
        try respond(url)
    }
}

/// A `RandomBytesGenerating` that returns bytes a test chose.
///
/// A test double. It exists so a test can compare a PKCE verifier and challenge with the vector
/// published in RFC 7636; `PKCETests` also draws from the live `SystemRandomBytes`.
struct FixedRandomBytes: RandomBytesGenerating {
    let pattern: [UInt8]

    func bytes(count: Int) -> [UInt8] {
        (0..<count).map { pattern[$0 % pattern.count] }
    }
}
