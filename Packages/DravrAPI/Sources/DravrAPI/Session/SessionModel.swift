// ABOUTME: The observable session for SwiftUI: the auth state, and the sign-in and sign-out actions.
// ABOUTME: A thin main-actor face over SessionManager; it holds no token and decides nothing about them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrFoundation
import Foundation
import OSLog
public import Observation

/// What the app's root view renders from.
///
/// ```swift
/// @State private var model: SessionModel
/// @Environment(\.webAuthenticationSession) private var webAuthenticationSession
///
/// var body: some View {
///     content(for: model.state)
///         .task { await model.run() }
/// }
///
/// Button("auth.sign-in") {
///     Task { await model.signIn(presenting: SystemWebAuthentication(webAuthenticationSession)) }
/// }
/// ```
///
/// There is no password form: the password is typed on the server's hosted page, inside the
/// system's web authentication session, and never reaches the app.
@MainActor
@Observable
public final class SessionModel {
    /// Whether someone is signed in. Starts as ``AuthState/restoring``.
    public private(set) var state = AuthState.restoring
    /// Why the last sign-in attempt failed, cleared when the next one starts. `nil` after the
    /// person closed the sign-in sheet: that is not a failure.
    public private(set) var signInError: SignInError?
    /// Whether a sign-in is under way, to disable the button that started it.
    public private(set) var isSigningIn = false
    /// Whether a sign-out is under way. Its `beforeSignOut` waits on the network, so the root shows
    /// the wordmark until it ends rather than an account that looks signed in, and a second
    /// sign-out asked meanwhile does nothing.
    public private(set) var isSigningOut = false
    /// How many session checks have started: the launch's, then one per return to the
    /// foreground. A prompt the person dismissed comes back at the next one, which an unchanged
    /// ``state`` cannot announce. Counted when a check starts, so a prompt closed while one is in
    /// flight stays closed when it ends.
    public private(set) var sessionChecks = 0

    private let session: SessionManager
    private let configuration: AppConfiguration
    private let locale: ClientLocale
    private let random: any RandomBytesGenerating
    private let beforeSignOut: @Sendable () async -> Void

    /// Creates the model.
    ///
    /// - Parameters:
    ///   - session: the owner of the session.
    ///   - configuration: the server the app talks to, where the hosted sign-in page lives.
    ///   - locale: the language the hosted page is asked to speak.
    ///   - random: the source of the PKCE verifier and `state`.
    ///   - beforeSignOut: what a sign-out does first, while the session still holds its token: the
    ///     app stops the pushes to this install. The sign-out goes on whatever it does.
    public init(
        session: SessionManager,
        configuration: AppConfiguration,
        locale: ClientLocale,
        random: any RandomBytesGenerating = SystemRandomBytes(),
        beforeSignOut: @escaping @Sendable () async -> Void = {}
    ) {
        self.session = session
        self.configuration = configuration
        self.locale = locale
        self.random = random
        self.beforeSignOut = beforeSignOut
    }

    /// Restores the stored session, then mirrors every change of the session into ``state``
    /// until the surrounding task is cancelled. Run it once, from the root view's `.task`.
    ///
    /// Changes include the ones no view asked for: a request deep in the app that finds the
    /// session ended moves ``state`` to signed out.
    public func run() async {
        let session = session
        let states = await session.states()
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.checkSession() }
            for await next in states {
                state = next
            }
        }
    }

    /// Checks the session with the server again. Call it when the app returns to the foreground.
    public func refresh() async {
        await checkSession()
    }

    private func checkSession() async {
        sessionChecks += 1
        state = await session.restore()
    }

    /// Signs in on the server's hosted page, shown by `web`.
    ///
    /// On success ``state`` becomes signed in. On failure ``signInError`` says why. Closing the
    /// sheet changes nothing.
    public func signIn(presenting web: some WebAuthenticating) async {
        guard !isSigningIn else {
            return
        }
        isSigningIn = true
        signInError = nil
        defer { isSigningIn = false }
        do {
            try await attemptSignIn(presenting: web)
        } catch {
            signInError = error
            Log.logger(.session).error("sign-in failed: \(error.logLabel, privacy: .public)")
        }
    }

    private func attemptSignIn(presenting web: some WebAuthenticating) async throws(SignInError) {
        let request = try HostedSignIn.begin(configuration: configuration, locale: locale, random: random)
        guard let callback = try await callback(of: request, presenting: web) else {
            return
        }
        let code = try HostedSignIn.readCallback(callback, for: request)
        state = try await session.signIn(code: code, request: request)
    }

    /// Signs out on this device and revokes the session on the server, after ``init``'s
    /// `beforeSignOut`.
    public func signOut() async {
        guard !isSigningOut else {
            return
        }
        isSigningOut = true
        defer { isSigningOut = false }
        await beforeSignOut()
        await session.signOut()
        state = await session.state
    }

    /// Shows the hosted page and returns where it redirected to, or `nil` when the person
    /// closed it.
    private func callback(
        of request: SignInRequest,
        presenting web: some WebAuthenticating
    ) async throws(SignInError) -> URL? {
        do {
            return try await web.authenticate(
                at: request.authorizeURL, callbackScheme: FirstPartyClient.callbackScheme)
        } catch {
            switch error {
            case .cancelled: return nil
            case .failed(let code): throw .presentation(code: code)
            }
        }
    }
}
