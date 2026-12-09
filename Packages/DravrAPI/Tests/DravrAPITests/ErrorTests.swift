// ABOUTME: Tests for error decoding: both server envelopes, Retry-After, request ids and typed 403 states.
// ABOUTME: Bodies are the shapes dravr-platform serialises (errors/mod.rs ErrorResponse, dto/auth.rs OAuth2ErrorResponse).
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@Suite("Error envelopes")
struct ErrorEnvelopeTests {
    private func failure(
        status: Int, body: String, headers: [String: String] = [:], path: String = "/api/x"
    ) async throws -> APIError {
        let server = StubServer { _ in .json(status, body, headers: headers) }
        let client = try server.client()
        do {
            _ = try await client.send(APIRequest(.get, path), accessToken: "t")
        } catch {
            return error
        }
        throw TestFailure.expectedAnError
    }

    @Test("decodes the API envelope with its code, reason, details, request id and timestamp")
    func apiEnvelope() async throws {
        let body = """
            {"code":"PermissionDenied","message":"You are not this room's coach","request_id":"body-id",
             "details":{"reason":"coach_sharing_revoked","limit":3},"timestamp":"2026-11-27T17:15:02.123456789+00:00"}
            """
        let error = try await failure(status: 403, body: body, headers: ["x-request-id": "header-id"])
        guard case .server(let server) = error else {
            Issue.record("expected the API envelope, got \(error)")
            return
        }
        #expect(server.status == 403)
        #expect(server.code == .permissionDenied)
        #expect(server.message == "You are not this room's coach")
        #expect(server.reason == "coach_sharing_revoked")
        #expect(server.details?["limit"]?.numberValue == 3)
        #expect(server.requestID == "header-id")
        #expect(server.timestamp != nil)
        #expect(error.refusal == .permissionDenied)
        #expect(error.status == 403)
        #expect(!error.isUnauthorized)
    }

    @Test("reads the request id from the body when the header is absent")
    func bodyRequestID() async throws {
        let body =
            #"{"code":"ResourceNotFound","message":"Conversation not found","request_id":"body-id","timestamp":"2026-11-27T17:15:02Z"}"#
        let error = try await failure(status: 404, body: body)
        #expect(error.requestID == "body-id")
        #expect(error.refusal == nil)
    }

