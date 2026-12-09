// ABOUTME: Which screen the app shows for a session state: launch, sign-in, the waiting, suspended or accept screen, or the product.
// ABOUTME: Also reads a failed sign-in as the one thing a person can do about it; the screens word both.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// The screen the app's root shows.
///
/// The session's state alone decides it, so every path that changes the session (a launch, a
/// sign-in, a 403 deep in a feature, a refresh refused because the account was suspended) lands
/// on the right screen without the feature that met it knowing about screens:
///
/// ```swift
/// switch AccountGate(sessionModel.state) {
/// case .restoring: WordmarkView()
/// case .signIn(let reason): SignInView(reason: reason)
/// case .pending(let user): PendingView(user: user)
/// case .suspended(let user): SuspendedView(user: user)
/// case .legal(let user, let required): LegalGateScreen(user: user, required: required)
/// case .active(let user): SignedInShell(user: user)
/// }
/// ```
///
/// A pending, suspended or legally blocked account keeps its session (a 403 never ends one), so
/// its screen offers to sign out. A suspension the server announced by refusing the refresh has
/// already ended the session: that screen has no user and offers to sign in instead.
public enum AccountGate: Equatable, Sendable {
    /// The stored session has not been read yet.
    case restoring
    /// Nobody is signed in. The reason the last session ended, when one did, is said once on the
    /// sign-in screen.
    case signIn(SignOutReason?)
    /// Signed in, waiting for email confirmation or an admin's review. Chat, plan and every other
    /// active-only route must not be called: the server answers them 401, which ends the session.
    case pending(UserInfo)
    /// Suspended. `nil` when the suspension ended the session.
    case suspended(UserInfo?)
    /// Signed in, and refused until the account accepts the current Terms and Privacy Policy:
    /// the accept screen, with the requirement it shows (`nil` until a session read says it).
    /// An acceptance owed during a notice period does not land here; the product stays open and
    /// offers it (``LegalNotice``).
    case legal(UserInfo, LegalRequirement?)
    /// Signed in and in good standing: the product.
    case active(UserInfo)

    /// The screen for `state`.
    public init(_ state: AuthState) {
        switch state {
        case .restoring:
            self = .restoring
        case .signedOut(.accountSuspended):
            self = .suspended(nil)
        case .signedOut(let reason):
            self = .signIn(reason)
        case .signedIn(let user, .active):
            self = .active(user)
        case .signedIn(let user, .pending):
            self = .pending(user)
        case .signedIn(let user, .suspended):
            self = .suspended(user)
        case .signedIn(let user, .legalAcceptanceRequired(let required)):
            self = .legal(user, required)
        }
    }
}

/// What a failed sign-in asks of the person, which is all the sign-in screen says about it.
///
/// The causes are many (a refused authorization, a state or issuer mismatch, a failed exchange)
/// and the log names each one; the person can act on three: update the device when its integrity
/// was refused, reconnect when it is offline, and otherwise try again.
public enum SignInFailure: Equatable, Sendable {
    /// The server refused this device's App Attest evidence.
    case deviceNotVerified
    /// The device could not reach the server.
    case offline
    /// Anything else: trying again is the remedy.
    case failed

    /// Reads `error` as the action it asks for.
    public init(_ error: SignInError) {
        switch error {
        case .deviceIntegrityRefused:
            self = .deviceNotVerified
        case .exchange(.transport(.offline)), .exchange(.transport(.timedOut)), .exchange(.transport(.connection)):
            self = .offline
        case .invalidAuthorizeURL, .presentation, .foreignCallback, .stateMismatch, .issuerMismatch, .refused,
            .missingCode, .exchange:
            self = .failed
        }
    }
}
