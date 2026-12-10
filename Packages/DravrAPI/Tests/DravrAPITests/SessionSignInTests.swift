// ABOUTME: Tests for the code exchange and the observable model: form fields, App Attest retry, every sign-in failure.
// ABOUTME: The web sheet is scripted; everything from the callback on is the live code path.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Synchronization
import Testing

@Suite("Code exchange")
struct CodeExchangeTests {
    private func request(for harness: SessionHarness) throws -> SignInRequest {
        try HostedSignIn.begin(
            configuration: harness.server.configuration(),
            locale: ClientLocale(preferredLanguages: ["fr"], appLanguage: "fr"),
            random: SystemRandomBytes())
    }

    @Test("redeems the code with the verifier, asks for offline access, and stores the session")
    func redeems() async throws {
        let harness = try SessionHarness(signedIn: false)
        let request = try request(for: harness)
        let state = try await harness.session.signIn(code: "the-code", request: request)

        #expect(state == .signedIn(try UserInfoFixture.decode(UserInfoFixture.active), standing: .active))
        let exchange = try #require(harness.tokenRequests(grant: "authorization_code").first)
        #expect(
            exchange.form == [
                "grant_type": "authorization_code", "client_id": "dravr-mobile", "code": "the-code",
                "redirect_uri": "dravr://auth/callback", "code_verifier": request.codeVerifier,
                "scope": "offline_access",
            ])
        #expect(exchange.header("Authorization") == nil)
        #expect(harness.store.string(for: .accessToken) == "access-1")
        #expect(harness.store.string(for: .refreshToken) == "refresh-1")
        #expect(harness.store.string(for: .user)?.contains("lea@example.com") == true)
        #expect(harness.attest.calls.isEmpty)
        // The Set-Cookie the token route sends is never replayed.
        _ = try await harness.session.send(anyRoute)
        #expect(harness.server.requests.last?.header("Cookie") == nil)
    }

    @Test("a sign-in made while the Keychain cannot be read is the session, and is not read over later")
    func signInWhileStoreUnreadable() async throws {
        let harness = try SessionHarness(signedIn: false)
        harness.store.failsReads = true
        #expect(await harness.session.restore() == .signedOut(.storageUnavailable))
        let state = try await harness.session.signIn(code: "c", request: request(for: harness))
        #expect(state.user?.email == "lea@example.com")
        harness.store.failsReads = false
        #expect(await harness.session.restore().user?.email == "lea@example.com")
        #expect(harness.store.string(for: .refreshToken) == "refresh-1")
    }

    @Test("a pending account signs in with a pending standing")
    func pendingAccount() async throws {
        let harness = try SessionHarness(signedIn: false)
        harness.backend.update { $0.user = UserInfoFixture.pending }
        guard
            case .signedIn(let user, .pending) = try await harness.session.signIn(
                code: "c", request: request(for: harness))
        else {
            Issue.record("expected a pending account")
            return
        }
        #expect(user.activation == .confirmEmail)
    }

    @Test("a first sign-in sends the attestation and keeps the key once accepted")
    func attestation() async throws {
        let harness = try SessionHarness(signedIn: false, attest: ScriptedAppAttest.Script())
        try await harness.session.signIn(code: "c", request: request(for: harness))
        let exchange = try #require(harness.tokenRequests(grant: "authorization_code").first)
        #expect(exchange.form["app_attest_key_id"] == "key-1")
        #expect(exchange.form["app_attest_attestation"] == Data("attestation".utf8).base64EncodedString())
        #expect(exchange.form["app_attest_assertion"] == nil)
        #expect(harness.store.string(for: .appAttestKeyID) == "key-1")
    }

    @Test("a later sign-in sends an assertion, never both kinds")
    func assertion() async throws {
        let harness = try SessionHarness(signedIn: false, attest: ScriptedAppAttest.Script())
        try harness.store.set(Data("key-0".utf8), for: .appAttestKeyID)
        try await harness.session.signIn(code: "c", request: request(for: harness))
        let exchange = try #require(harness.tokenRequests(grant: "authorization_code").first)
        #expect(exchange.form["app_attest_key_id"] == "key-0")
        #expect(exchange.form["app_attest_assertion"] == Data("assertion".utf8).base64EncodedString())
        #expect(exchange.form["app_attest_attestation"] == nil)
        #expect(harness.tokenRequests(grant: "authorization_code").count == 1)
    }

    @Test("a refused assertion drops the key and redeems the same code once with a fresh attestation")
    func refusedAssertionRetries() async throws {
        let harness = try SessionHarness(signedIn: false, attest: ScriptedAppAttest.Script())
        try harness.store.set(Data("key-0".utf8), for: .appAttestKeyID)
        harness.backend.update { $0.codeAnswers = [ScriptedBackend.oauthError(400, "invalid_client")] }

        try await harness.session.signIn(code: "same-code", request: request(for: harness))

        let exchanges = harness.tokenRequests(grant: "authorization_code")
        #expect(exchanges.count == 2)
        #expect(exchanges.map { $0.form["code"] } == ["same-code", "same-code"])
        #expect(exchanges[0].form["app_attest_assertion"] != nil)
        #expect(exchanges[1].form["app_attest_key_id"] == "key-1")
        #expect(exchanges[1].form["app_attest_attestation"] != nil)
        #expect(exchanges[1].form["app_attest_assertion"] == nil)
        #expect(harness.store.string(for: .appAttestKeyID) == "key-1")
        #expect(await harness.session.state.user != nil)
    }

    @Test("when the retry is refused too, the sign-in fails as device integrity and no key is kept")
    func refusedTwice() async throws {
        let harness = try SessionHarness(signedIn: false, attest: ScriptedAppAttest.Script())
        try harness.store.set(Data("key-0".utf8), for: .appAttestKeyID)
        harness.backend.update {
            $0.codeAnswers = [
                ScriptedBackend.oauthError(400, "invalid_client"), ScriptedBackend.oauthError(400, "invalid_client"),
            ]
        }
        let request = try request(for: harness)
        await #expect(throws: SignInError.deviceIntegrityRefused) {
            try await harness.session.signIn(code: "c", request: request)
        }
        #expect(harness.tokenRequests(grant: "authorization_code").count == 2)
        #expect(harness.store.string(for: .appAttestKeyID) == nil)
        #expect(await harness.session.state == .signedOut(nil))
    }

    @Test("a refused attestation is not retried: it is already a fresh key")
    func refusedAttestation() async throws {
        let harness = try SessionHarness(signedIn: false, attest: ScriptedAppAttest.Script())
        harness.backend.update { $0.codeAnswers = [ScriptedBackend.oauthError(400, "invalid_client")] }
        let request = try request(for: harness)
        await #expect(throws: SignInError.deviceIntegrityRefused) {
            try await harness.session.signIn(code: "c", request: request)
        }
        #expect(harness.tokenRequests(grant: "authorization_code").count == 1)
        #expect(harness.store.string(for: .appAttestKeyID) == nil)
    }

    @Test("a device that cannot attest and is refused for it gets the device-integrity error, without a retry")
    func refusedWithoutEvidence() async throws {
        let harness = try SessionHarness(signedIn: false)
        harness.backend.update { $0.codeAnswers = [ScriptedBackend.oauthError(400, "invalid_client")] }
        let request = try request(for: harness)
        await #expect(throws: SignInError.deviceIntegrityRefused) {
            try await harness.session.signIn(code: "c", request: request)
        }
        #expect(harness.tokenRequests(grant: "authorization_code").count == 1)
    }

    @Test("a 401 invalid_client is the client id being refused, which fresh evidence cannot change")
    func unknownClient() async throws {
        let harness = try SessionHarness(signedIn: false, attest: ScriptedAppAttest.Script())
        try harness.store.set(Data("key-0".utf8), for: .appAttestKeyID)
        harness.backend.update { $0.codeAnswers = [ScriptedBackend.oauthError(401, "invalid_client")] }
        let request = try request(for: harness)
        await #expect(
            throws: SignInError.exchange(.oauth(OAuthError(status: 401, code: .invalidClient, description: "d")))
        ) {
            try await harness.session.signIn(code: "c", request: request)
        }
        #expect(harness.tokenRequests(grant: "authorization_code").count == 1)
        #expect(harness.store.string(for: .appAttestKeyID) == "key-0")
    }

    @Test(
        "a refused or failed exchange is reported and leaves nobody signed in",
        arguments: [
            ScriptedBackend.oauthError(400, "invalid_grant"), ScriptedBackend.oauthError(400, "access_denied"),
            ScriptedBackend.oauthError(500, "server_error"), StubResponse.failure(.timedOut),
            StubResponse.json(200, #"{"access_token":"a","token_type":"Bearer","expires_in":1}"#),
            StubResponse.json(200, "not json"),
        ])
    func exchangeFailures(answer: StubResponse) async throws {
        let harness = try SessionHarness(signedIn: false)
        harness.backend.update { $0.codeAnswers = [answer] }
        let request = try request(for: harness)
        do {
            try await harness.session.signIn(code: "c", request: request)
            Issue.record("the sign-in must fail")
        } catch {
            guard case .exchange = error else {
                Issue.record("expected an exchange failure, got \(error)")
                return
            }
        }
        #expect(await harness.session.state == .signedOut(nil))
        #expect(harness.store.string(for: .accessToken) == nil)
    }
}

