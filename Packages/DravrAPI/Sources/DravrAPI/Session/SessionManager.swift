// ABOUTME: The actor that owns the session: tokens, the signed-in user, refresh, sign-in and sign-out.
// ABOUTME: Refresh is single-flight, a 401 is retried once after it, and only a refused refresh signs out.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrFoundation
import Foundation
import OSLog

/// The owner of the session.
///
/// Every authenticated call goes through ``send(_:)`` or ``open(_:)``:
///
/// ```swift
/// let session = SessionManager(client: client, store: KeychainStore(), evidence: evidence)
/// await session.restore()
/// let rooms = try await session.send(APIRequest(.get, "/api/chat/conversations")).decode(ConversationList.self)
/// ```
///
/// What a status means here:
///
/// - **401**: the access token was not accepted. The refresh token is exchanged once, shared by
///   every request that failed at the same time, and the request is retried once. A second 401,
///   or a refresh the server refuses (`400 invalid_grant`), ends the session.
/// - **403**: never ends the session. `AccountPending` and `AccountSuspended` change the
///   standing of ``state``; every 403 is thrown with its typed ``APIError/refusal``.
/// - **5xx, 429, no network**: the session is kept and the error is thrown.
///
/// Refresh tokens are single-use, and presenting one twice revokes the whole family. That is why
/// only one exchange is ever in flight and why its successor is stored before any waiting
/// request is released.
public actor SessionManager {
    /// How a refresh ended.
    private enum RefreshOutcome: Sendable {
        case refreshed(accessToken: String)
        case signedOut
        case failed(APIError)
    }

    private let endpoints: AuthEndpoints
    private let client: APIClient
    private let store: SessionStore
    private let exchange: CodeExchange

    private var session: StoredSession?
    private var standing = AccountStanding.active
    /// Whether the store has been read, or a sign-in or sign-out has replaced what it held.
    private var loaded = false
    /// Whether the last read of the store failed. The store is then read again on the next call:
    /// a launch before the device's first unlock cannot read the Keychain, and can a moment later.
    private var storeUnreadable = false
    private var lastSignOut: SignOutReason?
    /// The one refresh in flight. An unstructured task on purpose: it must run to its end, and
    /// store the successor token, even when the request that started it is cancelled.
    private var refreshTask: Task<RefreshOutcome, Never>?
    /// Bumped whenever the session ends, so a refresh that was in flight at that moment does not
    /// bring the session back.
    private var epoch = 0
    private var observers: [Int: AsyncStream<AuthState>.Continuation] = [:]
    private var nextObserverID = 0

    /// Creates the session owner.
    ///
    /// - Parameters:
    ///   - client: the API client for the configured server.
    ///   - store: where the tokens and the user are kept; ``KeychainStore`` in the app.
    ///   - evidence: this install's App Attest evidence for the code exchange.
    public init(client: APIClient, store: any SecureStore, evidence: DeviceEvidenceProvider) {
        self.client = client
        self.endpoints = AuthEndpoints(client: client)
        self.store = SessionStore(store: store)
        self.exchange = CodeExchange(endpoints: endpoints, evidence: evidence)
    }

    /// The current state.
    public var state: AuthState {
        guard loaded else {
            return storeUnreadable ? .signedOut(.storageUnavailable) : .restoring
        }
        guard let session else {
            return .signedOut(lastSignOut)
        }
        return .signedIn(session.user, standing: standing)
    }

    /// The current state followed by every later change, until the consumer stops iterating.
    public func states() -> AsyncStream<AuthState> {
        let id = nextObserverID
        nextObserverID += 1
        let (stream, continuation) = AsyncStream.makeStream(of: AuthState.self, bufferingPolicy: .bufferingNewest(1))
        observers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeObserver(id) }
        }
        continuation.yield(state)
        return stream
    }

    /// The signed-in user, read from the stored session with no call to the server; `nil` when
    /// nobody is signed in or the store cannot be read yet.
    ///
    /// A launch the system makes only to deliver a notification action starts no view, so nothing
    /// has run ``restore()`` when the action arrives: this reads the store itself, as `restore()`
    /// does first, and never waits on the network.
    public func restoredUser() -> UserInfo? {
        loadIfNeeded()
        return session?.user
    }

    /// Reads the stored session and checks it with the server (`GET /api/auth/session`).
    ///
    /// A stored session is published at once, so the app opens offline. The server's answer then
    /// refreshes the access token and the user; a transport failure, a 5xx or a 403 keeps what
    /// was stored. Call it at cold start and again whenever the app returns to the foreground.
    ///
    /// A store that cannot be read (the Keychain before the device's first unlock) reports
    /// ``SignOutReason/storageUnavailable`` and deletes nothing; the next call reads it again.
    @discardableResult
    public func restore() async -> AuthState {
        loadIfNeeded()
        guard session != nil else {
            return state
        }
        do {
            let restoredEpoch = epoch
            let response = try await authorized { (token: String) async throws(APIError) -> SessionResponse in
                try await self.endpoints.session(accessToken: token)
            }
            if restoredEpoch == epoch, var current = session {
                current.accessToken = response.accessToken
                current.user = response.user
                adopt(current)
            }
        } catch .signedOut {
            Log.logger(.session).notice("session check: the server no longer accepts the stored session")
        } catch {
            Log.logger(.session).notice(
                "session check did not complete (\(error.logLabel, privacy: .public)); keeping the stored session")
        }
        return state
    }

    /// Redeems the authorization code a hosted sign-in returned with, and starts the session.
    ///
    /// The exchange carries this install's App Attest evidence when the device can attest, with
    /// one retry on a refused assertion; see ``DeviceEvidenceProvider``.
    ///
    /// - Throws: ``SignInError/deviceIntegrityRefused`` when the server refuses the evidence, or
    ///   refuses a sign-in without any; ``SignInError/exchange(_:)`` for any other failure.
    @discardableResult
    public func signIn(code: String, request: SignInRequest) async throws(SignInError) -> AuthState {
        loadIfNeeded()
        let response: TokenResponse
        do {
            response = try await exchange.redeem(code: code, codeVerifier: request.codeVerifier)
        } catch {
            if CodeExchange.isRefusedEvidence(error) {
                throw .deviceIntegrityRefused
            }
            throw .exchange(error)
        }
        guard let user = response.user else {
            throw .exchange(.decoding(type: String(describing: UserInfo.self), requestID: nil))
        }
        epoch += 1
        lastSignOut = nil
        adopt(StoredSession(accessToken: response.accessToken, refreshToken: response.refreshToken, user: user))
        return state
    }

    /// Exchanges the refresh token now, whether or not the access token has lapsed.
    ///
    /// A pending account's waiting screen uses it: the refresh response carries the user's
    /// current status, while `GET /api/auth/session` answers 403 until the account is active.
    ///
    /// - Throws: ``APIError/signedOut`` when the session ended; the refresh's own error when the
    ///   server could not be reached or failed, in which case the session is kept.
    public func renew() async throws(APIError) {
        loadIfNeeded()
        guard session != nil else {
            throw .signedOut
        }
        switch await refreshOnce() {
        case .refreshed: return
        case .signedOut: throw .signedOut
        case .failed(let error): throw error
        }
    }

    /// Sends an authenticated request and returns its body.
    ///
    /// - Throws: ``APIError``. ``APIError/signedOut`` means the session ended.
    public func send(_ request: APIRequest) async throws(APIError) -> APIResponse {
        try await authorized { (token: String) async throws(APIError) -> APIResponse in
            try await self.client.send(request, accessToken: token)
        }
    }

    /// Sends an authenticated request and returns its body as a stream (a chat turn).
    ///
    /// The status is known before the first body byte, so a 401 is refreshed and retried exactly
    /// as in ``send(_:)``; nothing is replayed once the stream is handed over.
    ///
    /// - Throws: ``APIError``. ``APIError/signedOut`` means the session ended.
    public func open(_ request: APIRequest) async throws(APIError) -> APIStream {
        try await authorized { (token: String) async throws(APIError) -> APIStream in
            try await self.client.open(request, accessToken: token)
        }
    }

    /// Signs out: forgets the session on this device, then asks the server to revoke the refresh
    /// token's family. The device is signed out whether or not the server could be told.
    ///
    /// Unregister the push device before calling this: that call needs the access token.
    public func signOut() async {
        await signOut(reason: .userInitiated)
    }

    /// Ends the session of the account the person just deleted, so the signed-out screen says the
    /// account is gone and shows `receipt`. The server has already ended every session; it is
    /// still asked to revoke this one's refresh token, the same way a sign-out asks.
    public func signOutDeletedAccount(receipt: DeletionReceipt) async {
        await signOut(reason: .accountDeleted(receipt))
    }

    private func signOut(reason: SignOutReason) async {
        loadIfNeeded()
        let refreshToken = session?.refreshToken
        endSession(reason)
        do {
            try await endpoints.logout(refreshToken: refreshToken)
        } catch {
            Log.logger(.session).notice(
                "logout was not confirmed by the server (\(error.logLabel, privacy: .public))")
        }
    }

    // MARK: - Authorized calls

    /// Runs `operation` with the access token, refreshing and retrying once on a 401.
    private func authorized<Value: Sendable>(
        _ operation: (String) async throws(APIError) -> Value
    ) async throws(APIError) -> Value {
        loadIfNeeded()
        guard let token = session?.accessToken else {
            throw .signedOut
        }
        do {
            return try await operation(token)
        } catch {
            guard error.isUnauthorized else {
                noteRefusal(error)
                throw error
            }
        }
        let renewed = try await tokenAfterRefusal(of: token)
        do {
            return try await operation(renewed)
        } catch {
            if error.isUnauthorized {
                // The token the server just issued was refused too: renewing again would loop.
                endSession(.sessionExpired)
                throw .signedOut
            }
            noteRefusal(error)
            throw error
        }
    }

    /// The token to retry with after the server refused `refused`.
    private func tokenAfterRefusal(of refused: String) async throws(APIError) -> String {
        guard let current = session?.accessToken else {
            throw .signedOut
        }
        // Another request already renewed the session while this one was in flight.
        if current != refused {
            return current
        }
        switch await refreshOnce() {
        case .refreshed(let accessToken): return accessToken
        case .signedOut: throw .signedOut
        case .failed(let error): throw error
        }
    }

    /// Records what a 403 says about the account. The session is never touched.
    private func noteRefusal(_ error: APIError) {
        switch error.refusal {
        case .accountPending: setStanding(.pending)
        case .accountSuspended: setStanding(.suspended)
        default: break
        }
    }

    // MARK: - Refresh

    private func refreshOnce() async -> RefreshOutcome {
        if let refreshTask {
            return await refreshTask.value
        }
        let task = Task { await self.performRefresh() }
        refreshTask = task
        return await task.value
    }

    private func performRefresh() async -> RefreshOutcome {
        defer { refreshTask = nil }
        guard let current = session else {
            return .signedOut
        }
        guard let refreshToken = current.refreshToken else {
            endSession(.sessionExpired)
            return .signedOut
        }
        let startedEpoch = epoch
        do {
            let response = try await endpoints.refresh(refreshToken: refreshToken)
            guard startedEpoch == epoch else {
                return .signedOut
            }
            adopt(
                StoredSession(
                    accessToken: response.accessToken,
                    refreshToken: response.refreshToken ?? refreshToken,
                    user: response.user ?? current.user))
            return .refreshed(accessToken: response.accessToken)
        } catch {
            guard startedEpoch == epoch else {
                return .signedOut
            }
            guard case .oauth(let refusal) = error, refusal.status == HTTPStatus.badRequest else {
                return .failed(error)
            }
            switch refusal.code {
            case .invalidGrant:
                endSession(.sessionExpired)
                return .signedOut
            case .accessDenied:
                // The server spends the presented token before it checks the account, so a
                // suspended account is left with no token to try again with.
                endSession(.accountSuspended)
                return .signedOut
            default:
                return .failed(error)
            }
        }
    }

    // MARK: - State

    /// Reads the stored session, once. A read that fails is not the answer: nothing is marked as
    /// loaded, so the next call reads again and the session comes back when the store does.
    private func loadIfNeeded() {
        guard !loaded else {
            return
        }
        let previous = state
        do {
            session = try store.load()
            if let session {
                standing = AccountStanding(session.user.userStatus)
            }
            loaded = true
            storeUnreadable = false
        } catch {
            if !storeUnreadable {
                Log.logger(.session).error(
                    "stored session unreadable (\(String(describing: error), privacy: .public))")
            }
            storeUnreadable = true
        }
        if state != previous {
            publish()
        }
    }

    /// Makes `adopted` the session, in memory and in the Keychain, and publishes the change.
    private func adopt(_ adopted: StoredSession) {
        markLoaded()
        session = adopted
        standing = AccountStanding(adopted.user.userStatus)
        do {
            try store.save(adopted)
        } catch {
            // The session continues in memory. A relaunch reads what the Keychain last held.
            Log.logger(.session).error(
                "session not stored (\(String(describing: error), privacy: .public))")
        }
        publish()
    }

    private func setStanding(_ updated: AccountStanding) {
        guard session != nil, standing != updated else {
            return
        }
        standing = updated
        publish()
    }

    private func endSession(_ reason: SignOutReason) {
        markLoaded()
        epoch += 1
        session = nil
        standing = .active
        lastSignOut = reason
        do {
            try store.clear()
        } catch {
            Log.logger(.session).error(
                "stored session not removed (\(String(describing: error), privacy: .public))")
        }
        publish()
    }

    /// A sign-in or a sign-out decides the session by itself, whatever the store could be read as.
    private func markLoaded() {
        loaded = true
        storeUnreadable = false
    }

    private func publish() {
        let current = state
        for continuation in observers.values {
            continuation.yield(current)
        }
    }

    private func removeObserver(_ id: Int) {
        observers[id] = nil
    }
}
