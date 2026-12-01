// ABOUTME: Tests for session restore and sign-out: what is kept offline, what a 401, 403 and 5xx do at launch.
// ABOUTME: Runs SessionManager on the live transport against the scripted backend.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@Suite("Session restore")
struct SessionRestoreTests {
    @Test("starts as restoring, before the store is read")
    func initialState() async throws {
        let harness = try SessionHarness()
        #expect(await harness.session.state == .restoring)
    }

    @Test("reads the stored user before any restore, without calling the server")
    func restoredUserBeforeRestore() async throws {
        let harness = try SessionHarness()
        #expect(await harness.session.state == .restoring)
        #expect(await harness.session.restoredUser()?.email == "lea@example.com")
        #expect(harness.server.requests.isEmpty)
    }

    @Test("has no restored user when nothing is stored")
    func noRestoredUser() async throws {
        let harness = try SessionHarness(signedIn: false)
        #expect(await harness.session.restoredUser() == nil)
    }

    @Test("with nothing stored, nobody is signed in and the server is not called")
    func nothingStored() async throws {
        let harness = try SessionHarness(signedIn: false)
        #expect(await harness.session.restore() == .signedOut(nil))
        #expect(harness.server.requests.isEmpty)
    }

    @Test("restores the user and stores the fresh access token the session route returns")
    func restores() async throws {
        let harness = try SessionHarness()
        harness.backend.update { $0.user = UserInfoFixture.pending.replacingOccurrences(of: "pending", with: "active") }
        harness.backend.update {
            $0.sessionAnswers = [.json(200, #"{"user":\#($0.user),"access_token":"access-slid","csrf_token":"c"}"#)]
        }
        let state = await harness.session.restore()
        #expect(state.user?.email == "marc@example.com")
        #expect(harness.store.string(for: .accessToken) == "access-slid")
        #expect(harness.store.string(for: .refreshToken) == "refresh-1")
        let sessionRequest = try #require(harness.server.requests(to: "/api/auth/session").first)
        #expect(sessionRequest.bearer == "access-1")
        #expect(sessionRequest.method == "GET")
    }

    @Test(
        "keeps the stored session when the server cannot be reached",
        arguments: [URLError.Code.notConnectedToInternet, .timedOut, .cannotConnectToHost])
    func offline(code: URLError.Code) async throws {
        let harness = try SessionHarness()
        harness.backend.update { $0.sessionAnswers = [.failure(code)] }
        let state = await harness.session.restore()
        #expect(state.user?.email == "lea@example.com")
        #expect(state == .signedIn(try UserInfoFixture.decode(UserInfoFixture.active), standing: .active))
        #expect(harness.store.string(for: .accessToken) == "access-1")
    }

    @Test("keeps the stored session on a server fault or a rate limit", arguments: [500, 502, 503, 429])
    func serverFault(status: Int) async throws {
        let harness = try SessionHarness()
        harness.backend.update { $0.sessionAnswers = [ScriptedBackend.apiError(status, "InternalError")] }
        #expect(await harness.session.restore().user != nil)
        #expect(harness.store.string(for: .refreshToken) == "refresh-1")
    }

    @Test("a pending account stays signed in, with a pending standing")
    func pending() async throws {
        let harness = try SessionHarness()
        harness.backend.update { $0.sessionAnswers = [ScriptedBackend.apiError(403, "AccountPending")] }
        let state = await harness.session.restore()
        #expect(state == .signedIn(try UserInfoFixture.decode(UserInfoFixture.active), standing: .pending))
        #expect(harness.store.string(for: .accessToken) == "access-1")
    }

    @Test("the standing comes from the stored user's status before the server answers")
    func standingFromStoredUser() async throws {
        let harness = try SessionHarness()
        try harness.store.set(Data(UserInfoFixture.pending.utf8), for: .user)
        harness.backend.update { $0.sessionAnswers = [.failure(.notConnectedToInternet)] }
        guard case .signedIn(_, let standing) = await harness.session.restore() else {
            Issue.record("expected a signed-in state")
            return
        }
        #expect(standing == .pending)
    }

    @Test("a lapsed access token is renewed during restore, without signing out")
    func lapsedAccessToken() async throws {
        let harness = try SessionHarness()
        try harness.store.set(Data("access-lapsed".utf8), for: .accessToken)
        let state = await harness.session.restore()
        #expect(state.user != nil)
        #expect(harness.store.string(for: .accessToken) == "access-2")
        #expect(harness.store.string(for: .refreshToken) == "refresh-2")
        #expect(harness.server.requests(to: "/api/auth/session").map(\.bearer) == ["access-lapsed", "access-2"])
    }

    @Test("a session the server no longer renews ends, and the store is emptied")
    func expired() async throws {
        let harness = try SessionHarness()
        try harness.store.set(Data("access-lapsed".utf8), for: .accessToken)
        try harness.store.set(Data("refresh-revoked".utf8), for: .refreshToken)
        #expect(await harness.session.restore() == .signedOut(.sessionExpired))
        for key in [SecureStoreKey.accessToken, .refreshToken, .user] {
            #expect(harness.store.string(for: key) == nil)
        }
    }

    @Test("an incomplete or unreadable stored session reads as signed out")
    func incomplete() async throws {
        let missingUser = try SessionHarness()
        try missingUser.store.remove(.user)
        #expect(await missingUser.session.restore() == .signedOut(nil))

        let missingToken = try SessionHarness()
        try missingToken.store.remove(.accessToken)
        #expect(await missingToken.session.restore() == .signedOut(nil))

        let corruptUser = try SessionHarness()
        try corruptUser.store.set(Data("{not json".utf8), for: .user)
        #expect(await corruptUser.session.restore() == .signedOut(nil))
        #expect(corruptUser.server.requests.isEmpty)
    }

    @Test("a Keychain that cannot be read reports storage unavailable, deletes nothing and is read again")
    func storageUnavailable() async throws {
        let harness = try SessionHarness()
        harness.store.failsReads = true
        #expect(await harness.session.restore() == .signedOut(.storageUnavailable))
        #expect(await harness.session.restore() == .signedOut(.storageUnavailable))
        await #expect(throws: APIError.signedOut) {
            try await harness.session.send(anyRoute)
        }
        #expect(harness.server.requests.isEmpty)

        harness.store.failsReads = false
        for key in [SecureStoreKey.accessToken, .refreshToken, .user] {
            #expect(harness.store.string(for: key) != nil)
        }
        #expect(harness.store.string(for: .refreshToken) == "refresh-1")
        let restored = await harness.session.restore()
        #expect(restored == .signedIn(try UserInfoFixture.decode(UserInfoFixture.active), standing: .active))
        #expect(try await harness.session.send(anyRoute).status == 200)
    }

    @Test("an authenticated call brings the session back once the Keychain can be read")
    func storageRecoversOnCall() async throws {
        let harness = try SessionHarness()
        harness.store.failsReads = true
        await #expect(throws: APIError.signedOut) {
            try await harness.session.send(anyRoute)
        }
        #expect(await harness.session.state == .signedOut(.storageUnavailable))

        harness.store.failsReads = false
        #expect(try await harness.session.send(anyRoute).status == 200)
        #expect(await harness.session.state.user?.email == "lea@example.com")
    }

