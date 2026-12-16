// ABOUTME: Where an account sign-in stands, from the credentials to the provider's page, and why one failed.
// ABOUTME: The values AccountSignInModel publishes; the sheet draws each phase and words each failure.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// What the person types to sign in to a provider.
///
/// It is sent in one request and kept nowhere; its description never shows the password.
public struct AccountCredentials: Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    /// The email or username, as the provider's form takes it (``AccountSignInTarget/identifier``).
    public let identifier: String
    /// The password.
    public let password: String

    /// Creates the credentials.
    public init(identifier: String, password: String) {
        self.identifier = identifier
        self.password = password
    }

    /// A description that names nothing the person typed.
    public var description: String {
        "AccountCredentials(redacted)"
    }

    /// The same redacted description.
    public var debugDescription: String {
        description
    }

    /// Whether both fields hold something: the server refuses an empty one.
    public var isComplete: Bool {
        !identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty
    }
}

/// Where an account sign-in starts.
public enum AccountSignInStart: Equatable, Sendable {
    /// On the credentials form, the platform's order.
    case credentials
    /// On the provider's own page, for a person sent to the app because the server's sign-in was
    /// stopped there (a connect link): the credentials would only meet the same robot check.
    case providerPage
}

/// Where an account sign-in stands.
public enum AccountSignInPhase: Equatable, Sendable {
    /// The credentials form is on screen.
    case credentials
    /// The server is signing in at the provider, or the provider's page is being found.
    case signingIn
    /// The provider asks which second factor to use.
    case twoFactorChoice([TwoFactorOption])
    /// The person chose to approve on their phone, and the provider waits for it.
    case approval
    /// The provider waits for the person to tap `number` on their phone; `nil` when it showed no
    /// number and only waits for an approval. The sign-in asks again until it moves on.
    case numberMatch(String?)
    /// The provider asks for a code. `rejected` when it refused the previous one.
    case code(rejected: Bool)
    /// A code or a second-factor choice is on its way to the provider.
    case verifying
    /// The provider's own sign-in page is open in the app's web view.
    case providerPage(BrowserSignIn)
    /// The provider stopped at a robot check; its page at `url` shows it for the person to answer.
    case takeover(URL)
    /// The session the provider's page opened is on its way to the server.
    case handingOver
    /// The provider is connected and the cards have been read again.
    case connected
    /// The sign-in could not go through and the card's authorization comes next: the sheet ends
    /// and the screen starts it, marked as following a sign-in that failed.
    case authorize(AccountSignInTarget)
    /// The sign-in did not go through.
    case failed(AccountSignInFailure)
}

/// Why an account sign-in failed, and the ways on it offers.
public struct AccountSignInFailure: Equatable, Sendable {
    /// Which step a refused request belonged to, so the failure is worded for it.
    public enum Step: Equatable, Sendable {
        /// The credentials.
        case credentials
        /// A second-factor choice, or a poll of a number match.
        case verification
        /// A code.
        case code
    }

    /// What went wrong.
    public enum Cause: Equatable, Sendable {
        /// The provider turned the sign-in down, in its own English words when it gave some.
        case turnedDown(reason: String?)
        /// The provider refused the second-factor choice.
        case verificationRefused
        /// The provider refused the code, and the sign-in is over.
        case codeRefused
        /// The sign-in lapsed on the server and has to start again.
        case expired
        /// The provider stopped the sign-in at a security check.
        case challenged
        /// The sign-in could not complete for a reason that is not the person's.
        case unavailable
        /// The robot check closed with no answer.
        case takeoverEnded
        /// The provider's page could not be opened, or its session could not be used.
        case providerPageFailed
        /// The server tried the session the provider's page opened and the provider turned it down.
        case handOverRefused
        /// The person signed in on the provider's page without ticking "Remember Me", so the
        /// server refused a session that would end within hours.
        case notRemembered
        /// The request failed: the network, or a refusal no rule above covers.
        case refused(AccountError, during: Step)
    }

    /// What went wrong.
    public let cause: Cause
    /// Whether the provider's own page is offered next: once per sign-in, and again after
    /// ``Cause/notRemembered``, which only that page can put right.
    public let offersProviderPage: Bool
    /// Whether starting again is offered: not after ``Cause/notRemembered``, which only the
    /// provider's page can put right. A sign-in that began with the credentials reached that page
    /// because they had failed.
    public var offersRetry: Bool {
        cause != .notRemembered
    }
    /// The authorization offered next, when the card has one to fall back to.
    public let authorization: AccountSignInTarget?

    /// Creates a failure. ``AccountSignInModel`` builds these; a preview builds one to draw.
    public init(cause: Cause, offersProviderPage: Bool, authorization: AccountSignInTarget?) {
        self.cause = cause
        self.offersProviderPage = offersProviderPage
        self.authorization = authorization
    }
}
