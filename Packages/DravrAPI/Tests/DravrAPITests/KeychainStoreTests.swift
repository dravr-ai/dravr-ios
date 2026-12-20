// ABOUTME: Tests of the live Keychain store against the Security framework, on the machine running them.
// ABOUTME: Each test writes under its own service name and removes what it wrote.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

// The suite is compiled for macOS only. A package test bundle on an iOS simulator runs without
// a host app, so it has no Keychain access group and every SecItem call answers
// errSecMissingEntitlement (-34018): there the live Keychain can only be reached from inside
// the signed-in app, which is the UI tests' ground. On the Mac, where the gate runs this suite
// with swift test, the same Security framework calls run for real.
#if os(macOS)
    @Suite("KeychainStore (live)")
    struct KeychainStoreTests {
        /// A service no other run shares, so tests never read each other's items.
        private let store = KeychainStore(service: "ai.dravr.app.tests.\(UUID().uuidString)")
        private let keys: [SecureStoreKey] = [.accessToken, .refreshToken, .user, .appAttestKeyID]

        /// Cleans up after a test. A removal that fails leaves an item under a service name no
        /// later run uses, so the failure is not worth failing the test that already ran.
        private func removeAll() {
            for key in keys {
                try? store.remove(key)
            }
        }

        @Test("a missing item reads as nil and removing it succeeds")
        func missing() throws {
            #expect(try store.data(for: .accessToken) == nil)
            try store.remove(.accessToken)
        }

        @Test("stores, replaces and removes an item")
        func lifecycle() throws {
            defer { removeAll() }
            try store.set(Data("first".utf8), for: .refreshToken)
            #expect(try store.data(for: .refreshToken) == Data("first".utf8))
            try store.set(Data("second".utf8), for: .refreshToken)
            #expect(try store.data(for: .refreshToken) == Data("second".utf8))
            try store.remove(.refreshToken)
            #expect(try store.data(for: .refreshToken) == nil)
        }

        @Test("items are separate per key and per service")
        func isolation() throws {
            defer { removeAll() }
            try store.set(Data("a".utf8), for: .accessToken)
            try store.set(Data("r".utf8), for: .refreshToken)
            #expect(try store.data(for: .accessToken) == Data("a".utf8))
            #expect(try store.data(for: .refreshToken) == Data("r".utf8))
            let other = KeychainStore(service: "ai.dravr.app.tests.\(UUID().uuidString)")
            #expect(try other.data(for: .accessToken) == nil)
        }

        @Test("a session written through SessionManager is restored from the Keychain by another instance")
        func sessionRoundTrip() async throws {
            defer { removeAll() }
            let backend = ScriptedBackend()
            let server = StubServer { backend.respond(to: $0) }
            let evidence = DeviceEvidenceProvider(service: ScriptedAppAttest(.init(isSupported: false)), store: store)
            let first = SessionManager(client: try server.client(), store: store, evidence: evidence)
            let request = try HostedSignIn.begin(
                configuration: server.configuration(), locale: ClientLocale(preferredLanguages: [], appLanguage: nil),
                random: SystemRandomBytes())
            try await first.signIn(code: "code", request: request)
            #expect(try store.data(for: .accessToken) == Data("access-1".utf8))
            #expect(try store.data(for: .refreshToken) == Data("refresh-1".utf8))

            let second = SessionManager(client: try server.client(), store: store, evidence: evidence)
            let restored = await second.restore()
            #expect(restored.user?.email == "lea@example.com")

            await second.signOut()
            for key in [SecureStoreKey.accessToken, .refreshToken, .user] {
                #expect(try store.data(for: key) == nil)
            }
        }

        @Test("the session service name is the app's")
        func serviceName() {
            #expect(KeychainStore.sessionService == "ai.dravr.app.session")
        }
    }
#endif