    @Test("observers see storage unavailable, then the session when the Keychain can be read")
    func storageRecoveryIsPublished() async throws {
        let harness = try SessionHarness()
        var states = await harness.session.states().makeAsyncIterator()
        #expect(await states.next() == .restoring)
        harness.store.failsReads = true
        await harness.session.restore()
        #expect(await states.next() == .signedOut(.storageUnavailable))
        await harness.session.restore()
        harness.store.failsReads = false
        harness.backend.update { $0.sessionAnswers = [.failure(.notConnectedToInternet)] }
        await harness.session.restore()
        #expect(await states.next()?.user?.email == "lea@example.com")
    }

    @Test("signing out while the Keychain cannot be read stays signed out for the process")
    func signOutWhileUnreadable() async throws {
        let harness = try SessionHarness()
        harness.store.failsReads = true
        await harness.session.restore()
        await harness.session.signOut()
        harness.store.failsReads = false
        #expect(await harness.session.restore() == .signedOut(.userInitiated))
    }

    @Test("an authenticated call reads the stored session by itself")
    func lazyLoad() async throws {
        let harness = try SessionHarness()
        let response = try await harness.session.send(anyRoute)
        #expect(response.status == 200)
        #expect(await harness.session.state.user != nil)
    }

    @Test("without a session an authenticated call is refused before anything is sent")
    func signedOutCall() async throws {
        let harness = try SessionHarness(signedIn: false)
        await #expect(throws: APIError.signedOut) {
            try await harness.session.send(anyRoute)
        }
        await #expect(throws: APIError.signedOut) {
            _ = try await harness.session.open(anyRoute)
        }
        await #expect(throws: APIError.signedOut) {
            try await harness.session.renew()
        }
        #expect(harness.server.requests.isEmpty)
    }
}

