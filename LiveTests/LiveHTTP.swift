// ABOUTME: A signed-in HTTP client of the live stack, signed in the way the app is: hosted form, authorization code, PKCE.
// ABOUTME: The wire contract check compares its answers with the scripted ones; the UI tests read the server's side with it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import CryptoKit
import Foundation

/// One answer of the live stack: its status, its content type and its body.
struct LiveAnswer: Sendable {
    let status: Int
    let contentType: String
    let body: Data
    /// The `ETag` the route sent, when it sent one.
    let entityTag: String?

    /// The body as JSON, or `nil` when it is empty or not JSON.
    var json: Any? {
        body.isEmpty ? nil : try? JSONSerialization.jsonObject(with: body, options: [.fragmentsAllowed])
    }
}

/// A session with the live stack, signed in as one account.
///
/// The sign-in is `scripts/auth/first-party-sign-in.sh` of dravr-platform, step for step: the hosted
/// form posted with the authorization request, the authorization redirect it leads to, and the
/// code redeemed with the PKCE verifier. The URL loading system follows the form's redirect to
/// `/oauth2/authorize` with the session cookie, and refuses the next one, to the app's scheme: the
/// refusal names that callback, which is read for the code and never opened.
struct LiveSession: Sendable {
    /// The app's client and its callback, which every deployment accepts.
    static let clientID = "dravr-mobile"
    static let redirectURI = "dravr://auth/callback"

    let baseURL: URL
    let accessToken: String
    /// The `/oauth/token` answer the session was made from.
    let tokenAnswer: LiveAnswer
    /// Where `/oauth2/authorize` sent the app back: its callback with the code.
    let callback: URLComponents
    private let session: URLSession

    /// Signs `account` in on the stack at `baseURL`.
    ///
    /// - Throws: ``LiveSuiteError/request(_:)`` naming the step that failed, never the password.
    static func signIn(_ account: LiveAccount, at baseURL: URL) async throws -> Self {
        let session = URLSession(configuration: uncachedConfiguration)
        let verifier = Self.randomURLSafe(byteCount: verifierBytes)
        let challenge = Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
        let state = Self.randomURLSafe(byteCount: stateBytes)
        let form = Self.form(
            baseURL, "/oauth2/login",
            [
                "client_id": clientID, "redirect_uri": redirectURI, "response_type": "code", "state": state,
                "scope": "", "code_challenge": challenge, "code_challenge_method": "S256", "resource": "",
                "email": account.email, "password": account.password,
            ])
        let callback: URLComponents
        do {
            let refused = try await Self.send(session, form)
            throw LiveSuiteError.request("the hosted form kept \(account.email) on a page (HTTP \(refused.status))")
        } catch let error as URLError where error.code == .unsupportedURL {
            guard let url = error.failingURL, url.scheme == "dravr",
                let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            else {
                throw LiveSuiteError.request("the sign-in redirected somewhere other than the app")
            }
            callback = components
        }
        guard callback.queryItems?.first(where: { $0.name == "state" })?.value == state,
            let code = callback.queryItems?.first(where: { $0.name == "code" })?.value
        else {
            throw LiveSuiteError.request("/oauth2/authorize called the app back with no code for its state")
        }
        let token = try await Self.send(
            session,
            Self.form(
                baseURL, "/oauth/token",
                [
                    "grant_type": "authorization_code", "client_id": clientID, "code": code,
                    "redirect_uri": redirectURI, "code_verifier": verifier, "scope": "offline_access",
                ]))
        guard token.status == Self.statusOK, let object = token.json as? [String: Any],
            let accessToken = object["access_token"] as? String
        else {
            throw LiveSuiteError.request("the code exchange failed (HTTP \(token.status))")
        }
        return Self(
            baseURL: baseURL, accessToken: accessToken, tokenAnswer: token, callback: callback, session: session)
    }

    /// RFC 7636's 43 characters and more: 32 random bytes, base64url.
    private static let verifierBytes = 32
    private static let stateBytes = 16
    private static let statusOK = 200

    /// An ephemeral session with no response cache, as the app's transport has none. An ephemeral
    /// session keeps one in memory, and a `304` to a request carrying its own `If-None-Match` comes
    /// back from it as the cached `200`, so a revalidation could never be seen.
    private static var uncachedConfiguration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return configuration
    }

    /// `GET path` with the session's bearer token, and `headers` besides.
    func get(_ path: String, query: [String: String] = [:], headers: [String: String] = [:]) async throws
        -> LiveAnswer
    {
        try await send(method: "GET", path, query: query, body: nil, headers: headers)
    }

    /// `POST path` with `body` as JSON, or no body.
    func post(_ path: String, json body: [String: Any]? = nil, accept: String = "application/json") async throws
        -> LiveAnswer
    {
        let data = try body.map { try JSONSerialization.data(withJSONObject: $0) }
        return try await send(method: "POST", path, query: [:], body: data, accept: accept)
    }

    /// `PUT path` with `body` as JSON.
    func put(_ path: String, json body: [String: Any]) async throws -> LiveAnswer {
        try await send(method: "PUT", path, query: [:], body: try JSONSerialization.data(withJSONObject: body))
    }

    /// `DELETE path`, with no body.
    func delete(_ path: String) async throws -> LiveAnswer {
        try await send(method: "DELETE", path, query: [:], body: nil)
    }

    private func send(
        method: String, _ path: String, query: [String: String], body: Data?, accept: String = "application/json",
        headers: [String: String] = [:]
    ) async throws -> LiveAnswer {
        var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)
        if !query.isEmpty {
            components?.queryItems = query.sorted { $0.key < $1.key }.map {
                URLQueryItem(name: $0.key, value: $0.value)
            }
        }
        guard let url = components?.url else {
            throw LiveSuiteError.request("\(path) is not a path of \(baseURL)")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(accept, forHTTPHeaderField: "Accept")
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return try await Self.send(session, request)
    }

    private static func send(_ session: URLSession, _ request: URLRequest) async throws -> LiveAnswer {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw LiveSuiteError.request("\(request.url?.path() ?? "") answered without HTTP")
        }
        return LiveAnswer(
            status: http.statusCode, contentType: http.value(forHTTPHeaderField: "Content-Type") ?? "", body: data,
            entityTag: http.value(forHTTPHeaderField: "ETag"))
    }

    private static func form(_ base: URL, _ path: String, _ fields: [String: String]) -> URLRequest {
        var request = URLRequest(url: base.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        request.httpBody = Data(
            fields.sorted { $0.key < $1.key }
                .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
                .joined(separator: "&").utf8)
        return request
    }

    private static func randomURLSafe(byteCount: Int) -> String {
        var generator = SystemRandomNumberGenerator()
        return base64URL(Data((0..<byteCount).map { _ in UInt8.random(in: .min ... .max, using: &generator) }))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
    }
}
