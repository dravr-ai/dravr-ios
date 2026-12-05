// ABOUTME: When a provider sign-in in the app's web view has landed signed in, and which of its cookies make the session.
// ABOUTME: This file's own rule; the web extension keeps its copy: isSignedIn, hostUnder in extensions/dravr-signin/signin.js.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

extension BrowserSignIn {
    /// The only scheme a signed-in landing is read on.
    private static let landingScheme = "https"

    /// Whether the page at `url` is this provider's signed-in landing: an `https` page under the
    /// cookie domain whose host and path hold one of the success patterns. The query is never
    /// read, because a sign-in page's query can carry the address of the landing page while the
    /// sign-in is still on screen.
    public func landed(at url: URL) -> Bool {
        guard url.scheme?.lowercased() == Self.landingScheme, let host = url.host()?.lowercased(),
            Self.host(host, isUnder: cookieDomain)
        else {
            return false
        }
        let path = url.path(percentEncoded: true)
        let place = host + (path.isEmpty ? "/" : path)
        return successPatterns.contains { !$0.isEmpty && place.contains($0) }
    }

    /// The cookies of `cookies` that belong to the provider's session: those set under the cookie
    /// domain or one of its subdomains. The server accepts no other.
    public func sessionCookies(from cookies: [HTTPCookie]) -> [BrowserSignInCookie] {
        cookies.filter { cookie in
            let domain = cookie.domain.hasPrefix(".") ? String(cookie.domain.dropFirst()) : cookie.domain
            return Self.host(domain.lowercased(), isUnder: cookieDomain)
        }
        .map(BrowserSignInCookie.init)
    }

    /// Whether `host` is `domain` or one of its subdomains.
    private static func host(_ host: String, isUnder domain: String) -> Bool {
        let domain = domain.lowercased().drop { $0 == "." }
        return host == domain || host.hasSuffix("." + domain)
    }
}