@Suite("SessionModel")
@MainActor
struct SessionModelTests {
    private func model(_ harness: SessionHarness) throws -> SessionModel {
        SessionModel(
            session: harness.session, configuration: try harness.server.configuration(),
            locale: ClientLocale(preferredLanguages: ["fr"], appLanguage: "fr"))
    }

    /// A web sheet that answers like the hosted page: the code, the state it was sent, the issuer.
    private func hostedPage(_ harness: SessionHarness, code: String = "the-code") -> ScriptedWebAuthentication {
        let issuer = harness.server.baseURL
        return ScriptedWebAuthentication { authorize throws(WebAuthenticationError) in
            let state = URLComponents(url: authorize, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "state" }?.value
            guard let state, let url = URL(string: "dravr://auth/callback?code=\(code)&state=\(state)&iss=\(issuer)")
            else {
                throw .failed(code: -1)
            }
            return url
        }
    }

    @Test("signs in through the web sheet and publishes the user")
    func signsIn() async throws {
        let harness = try SessionHarness(signedIn: false)
        let model = try model(harness)
        #expect(model.state == .restoring)

        await model.signIn(presenting: hostedPage(harness))

        #expect(model.state.user?.email == "lea@example.com")
        #expect(model.signInError == nil)
        #expect(model.isSigningIn == false)
        #expect(harness.tokenRequests(grant: "authorization_code").first?.form["code"] == "the-code")
    }

