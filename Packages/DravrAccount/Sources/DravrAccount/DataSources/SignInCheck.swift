// ABOUTME: A provider's robot check as the app opens it: the platform's page, and the cookies that let this app in.
// ABOUTME: Read from the `takeover_required` answer of dravr-platform `pierre-routes-auth` (`sciotte_takeover.rs`).
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// A robot check to open in the app's web view.
///
/// The check opens only for the person signing in. The web view holds no Dravr session, so the
/// answer to the sign-in this app posted carries a cookie that stands for one, for this check
/// alone. It goes in the web view's cookie store before ``page`` loads, and nowhere else; the
/// description never shows it.
public struct SignInCheck: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    private static let setCookieField = "Set-Cookie"

    /// The page that shows the check.
    public let page: URL
    /// The cookies the web view holds before the page loads.
    public let cookies: [HTTPCookie]

    /// Reads the check from the answer's page `address` and its `Set-Cookie` value; `nil` when
    /// either is unusable, as the page could only refuse then.
    public init?(address: String, setCookie: String) {
        guard let page = URL(string: address) else {
            return nil
        }
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: [Self.setCookieField: setCookie], for: page)
        guard !cookies.isEmpty else {
            return nil
        }
        self.page = page
        self.cookies = cookies
    }

    /// A description that shows neither the cookies nor the token in the page's address.
    public var description: String {
        "SignInCheck(redacted)"
    }

    /// The same redacted description.
    public var debugDescription: String {
        description
    }
}
