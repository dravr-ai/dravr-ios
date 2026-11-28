// ABOUTME: Tests for App Attest evidence: which kind an install sends, when its key is kept or dropped.
// ABOUTME: Covers the unsupported path against the real DeviceCheck service, which is what a Mac and the Simulator report.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import CryptoKit
import DravrAPI
import Foundation
import Testing

@Suite("Device evidence")
struct DeviceEvidenceTests {
    private let code = "authorization-code"
    private var codeHash: Data { Data(SHA256.hash(data: Data(code.utf8))) }

    private struct Fixture {
        let provider: DeviceEvidenceProvider
        let attest: ScriptedAppAttest
        let store: InMemorySecureStore
    }

    private func provider(
        _ script: ScriptedAppAttest.Script = ScriptedAppAttest.Script(), storedKey: String? = nil
    ) throws -> Fixture {
        let attest = ScriptedAppAttest(script)
        let store = InMemorySecureStore()
        if let storedKey {
            try store.set(Data(storedKey.utf8), for: .appAttestKeyID)
        }
        return Fixture(provider: DeviceEvidenceProvider(service: attest, store: store), attest: attest, store: store)
    }

    @Test("a device that cannot attest sends no evidence and asks the service for nothing")
    func unsupported() async throws {
        let fixture = try provider(ScriptedAppAttest.Script(isSupported: false), storedKey: "key-0")
        let provider = fixture.provider
        let attest = fixture.attest
        #expect(await provider.evidence(for: code, freshKey: false) == nil)
        #expect(attest.calls.isEmpty)
    }

    @Test("the live service on this host reports no support, so no evidence is produced")
    func liveServiceUnsupported() async {
        let live = DeviceCheckAppAttest()
        // App Attest needs a device with a Secure Enclave and an entitled, signed app. A Mac test
        // run and the Simulator have neither, which is exactly the path the app takes there.
        #expect(live.isSupported == false)
        let provider = DeviceEvidenceProvider(service: live, store: InMemorySecureStore())
        #expect(await provider.evidence(for: code, freshKey: false) == nil)
    }

    @Test("an install without a key attests a new one, bound to the SHA-256 of the code")
    func firstSignIn() async throws {
        let fixture = try provider()
        let provider = fixture.provider
        let attest = fixture.attest
        let store = fixture.store
        let attempt = try #require(await provider.evidence(for: code, freshKey: false))
        #expect(
            attempt.evidence
                == .attestation(keyID: "key-1", attestation: Data("attestation".utf8).base64EncodedString()))
        #expect(attest.calls == [.generateKey, .attestKey(keyID: "key-1", clientDataHash: codeHash)])
        #expect(store.string(for: .appAttestKeyID) == nil)
    }

    @Test("the new key is remembered only once the server accepted the exchange")
    func accepted() async throws {
        let fixture = try provider()
        let provider = fixture.provider
        let store = fixture.store
        let attempt = try #require(await provider.evidence(for: code, freshKey: false))
        provider.accepted(attempt)
        #expect(store.string(for: .appAttestKeyID) == "key-1")
    }

    @Test("an install with a registered key asserts with it and stores nothing new")
    func laterSignIn() async throws {
        let fixture = try provider(storedKey: "key-0")
        let provider = fixture.provider
        let attest = fixture.attest
        let store = fixture.store
        let attempt = try #require(await provider.evidence(for: code, freshKey: false))
        #expect(
            attempt.evidence == .assertion(keyID: "key-0", assertion: Data("assertion".utf8).base64EncodedString()))
        #expect(attest.calls == [.generateAssertion(keyID: "key-0", clientDataHash: codeHash)])
        provider.accepted(attempt)
        #expect(store.string(for: .appAttestKeyID) == "key-0")
    }

    @Test("a key Apple no longer honours is dropped and a new one is attested")
    func invalidKey() async throws {
        var script = ScriptedAppAttest.Script()
        script.assertion = .failure(.invalidKey)
        let fixture = try provider(script, storedKey: "key-0")
        let provider = fixture.provider
        let attest = fixture.attest
        let store = fixture.store
        let attempt = try #require(await provider.evidence(for: code, freshKey: false))
        #expect(
            attempt.evidence
                == .attestation(keyID: "key-1", attestation: Data("attestation".utf8).base64EncodedString()))
        #expect(
            attest.calls == [
                .generateAssertion(keyID: "key-0", clientDataHash: codeHash), .generateKey,
                .attestKey(keyID: "key-1", clientDataHash: codeHash),
            ])
        #expect(store.string(for: .appAttestKeyID) == nil)
    }

    @Test("freshKey skips the registered key")
    func freshKey() async throws {
        let fixture = try provider(storedKey: "key-0")
        let provider = fixture.provider
        let attest = fixture.attest
        let attempt = try #require(await provider.evidence(for: code, freshKey: true))
        #expect(
            attempt.evidence
                == .attestation(keyID: "key-1", attestation: Data("attestation".utf8).base64EncodedString()))
        #expect(attest.calls.first == .generateKey)
    }

    @Test(
        "when Apple cannot be reached the exchange carries no evidence",
        arguments: [AppAttestError.serviceUnavailable, .failed(code: 1)])
    func attestationUnavailable(error: AppAttestError) async throws {
        var script = ScriptedAppAttest.Script()
        script.attestation = .failure(error)
        let fixture = try provider(script)
        let provider = fixture.provider
        let store = fixture.store
        #expect(await provider.evidence(for: code, freshKey: false) == nil)
        #expect(store.string(for: .appAttestKeyID) == nil)
    }

    @Test("when no key can be generated the exchange carries no evidence")
    func keyGenerationFails() async throws {
        var script = ScriptedAppAttest.Script()
        script.generatedKeyIDs = []
        let fixture = try provider(script)
        let provider = fixture.provider
        let attest = fixture.attest
        #expect(await provider.evidence(for: code, freshKey: false) == nil)
        #expect(attest.calls == [.generateKey])
    }

    @Test("an unreadable store is treated as no key")
    func unreadableStore() async throws {
        let fixture = try provider(storedKey: "key-0")
        let provider = fixture.provider
        let attest = fixture.attest
        let store = fixture.store
        store.failsReads = true
        let attempt = try #require(await provider.evidence(for: code, freshKey: false))
        #expect(
            attempt.evidence
                == .attestation(keyID: "key-1", attestation: Data("attestation".utf8).base64EncodedString()))
        #expect(attest.calls.first == .generateKey)
    }

    @Test("a store that refuses writes loses nothing but the key id")
    func unwritableStore() async throws {
        let fixture = try provider()
        let provider = fixture.provider
        let store = fixture.store
        let attempt = try #require(await provider.evidence(for: code, freshKey: false))
        store.failsWrites = true
        provider.accepted(attempt)
        provider.forgetKey()
        store.failsWrites = false
        #expect(store.string(for: .appAttestKeyID) == nil)
    }

    @Test("forgetKey removes the stored key")
    func forgetKey() throws {
        let fixture = try provider(storedKey: "key-0")
        let provider = fixture.provider
        let store = fixture.store
        provider.forgetKey()
        #expect(store.string(for: .appAttestKeyID) == nil)
    }
}