    @Test("closing the sheet is not an error and redeems nothing")
    func cancelled() async throws {
        let harness = try SessionHarness(signedIn: false)
        let model = try model(harness)
        await model.signIn(
            presenting: ScriptedWebAuthentication { _ throws(WebAuthenticationError) in throw .cancelled })
        #expect(model.signInError == nil)
        #expect(model.state == .restoring)
        #expect(harness.server.requests.isEmpty)
    }

    @Test("a sheet that cannot be shown is reported with the system's code")
    func presentationFailure() async throws {
        let harness = try SessionHarness(signedIn: false)
        let model = try model(harness)
        await model.signIn(
            presenting: ScriptedWebAuthentication { _ throws(WebAuthenticationError) in throw .failed(code: 2) })
        #expect(model.signInError == .presentation(code: 2))
    }

    @Test("a callback this sign-in did not start is refused and redeems nothing")
    func forgedCallback() async throws {
        let harness = try SessionHarness(signedIn: false)
        let model = try model(harness)
        let forged = try #require(
            URL(string: "dravr://auth/callback?code=stolen&state=forged&iss=\(harness.server.baseURL)"))
        await model.signIn(presenting: ScriptedWebAuthentication { _ in forged })
        #expect(model.signInError == .stateMismatch)
        #expect(harness.server.requests.isEmpty)
    }

    @Test("a failed exchange is reported, and the next attempt clears it")
    func exchangeFailureThenSuccess() async throws {
        let harness = try SessionHarness(signedIn: false)
        harness.backend.update { $0.codeAnswers = [ScriptedBackend.oauthError(400, "invalid_grant")] }
        let model = try model(harness)
        await model.signIn(presenting: hostedPage(harness))
        #expect(model.signInError == .exchange(.oauth(OAuthError(status: 400, code: .invalidGrant, description: "d"))))
        #expect(model.state.user == nil)

        await model.signIn(presenting: hostedPage(harness))
        #expect(model.signInError == nil)
        #expect(model.state.user != nil)
    }

    @Test("run restores the stored session and follows a sign-out no view asked for")
    func runFollowsSession() async throws {
        let harness = try SessionHarness()
        let model = try model(harness)
        let running = Task { await model.run() }
        try await eventually { model.state.user != nil }

        // A request deep in the app finds the session ended.
        harness.backend.update { $0.refusesEveryAccessToken = true }
        harness.backend.update { $0.refreshAnswers = [ScriptedBackend.invalidGrant] }
        await #expect(throws: APIError.signedOut) { try await harness.session.send(anyRoute) }
        try await eventually { model.state == .signedOut(.sessionExpired) }

        running.cancel()
        await running.value
    }

    @Test("refresh re-checks the session, and signOut publishes the signed-out state")
    func refreshAndSignOut() async throws {
        let harness = try SessionHarness()
        let model = try model(harness)
        await model.refresh()
        #expect(model.state.user != nil)
        #expect(harness.server.requests(to: "/api/auth/session").count == 1)

        await model.signOut()
        #expect(model.state == .signedOut(.userInitiated))
        #expect(harness.server.requests(to: "/api/auth/logout").count == 1)
    }

    @Test("a sign-out runs beforeSignOut first, once, and a second one asked meanwhile does nothing")
    func signOutOnce() async throws {
        let harness = try SessionHarness()
        let (started, startedSignal) = AsyncStream<Void>.makeStream()
        let (release, releaseSignal) = AsyncStream<Void>.makeStream()
        let calls = Mutex(0)
        let model = SessionModel(
            session: harness.session, configuration: try harness.server.configuration(),
            locale: ClientLocale(preferredLanguages: ["fr"], appLanguage: "fr"),
            beforeSignOut: {
                calls.withLock { $0 += 1 }
                startedSignal.yield()
                for await _ in release {
                    return
                }
            })
        await model.refresh()

        let first = Task { await model.signOut() }
        for await _ in started {
            break
        }
        #expect(model.isSigningOut)
        #expect(harness.server.requests(to: "/api/auth/logout").isEmpty)
        await model.signOut()
        releaseSignal.yield()
        await first.value

        #expect(calls.withLock { $0 } == 1)
        #expect(!model.isSigningOut)
        #expect(model.state == .signedOut(.userInitiated))
        #expect(harness.server.requests(to: "/api/auth/logout").count == 1)
    }
}
