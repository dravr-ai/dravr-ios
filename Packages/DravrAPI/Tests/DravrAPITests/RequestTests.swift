// ABOUTME: Tests for how a request is built: URL joining, strict encoding, headers, language preferences.
// ABOUTME: Proves what goes on the wire for every body kind, through the live URLSession transport.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@Suite("Form encoding")
struct FormEncodingTests {
    @Test("escapes everything but RFC 3986 unreserved characters")
    func escapesReserved() {
        let encoded = FormEncoding.encode([
            FormField("redirect_uri", "dravr://auth/callback"),
            FormField("evidence", "ab+c/d=="),
            FormField("name", "a b&c=d"),
            FormField("safe", "A-z_0.9~"),
        ])
        #expect(
            encoded
                == "redirect_uri=dravr%3A%2F%2Fauth%2Fcallback&evidence=ab%2Bc%2Fd%3D%3D&name=a%20b%26c%3Dd&safe=A-z_0.9~"
        )
    }

    @Test("an empty list encodes to nothing")
    func empty() {
        #expect(FormEncoding.encode([]).isEmpty)
    }
}

@Suite("ClientLocale")
struct ClientLocaleTests {
    @Test("weights the preferred languages in order")
    func weights() {
        let locale = ClientLocale(preferredLanguages: ["fr-CA", "fr", "en"], appLanguage: "fr")
        #expect(locale.acceptLanguage == "fr-CA, fr;q=0.9, en;q=0.8")
        #expect(locale.uiLocale == "fr")
    }

    @Test("keeps at most five languages")
    func caps() {
        let locale = ClientLocale(preferredLanguages: ["a", "b", "c", "d", "e", "f", "g"], appLanguage: nil)
        #expect(locale.acceptLanguage == "a, b;q=0.9, c;q=0.8, d;q=0.7, e;q=0.6")
        #expect(locale.uiLocale == nil)
    }

    @Test("sends no header when the system reports no language")
    func none() {
        #expect(ClientLocale(preferredLanguages: [], appLanguage: nil).acceptLanguage == nil)
    }

    @Test("drops a value that is not a language tag, which could otherwise split a header")
    func rejectsInjection() {
        let locale = ClientLocale(preferredLanguages: ["en\r\nX-Evil: 1", "de"], appLanguage: "fr&prompt=none")
        #expect(locale.acceptLanguage == "de")
        #expect(locale.uiLocale == nil)
    }
}

@Suite("Requests on the wire")
struct RequestWireTests {
    @Test("a JSON request carries the bearer, the platform label, the language and the body")
    func jsonRequest() async throws {
        let server = StubServer { _ in .json(200, "{}") }
        let body = try RequestBody.json(encoding: ["content": "bonjour"])
        let request = APIRequest(.post, "/api/chat/conversations/c1/messages", body: body, accept: .eventStream)
        _ = try await server.client().send(request, accessToken: "token-a")

        let received = try #require(server.requests.first)
        #expect(received.method == "POST")
        #expect(received.path == "/api/chat/conversations/c1/messages")
        #expect(received.header("Authorization") == "Bearer token-a")
        #expect(received.header("X-Client-Platform") == "mobile")
        #expect(received.header("Accept-Language") == "fr-CA, en;q=0.9")
        #expect(received.header("Accept") == "text/event-stream, application/json")
        #expect(received.header("Content-Type") == "application/json")
        #expect(received.bodyText == #"{"content":"bonjour"}"#)
    }

    @Test("a public request carries no Authorization header and no cookie")
    func publicRequest() async throws {
        let server = StubServer { _ in .json(200, "{}") }
        _ = try await server.client().send(APIRequest(.get, "/api/auth/signup-config"), accessToken: nil)

        let received = try #require(server.requests.first)
        #expect(received.header("Authorization") == nil)
        #expect(received.header("Cookie") == nil)
        #expect(received.header("Content-Type") == nil)
        #expect(received.header("Accept") == "application/json")
        #expect(received.body.isEmpty)
    }

    @Test("a form request is url-encoded, as /oauth/token reads it")
    func formRequest() async throws {
        let server = StubServer { _ in .json(200, "{}") }
        let request = APIRequest(
            .post, "/oauth/token",
            body: .form([FormField("grant_type", "refresh_token"), FormField("refresh_token", "r+1/2=")]))
        _ = try await server.client().send(request, accessToken: nil)

        let received = try #require(server.requests.first)
        #expect(received.header("Content-Type") == "application/x-www-form-urlencoded")
        #expect(received.bodyText == "grant_type=refresh_token&refresh_token=r%2B1%2F2%3D")
    }

