// ABOUTME: The live contract suite: sign in, restore, call the API, refresh and log out against a real server.
// ABOUTME: Exists only when DRAVR_LIVE_BASE_URL is set, and then fails unless that server answers as the client expects.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

/// The conversation list, reduced to what proves the call decoded.
private struct ConversationList: Decodable {
    let total: Int
}

/// Runs the session against the server named by `DRAVR_LIVE_BASE_URL`, with the account named by
/// `DRAVR_LIVE_EMAIL` and `DRAVR_LIVE_PASSWORD` (an active account, such as a seeded test user).
///
/// Nothing is doubled below the web sheet: the transport is the live `URLSessionTransport`, the
/// store is the live `KeychainStore` under a service of its own, and App Attest is the live
/// `DeviceCheckAppAttest`, which reports no support on a Mac, so the exchange carries no evidence.
/// A server that enforces attestation therefore refuses this suite's sign-in, as it would refuse
/// the Simulator's.
@Suite("Live session", .serialized)
@MainActor
struct LiveSessionTests {
    private let store = KeychainStore(service: "ai.dravr.app.live-tests.\(UUID().uuidString)")
    private let sessionKeys: [SecureStoreKey] = [.accessToken, .refreshToken, .user, .appAttestKeyID]

    private func stored(_ key: SecureStoreKey) throws -> String? {
        try store.data(for: key).flatMap { String(bytes: $0, encoding: .utf8) }
    }

    /// Removes what a test stored. A removal that fails leaves an item under a service name no
    /// later run uses, so it is not worth failing a test that already reported its result.
    private func removeAll() {
        for key in sessionKeys {
            try? store.remove(key)
        }
    }

    private func makeSession(_ environment: LiveEnvironment, store: KeychainStore) -> SessionManager {
        SessionManager(
            client: environment.client, store: store,
            evidence: DeviceEvidenceProvider(service: DeviceCheckAppAttest(), store: store))
    }

    @Test("signs in on the hosted page, restores, reads rooms, refreshes and logs out")
    func fullSession() async throws {
        let environment = try LiveEnvironment.load()
        defer { removeAll() }
        let session = makeSession(environment, store: store)
        let model = SessionModel(
            session: session, configuration: environment.configuration, locale: environment.locale)

        // Sign in: the real authorize URL, the real hosted page, the real callback and exchange.
        await model.signIn(presenting: ScriptedHostedPage(email: environment.email, password: environment.password))
        #expect(model.signInError == nil)
        let user = try #require(model.state.user, "the sign-in must end signed in")
        #expect(user.email.lowercased() == environment.email.lowercased())
        #expect(user.id == user.userID)
        #expect(user.role == .user || user.role == .admin)
        let firstAccess = try #require(try stored(.accessToken))
        let firstRefresh = try #require(try stored(.refreshToken), "scope=offline_access must return a refresh token")

        // Restore, as a cold start does: a second owner reads the Keychain and asks the server.
        let relaunched = makeSession(environment, store: store)
        let restored = await relaunched.restore()
        #expect(restored.user?.id == user.id)
        #expect(try stored(.refreshToken) == firstRefresh, "session restore must not spend the refresh token")

        // The route the companion's first screen reads.
        let rooms = try await relaunched.send(
            APIRequest(.get, "/api/chat/conversations", query: [FormField("limit", "1")]))
        #expect(rooms.requestID != nil, "the server stamps x-request-id on every response")
        #expect(try rooms.decode(ConversationList.self).total >= 0)

        // Refresh: the token rotates, and the successor works.
        try await relaunched.renew()
        let secondRefresh = try #require(try stored(.refreshToken))
        #expect(secondRefresh != firstRefresh, "a refresh must rotate the refresh token")
        #expect(try stored(.accessToken) != nil)
        #expect(try await relaunched.send(APIRequest(.get, "/api/chat/conversations")).status == 200)

        await expectUnknownConversationRefused(by: relaunched)

        // Log out: the device forgets the session and the server revokes the family.
        await relaunched.signOut()
        #expect(await relaunched.state == .signedOut(.userInitiated))
        #expect(try stored(.accessToken) == nil)
        #expect(try stored(.refreshToken) == nil)

        try await expectRevoked(environment, accessToken: firstAccess, refreshToken: secondRefresh, user: user)
    }

