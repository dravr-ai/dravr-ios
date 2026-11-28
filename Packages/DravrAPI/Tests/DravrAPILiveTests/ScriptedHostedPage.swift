// ABOUTME: Drives the server's hosted sign-in page over HTTP, the way scripts/auth/first-party-sign-in.sh does.
// ABOUTME: Stands in for the person and the browser only; the server, the code and the callback are real.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

/// A `WebAuthenticating` that signs in on the real hosted page without a browser.
///
/// A test double for one thing: the person typing an email and a password into the system's web
/// authentication session, which no test process can do. It makes the two requests the browser
/// would make, as dravr-platform's `scripts/auth/first-party-sign-in.sh` does:
///
/// 1. `POST /oauth2/login` with the authorization request's parameters and the credentials. The
///    server answers 302 to `/oauth2/authorize` and sets its session cookie.
/// 2. `GET` that location with the cookie. The server answers 302 to
///    `dravr://auth/callback?code=…&state=…&iss=…`.
///
/// It returns that callback URL, and everything after it is the app's own code: the callback
/// checks, the code exchange, the Keychain. The password is typed on the server's page in the
/// product and never in the app; this is a test path, as the script says of itself.
struct ScriptedHostedPage: WebAuthenticating {
    let email: String
    let password: String

    /// The authorization request parameters the hosted form posts back, as the script sends them.
    private static let forwarded = [
        "client_id", "redirect_uri", "response_type", "state", "code_challenge", "code_challenge_method",
    ]
    private static let redirectStatuses: Set<Int> = [302, 303]
    private static let throttled = 429

    @MainActor
    func authenticate(at url: URL, callbackScheme: String) async throws(WebAuthenticationError) -> URL {
        do {
            return try await signIn(authorizeURL: url, callbackScheme: callbackScheme)
        } catch {
            Issue.record("the scripted hosted sign-in failed: \(error)")
            throw .failed(code: -1)
        }
    }

    private func signIn(authorizeURL: URL, callbackScheme: String) async throws -> URL {
        // The browser's side of the flow keeps the hosted page's session cookie between the two
        // requests and follows no redirect by itself, so each Location can be read.
        let browser = URLSession(configuration: .ephemeral)
        defer { browser.invalidateAndCancel() }
        let query = try #require(URLComponents(url: authorizeURL, resolvingAgainstBaseURL: false)?.queryItems)
        var fields = Self.forwarded.map { name in
            FormField(name, query.first { $0.name == name }?.value ?? "")
        }
        fields += [
            FormField("scope", ""), FormField("resource", ""), FormField("email", email),
            FormField("password", password),
        ]

        let loginURL = try #require(URL(string: "/oauth2/login", relativeTo: authorizeURL)?.absoluteURL)
        var login = URLRequest(url: loginURL)
        login.httpMethod = "POST"
        login.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        login.httpBody = Data(FormEncoding.encode(fields).utf8)
        let authorizeLocation = try await location(of: login, in: browser, step: "POST /oauth2/login")

        let authorize = try #require(URL(string: authorizeLocation, relativeTo: authorizeURL)?.absoluteURL)
        #expect(authorize.path == "/oauth2/authorize", "the hosted login must continue to /oauth2/authorize")
        let callback = try await location(of: URLRequest(url: authorize), in: browser, step: "GET /oauth2/authorize")
        let callbackURL = try #require(URL(string: callback))
        #expect(callbackURL.scheme == callbackScheme)
        return callbackURL
    }

    /// Sends `request` and returns the `Location` of the redirect it must answer with.
    private func location(of request: URLRequest, in browser: URLSession, step: String) async throws -> String {
        let (_, response) = try await browser.data(for: request, delegate: NoRedirects())
        let http = try #require(response as? HTTPURLResponse)
        #expect(http.statusCode != Self.throttled, "\(step) was throttled: too many refused sign-ins, retry later")
        #expect(
            Self.redirectStatuses.contains(http.statusCode),
            "\(step) answered \(http.statusCode): wrong password, unknown or suspended account, or a redirect URI this server does not allow"
        )
        return try #require(http.value(forHTTPHeaderField: "Location"), "\(step) sent no Location")
    }
}

/// Keeps the scripted browser from following a redirect, so its target can be read.
private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    @concurrent
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