    @Test("the query is strictly encoded and appended to the path")
    func query() async throws {
        let server = StubServer { _ in .json(200, "{}") }
        let request = APIRequest(
            .get, "/api/chat/conversations", query: [FormField("limit", "50"), FormField("before", "a+b c")])
        _ = try await server.client().send(request, accessToken: "t")

        let received = try #require(server.requests.first)
        #expect(received.path == "/api/chat/conversations")
        #expect(received.query == "limit=50&before=a%2Bb%20c")
    }

    @Test("a request that asks to wait longer is sent with its own timeout; any other keeps the minute")
    func timeout() async throws {
        let server = StubServer { _ in .json(200, "{}") }
        let client = try server.client()
        _ = try await client.send(APIRequest(.post, "/long", timeout: .seconds(1_200)), accessToken: "t")
        _ = try await client.send(APIRequest(.get, "/short"), accessToken: "t")
        #expect(server.requests.map(\.timeout) == [1_200, URLSessionTransport.idleTimeout])
    }

    @Test("a path that does not start with a slash is refused before anything is sent")
    func relativePath() async throws {
        let server = StubServer { _ in .json(200, "{}") }
        await #expect(throws: APIError.invalidRequest(path: "api/health")) {
            try await server.client().send(APIRequest(.get, "api/health"), accessToken: nil)
        }
        #expect(server.requests.isEmpty)
    }

    @Test("a body that cannot be JSON is a typed encoding error")
    func unencodableBody() {
        #expect(throws: APIError.encoding(type: "Double")) {
            try RequestBody.json(encoding: Double.nan)
        }
    }
}

@Suite("Live transport configuration")
struct TransportConfigurationTests {
    @Test("stores no cookie, cache or credential, so a stale auth_token cookie can never outrank the bearer")
    func storesNothing() {
        let configuration = URLSessionTransport.makeConfiguration()
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.httpShouldSetCookies == false)
        #expect(configuration.httpCookieAcceptPolicy == .never)
        #expect(configuration.urlCache == nil)
        #expect(configuration.urlCredentialStorage == nil)
        #expect(configuration.requestCachePolicy == .reloadIgnoringLocalCacheData)
    }

    @Test("times out an idle connection after a minute and a whole request after five")
    func timeouts() {
        let configuration = URLSessionTransport.makeConfiguration()
        #expect(configuration.timeoutIntervalForRequest == 60)
        #expect(configuration.timeoutIntervalForResource == 300)
    }

    @Test("a redirect is returned as the response it is, never followed")
    func redirectNotFollowed() async throws {
        let followed = StubServer { _ in .json(200, "{}") }
        let target = "\(followed.baseURL)/landing"
        let server = StubServer { _ in .redirect(status: 302, location: target) }
        let client = try server.client()
        do {
            _ = try await client.send(APIRequest(.get, "/start"), accessToken: "secret")
            Issue.record("a 302 must not be reported as a success")
        } catch {
            #expect(error == .unexpectedStatus(status: 302, requestID: nil, retryAfter: nil))
        }
        #expect(followed.requests.isEmpty)
        #expect(server.requests.map(\.path) == ["/start"])
    }
}

@Suite("Transport failures")
struct TransportFailureTests {
    @Test(
        "a URL loading failure becomes a typed transport error",
        arguments: [
            (URLError.Code.timedOut, TransportError.timedOut),
            (.notConnectedToInternet, .offline),
            (.networkConnectionLost, .offline),
            (.dataNotAllowed, .offline),
            (.cannotConnectToHost, .connection(.cannotConnectToHost)),
            (.secureConnectionFailed, .connection(.secureConnectionFailed)),
            (.cancelled, .cancelled),
        ])
    func classifies(code: URLError.Code, expected: TransportError) async throws {
        let server = StubServer { _ in .failure(code) }
        await #expect(throws: APIError.transport(expected)) {
            try await server.client().send(APIRequest(.get, "/health"), accessToken: nil)
        }
        await #expect(throws: APIError.transport(expected)) {
            _ = try await server.client().open(APIRequest(.get, "/health"), accessToken: nil)
        }
    }

    @Test("a transport failure carries no status, no request id and no refusal")
    func carriesNothing() {
        let error = APIError.transport(.offline)
        #expect(error.status == nil)
        #expect(error.requestID == nil)
        #expect(error.retryAfter == nil)
        #expect(error.refusal == nil)
        #expect(!error.isUnauthorized)
    }
}