    @Test("decodes the OAuth envelope of /oauth/token")
    func oauthEnvelope() async throws {
        let body = #"{"error":"invalid_grant","error_description":"Invalid or expired refresh token"}"#
        let error = try await failure(status: 400, body: body, headers: ["x-request-id": "r-9"], path: "/oauth/token")
        #expect(
            error
                == .oauth(
                    OAuthError(
                        status: 400, code: .invalidGrant, description: "Invalid or expired refresh token",
                        requestID: "r-9", retryAfter: nil)))
    }

    @Test("an error body that arrived outside a response reads as the same response would")
    func bodyOutsideResponse() throws {
        let body = #"{"code":"InvalidInput","message":"refused","details":{"reason":"login_flow_expired"}}"#
        let error = APIError(status: 400, body: Data(body.utf8))
        guard case .server(let server) = error else {
            Issue.record("expected the API envelope, got \(error)")
            return
        }
        #expect(server.status == 400)
        #expect(server.code == .invalidInput)
        #expect(server.reason == "login_flow_expired")
        #expect(server.requestID == nil)
        #expect(APIError(status: 502, body: Data()) == .unexpectedStatus(status: 502, requestID: nil, retryAfter: nil))
    }

    @Test(
        "decodes the reason an access_denied names, any spelling, and none when it is absent or not a string",
        arguments: [
            (#","reason":"account_suspended""#, OAuthDenialReason?.some(.accountSuspended)),
            (#","reason":"account_pending""#, .accountPending),
            (#","reason":"permission_denied""#, .permissionDenied),
            (#","reason":"legal_acceptance_required""#, OAuthDenialReason(rawValue: "legal_acceptance_required")),
            ("", nil),
            (#","reason":null"#, nil),
            (#","reason":7"#, nil),
        ])
    func oauthDenialReason(member: String, reason: OAuthDenialReason?) async throws {
        let body = #"{"error":"access_denied","error_description":"refused"\#(member)}"#
        let error = try await failure(status: 400, body: body, path: "/oauth/token")
        guard case .oauth(let oauth) = error else {
            Issue.record("expected the OAuth envelope, got \(error)")
            return
        }
        #expect(oauth.code == .accessDenied)
        #expect(oauth.reason == reason)
    }

    @Test("decodes the OAuth envelope without a description")
    func oauthEnvelopeBare() async throws {
        let error = try await failure(status: 401, body: #"{"error":"invalid_client"}"#, path: "/oauth/token")
        guard case .oauth(let oauth) = error else {
            Issue.record("expected the OAuth envelope, got \(error)")
            return
        }
        #expect(oauth.code == .invalidClient)
        #expect(oauth.description == nil)
        #expect(error.isUnauthorized)
    }

    @Test("the body decides the envelope, not the path: /oauth/token can answer with the API one")
    func apiEnvelopeOnTokenPath() async throws {
        let body =
            #"{"code":"InternalError","message":"An internal server error occurred","timestamp":"2026-11-27T17:15:02Z"}"#
        let error = try await failure(status: 500, body: body, path: "/oauth/token")
        guard case .server(let server) = error else {
            Issue.record("expected the API envelope, got \(error)")
            return
        }
        #expect(server.code == .internalError)
    }

    @Test("a body that is neither envelope is reported by status alone")
    func proxyPage() async throws {
        let error = try await failure(
            status: 502, body: "<html>Bad Gateway</html>", headers: ["x-request-id": "edge-1"])
        #expect(error == .unexpectedStatus(status: 502, requestID: "edge-1", retryAfter: nil))
        #expect(error.status == 502)
    }

    @Test("a code this build has never heard of still decodes")
    func unknownCode() async throws {
        let body = #"{"code":"SomethingNew","message":"m","timestamp":"2026-11-27T17:15:02Z"}"#
        let error = try await failure(status: 403, body: body)
        #expect(error.refusal == .other(ServerErrorCode(rawValue: "SomethingNew")))
    }

    @Test(
        "a 403 maps to a typed state",
        arguments: [
            ("AccountPending", AccessRefusal.accountPending),
            ("AccountSuspended", .accountSuspended),
            ("PermissionDenied", .permissionDenied),
            ("NoProviderConnected", .noProviderConnected),
            ("ProviderAuthRequired", .providerAuthRequired),
            ("UnavailableOverTransport", .unavailableOverTransport),
            ("AuthExpired", .tokenExpired),
            ("AuthMalformed", .tokenMalformed),
        ])
    func refusals(code: String, expected: AccessRefusal) async throws {
        let body = #"{"code":"\#(code)","message":"m","timestamp":"2026-11-27T17:15:02Z"}"#
        let error = try await failure(status: 403, body: body)
        #expect(error.refusal == expected)
    }

    @Test("the same code on another status is not a 403 state")
    func refusalNeedsForbidden() async throws {
        let body = #"{"code":"AuthInvalid","message":"JWT validation failed","timestamp":"2026-11-27T17:15:02Z"}"#
        let error = try await failure(status: 401, body: body)
        #expect(error.refusal == nil)
        #expect(error.isUnauthorized)
    }

    @Test("a success whose body is not the expected type is a typed decoding error with the request id")
    func undecodableSuccess() async throws {
        let server = StubServer { _ in .json(200, #"{"unexpected":true}"#, headers: ["x-request-id": "r-1"]) }
        let response = try await server.client().send(APIRequest(.get, "/api/x"), accessToken: "t")
        #expect(response.requestID == "r-1")
        #expect(throws: APIError.decoding(type: "UserInfo", requestID: "r-1")) {
            try response.decode(UserInfo.self)
        }
    }
}

@Suite("Retry-After")
struct RetryAfterTests {
    private func retryAfter(status: Int, headers: [String: String], body: String) async throws -> Duration? {
        let server = StubServer { _ in .json(status, body, headers: headers) }
        let client = try server.client()
        do {
            _ = try await client.send(APIRequest(.get, "/api/x"), accessToken: "t")
        } catch {
            return error.retryAfter
        }
        throw TestFailure.expectedAnError
    }

    private let rateLimited =
        #"{"code":"RateLimitExceeded","message":"slow down","details":{"retry_after_secs":7},"timestamp":"2026-11-27T17:15:02Z"}"#
    private let plain = #"{"code":"RateLimitExceeded","message":"slow down","timestamp":"2026-11-27T17:15:02Z"}"#

    @Test("reads the header on a 429")
    func header429() async throws {
        #expect(try await retryAfter(status: 429, headers: ["Retry-After": "30"], body: plain) == .seconds(30))
    }

    @Test("reads the header on a 503")
    func header503() async throws {
        let body = #"{"code":"ResourceUnavailable","message":"m","timestamp":"2026-11-27T17:15:02Z"}"#
        #expect(try await retryAfter(status: 503, headers: ["Retry-After": "5"], body: body) == .seconds(5))
    }

    @Test("prefers the header to details.retry_after_secs")
    func headerWins() async throws {
        #expect(try await retryAfter(status: 429, headers: ["Retry-After": "30"], body: rateLimited) == .seconds(30))
    }

    @Test("reads details.retry_after_secs when there is no header")
    func detailsOnly() async throws {
        #expect(try await retryAfter(status: 429, headers: [:], body: rateLimited) == .seconds(7))
    }

    @Test("reads the header beside a body that is neither envelope")
    func headerOnProxyPage() async throws {
        #expect(try await retryAfter(status: 503, headers: ["Retry-After": "12"], body: "upstream") == .seconds(12))
    }

    @Test("reads the header beside the OAuth envelope")
    func headerOnOAuth() async throws {
        let body = #"{"error":"server_error"}"#
        #expect(try await retryAfter(status: 503, headers: ["Retry-After": "3"], body: body) == .seconds(3))
    }

    @Test("ignores the header on a status that waiting does not lift")
    func ignoredOnOtherStatus() async throws {
        let body = #"{"code":"InvalidInput","message":"m","timestamp":"2026-11-27T17:15:02Z"}"#
        #expect(try await retryAfter(status: 400, headers: ["Retry-After": "30"], body: body) == nil)
    }

    @Test(
        "ignores a value that is not a number of seconds", arguments: ["soon", "-4", "Fri, 27 Nov 2026 17:15:02 GMT"])
    func ignoresOtherForms(value: String) async throws {
        #expect(try await retryAfter(status: 429, headers: ["Retry-After": value], body: plain) == nil)
    }
}

@Suite("Log labels")
struct LogLabelTests {
    @Test("an API refusal is labelled by status, code and request id, never by its message")
    func serverLabel() {
        let error = APIError.server(
            ServerError(
                status: 403, code: .accountPending, message: "alice@example.com is pending", reason: nil,
                details: .object(["email": .string("alice@example.com")]), requestID: "r-1", timestamp: nil,
                retryAfter: nil))
        #expect(error.logLabel == "server 403 AccountPending request_id=r-1")
        #expect(!error.logLabel.contains("alice"))
    }

    @Test("every kind of failure has a label")
    func otherLabels() {
        #expect(APIError.transport(.timedOut).logLabel == "transport timedOut request_id=-")
        #expect(
            APIError.oauth(
                OAuthError(status: 400, code: .invalidGrant, description: "d", requestID: nil, retryAfter: nil)
            ).logLabel == "oauth 400 invalid_grant request_id=-")
        #expect(
            APIError.unexpectedStatus(status: 502, requestID: "e", retryAfter: nil).logLabel
                == "status 502 request_id=e")
        #expect(APIError.decoding(type: "UserInfo", requestID: "d").logLabel == "undecodable UserInfo request_id=d")
        #expect(APIError.encoding(type: "Body").logLabel == "unencodable Body request_id=-")
        #expect(APIError.invalidRequest(path: "x").logLabel == "invalid request x request_id=-")
        #expect(APIError.signedOut.logLabel == "signed out request_id=-")
    }
}

/// Raised by a helper when the call it wraps was expected to fail and did not.
enum TestFailure: Error {
    case expectedAnError
    case conditionNeverHeld
}