@Suite("Sign-out")
struct SignOutTests {
    @Test("a deleted account ends with its receipt, revokes the token and empties the store")
    func deletedAccount() async throws {
        let harness = try SessionHarness()
        await harness.session.restore()
        let receipt = DeletionReceipt(id: "fb572f1a", seq: 7, hash: "c0ffee")
        await harness.session.signOutDeletedAccount(receipt: receipt)

        #expect(await harness.session.state == .signedOut(.accountDeleted(receipt)))
        #expect(await harness.session.restore() == .signedOut(.accountDeleted(receipt)))
        let logout = try #require(harness.server.requests(to: "/api/auth/logout").first)
        #expect(logout.bodyText == #"{"refresh_token":"refresh-1"}"#)
    }

    @Test("hands the refresh token back, with no bearer, and empties the store")
    func signsOut() async throws {
        let harness = try SessionHarness()
        await harness.session.restore()
        await harness.session.signOut()

        #expect(await harness.session.state == .signedOut(.userInitiated))
        let logout = try #require(harness.server.requests(to: "/api/auth/logout").first)
        #expect(logout.method == "POST")
        #expect(logout.bodyText == #"{"refresh_token":"refresh-1"}"#)
        #expect(logout.header("Authorization") == nil)
        #expect(logout.header("Content-Type") == "application/json")
        for key in [SecureStoreKey.accessToken, .refreshToken, .user] {
            #expect(harness.store.string(for: key) == nil)
        }
    }

    @Test("signs out on the device even when the server cannot be told")
    func serverUnreachable() async throws {
        for answer in [StubResponse.failure(.notConnectedToInternet), ScriptedBackend.apiError(500, "DatabaseError")] {
            let harness = try SessionHarness()
            harness.backend.update { $0.logoutAnswers = [answer] }
            await harness.session.signOut()
            #expect(await harness.session.state == .signedOut(.userInitiated))
            #expect(harness.store.string(for: .refreshToken) == nil)
        }
    }

    @Test("with no session, logout still clears the server's side and sends no token")
    func nothingToRevoke() async throws {
        let harness = try SessionHarness(signedIn: false)
        await harness.session.signOut()
        let logout = try #require(harness.server.requests(to: "/api/auth/logout").first)
        #expect(logout.body.isEmpty)
        #expect(await harness.session.state == .signedOut(.userInitiated))
    }

    @Test("a store that refuses the removal still ends the session in memory")
    func unwritableStore() async throws {
        let harness = try SessionHarness()
        await harness.session.restore()
        harness.store.failsWrites = true
        await harness.session.signOut()
        #expect(await harness.session.state == .signedOut(.userInitiated))
        await #expect(throws: APIError.signedOut) {
            try await harness.session.send(anyRoute)
        }
    }

    @Test("every observer sees the session end")
    func observers() async throws {
        let harness = try SessionHarness()
        await harness.session.restore()
        var first = await harness.session.states().makeAsyncIterator()
        var second = await harness.session.states().makeAsyncIterator()
        #expect(await first.next()?.user != nil)
        #expect(await second.next()?.user != nil)
        await harness.session.signOut()
        #expect(await first.next() == .signedOut(.userInitiated))
        #expect(await second.next() == .signedOut(.userInitiated))
    }
}
