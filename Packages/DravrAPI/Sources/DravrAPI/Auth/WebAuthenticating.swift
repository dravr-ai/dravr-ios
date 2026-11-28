// ABOUTME: The web sign-in sheet as a boundary: open a URL, wait for the redirect back to the app.
// ABOUTME: The live conformance is the system's WebAuthenticationSession, always ephemeral.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import AuthenticationServices
public import Foundation
public import SwiftUI

/// Why the web sign-in sheet returned no callback.
public enum WebAuthenticationError: Error, Equatable, Sendable {
    /// The person closed the sheet. Not a failure: nothing is reported.
    case cancelled
    /// The session could not start or failed, with the system's error code.
    case failed(code: Int)
}

/// Shows the hosted sign-in page and returns the URL the server redirected back to.
public protocol WebAuthenticating {
    /// Opens `url` in a web authentication session and waits for a redirect to `callbackScheme`.
    ///
    /// - Throws: ``WebAuthenticationError``.
    @MainActor
    func authenticate(at url: URL, callbackScheme: String) async throws(WebAuthenticationError) -> URL
}

/// ``WebAuthenticating`` on AuthenticationServices.
///
/// A view reads the session from the SwiftUI environment and hands it over:
///
/// ```swift
/// @Environment(\.webAuthenticationSession) private var webAuthenticationSession
/// ...
/// await model.signIn(presenting: SystemWebAuthentication(webAuthenticationSession))
/// ```
///
/// The browser session is ephemeral: it shares no cookie with Safari, so a sign-in after a
/// sign-out shows the login page again instead of reusing the session of the account that just
/// left, and iOS does not ask the person to let the app "use" the server's domain to sign in.
public struct SystemWebAuthentication: WebAuthenticating {
    private let session: WebAuthenticationSession

    /// Creates the boundary over the environment's web authentication session.
    public init(_ session: WebAuthenticationSession) {
        self.session = session
    }

    /// Opens `url` in an ephemeral session and waits for a redirect to `callbackScheme`.
    @MainActor
    public func authenticate(at url: URL, callbackScheme: String) async throws(WebAuthenticationError) -> URL {
        do {
            return try await session.authenticate(
                using: url,
                callback: .customScheme(callbackScheme),
                preferredBrowserSession: .ephemeral,
                additionalHeaderFields: [:]
            )
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            throw .cancelled
        } catch {
            throw .failed(code: (error as NSError).code)
        }
    }
}