    /// The API envelope on a real refusal: an unknown conversation is a 404 `ResourceNotFound`.
    private func expectUnknownConversationRefused(by session: SessionManager) async {
        do {
            _ = try await session.send(APIRequest(.get, "/api/chat/conversations/\(UUID().uuidString.lowercased())"))
            Issue.record("an unknown conversation must be refused")
        } catch {
            #expect(error.status == 404)
            guard case .server(let refusal) = error else {
                Issue.record("expected the API error envelope, got \(error.logLabel)")
                return
            }
            #expect(refusal.code == .resourceNotFound)
            #expect(refusal.timestamp != nil)
        }
    }

    /// A token of a revoked family no longer refreshes: the server answers 400 `invalid_grant`,
    /// which ends that session instead of renewing it.
    private func expectRevoked(
        _ environment: LiveEnvironment, accessToken: String, refreshToken: String, user: UserInfo
    ) async throws {
        let leftover = KeychainStore(service: "ai.dravr.app.live-tests.\(UUID().uuidString)")
        defer {
            for key in sessionKeys {
                // Same reasoning as `removeAll`.
                try? leftover.remove(key)
            }
        }
        try leftover.set(Data(accessToken.utf8), for: .accessToken)
        try leftover.set(Data(refreshToken.utf8), for: .refreshToken)
        try leftover.set(try WireCoding.makeEncoder().encode(user), for: .user)
        let revoked = makeSession(environment, store: leftover)
        await #expect(throws: APIError.signedOut) {
            try await revoked.renew()
        }
        #expect(await revoked.state == .signedOut(.sessionExpired))
    }

    @Test(
        "a made-up access token is a 401 the server words as AuthInvalid, and a made-up refresh token is 400 invalid_grant"
    )
    func refusedCredentials() async throws {
        let environment = try LiveEnvironment.load()

        do {
            _ = try await environment.client.send(APIRequest(.get, "/api/auth/session"), accessToken: "not-a-jwt")
            Issue.record("a made-up token must be refused")
        } catch {
            #expect(error.isUnauthorized)
            guard case .server(let refusal) = error else {
                Issue.record("expected the API error envelope, got \(error.logLabel)")
                return
            }
            #expect(refusal.code == .authInvalid || refusal.code == .authRequired)
        }

        do {
            let refresh = APIRequest(
                .post, "/oauth/token",
                body: .form([FormField("grant_type", "refresh_token"), FormField("refresh_token", "not-a-token")]))
            _ = try await environment.client.send(refresh, accessToken: nil)
            Issue.record("a made-up refresh token must be refused")
        } catch {
            guard case .oauth(let refusal) = error else {
                Issue.record("expected the OAuth error envelope, got \(error.logLabel)")
                return
            }
            #expect(refusal.status == 400)
            #expect(refusal.code == .invalidGrant)
        }
    }

    @Test("the password grant is gone: the token endpoint answers unsupported_grant_type")
    func noPasswordGrant() async throws {
        let environment = try LiveEnvironment.load()
        let request = APIRequest(
            .post, "/oauth/token",
            body: .form([
                FormField("grant_type", "password"), FormField("username", environment.email),
                FormField("password", "not-the-password"),
            ]))
        do {
            _ = try await environment.client.send(request, accessToken: nil)
            Issue.record("the password grant must be refused")
        } catch {
            guard case .oauth(let refusal) = error else {
                Issue.record("expected the OAuth error envelope, got \(error.logLabel)")
                return
            }
            #expect(refusal.status == 400)
            #expect(refusal.code == .unsupportedGrantType)
        }
    }
}
