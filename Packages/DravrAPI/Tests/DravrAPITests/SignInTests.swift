// ABOUTME: Tests for the hosted sign-in's pure halves: PKCE, the authorize URL and every callback check.
// ABOUTME: The PKCE vector is RFC 7636 Appendix B; the URL parameters are the ones /oauth2/authorize reads.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@Suite("PKCE")
struct PKCETests {
    /// The verifier octets of RFC 7636 Appendix B.
    private let rfcOctets: [UInt8] = [
        116, 24, 223, 180, 151, 153, 224, 37, 79, 250, 96, 125, 216, 173, 187, 186,
        22, 212, 37, 77, 105, 214, 191, 240, 91, 88, 5, 88, 83, 132, 141, 121,
    ]

    @Test("reproduces the RFC 7636 Appendix B verifier and S256 challenge")
    func rfcVector() {
        let verifier = PKCE.makeVerifier(random: FixedRandomBytes(pattern: rfcOctets))
        #expect(verifier == "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        #expect(PKCE.challenge(for: verifier) == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    @Test("base64url uses the URL-safe alphabet without padding")
    func base64URL() {
        #expect(Base64URL.encode([0xFB, 0xFF]) == "-_8")
        #expect(Base64URL.encode([0x00]) == "AA")
        #expect(Base64URL.encode([UInt8]()).isEmpty)
    }

    @Test("the system generator yields a 43-character verifier and a 22-character state, new each time")
    func systemRandom() {
        let random = SystemRandomBytes()
        let verifier = PKCE.makeVerifier(random: random)
        let state = PKCE.makeState(random: random)
        #expect(verifier.count == 43)
        #expect(state.count == 22)
        #expect(verifier != PKCE.makeVerifier(random: random))
        #expect(state != PKCE.makeState(random: random))
        #expect(random.bytes(count: 0).isEmpty)
    }
}

@Suite("Hosted sign-in")
struct HostedSignInTests {
    private let random = FixedRandomBytes(pattern: [1, 2, 3, 4, 5, 6, 7, 8])

    private struct Started {
        let request: SignInRequest
        let query: [String: String]
        let components: URLComponents
    }

    private func begin(appLanguage: String? = "fr") throws -> Started {
        let server = StubServer { _ in .json(200, "{}") }
        let request = try HostedSignIn.begin(
            configuration: server.configuration(),
            locale: ClientLocale(preferredLanguages: ["fr-CA"], appLanguage: appLanguage),
            random: random)
        let components = try #require(URLComponents(url: request.authorizeURL, resolvingAgainstBaseURL: false))
        var query: [String: String] = [:]
        for item in components.queryItems ?? [] {
            query[item.name] = item.value
        }
        #expect(components.host == server.host)
        #expect(request.issuer == server.baseURL)
        return Started(request: request, query: query, components: components)
    }

    private func callback(_ query: String) throws -> URL {
        try #require(URL(string: "dravr://auth/callback?\(query)"))
    }

    @Test("builds the authorize URL the server's first-party mobile client expects")
    func authorizeURL() throws {
        let fixture = try begin()
        let request = fixture.request
        let query = fixture.query
        let components = fixture.components
        #expect(components.scheme == "https")
        #expect(components.path == "/oauth2/authorize")
        #expect(query["response_type"] == "code")
        #expect(query["client_id"] == "dravr-mobile")
        #expect(query["redirect_uri"] == "dravr://auth/callback")
        #expect(query["code_challenge_method"] == "S256")
        #expect(query["code_challenge"] == PKCE.challenge(for: request.codeVerifier))
        #expect(query["state"] == request.state)
        #expect(query["prompt"] == "login")
        #expect(query["ui_locales"] == "fr")
        #expect(query.count == 8)
        #expect(request.codeVerifier.count == 43)
        #expect(components.percentEncodedQuery?.contains("redirect_uri=dravr%3A%2F%2Fauth%2Fcallback") == true)
    }

    @Test("never puts the verifier, a password field or a scope in the authorize URL")
    func authorizeURLOmits() throws {
        let fixture = try begin()
        let request = fixture.request
        let query = fixture.query
        #expect(!request.authorizeURL.absoluteString.contains(request.codeVerifier))
        #expect(query["scope"] == nil)
        #expect(query["password"] == nil)
    }

    @Test("omits ui_locales when the app language is unknown")
    func noUILocale() throws {
        let fixture = try begin(appLanguage: nil)
        let query = fixture.query
        #expect(query["ui_locales"] == nil)
        #expect(query.count == 7)
    }

    @Test("returns the code of a callback that matches state and issuer")
    func acceptsCallback() throws {
        let fixture = try begin()
        let request = fixture.request
        let issuer = try #require(request.issuer.addingPercentEncoding(withAllowedCharacters: .alphanumerics))
        let url = try callback("code=abc%2F123&state=\(request.state)&iss=\(issuer)")
        #expect(try HostedSignIn.readCallback(url, for: request) == "abc/123")
    }

    @Test("accepts an issuer written with a trailing slash")
    func issuerTrailingSlash() throws {
        let fixture = try begin()
        let request = fixture.request
        let url = try callback("code=c&state=\(request.state)&iss=\(request.issuer)/")
        #expect(try HostedSignIn.readCallback(url, for: request) == "c")
    }

    @Test(
        "refuses a URL that is not this app's redirect URI",
        arguments: [
            "https://app.dravr.ai/auth/callback?code=c", "dravr://auth/other?code=c",
            "dravr://elsewhere/callback?code=c",
            "other://auth/callback?code=c",
        ])
    func foreignCallback(text: String) throws {
        let fixture = try begin()
        let request = fixture.request
        let url = try #require(URL(string: text))
        #expect(throws: SignInError.foreignCallback) {
            try HostedSignIn.readCallback(url, for: request)
        }
    }

    @Test("refuses a callback whose state is missing or not the one sent")
    func stateMismatch() throws {
        let fixture = try begin()
        let request = fixture.request
        for query in ["code=c&state=forged&iss=\(request.issuer)", "code=c&iss=\(request.issuer)"] {
            let url = try callback(query)
            #expect(throws: SignInError.stateMismatch) {
                try HostedSignIn.readCallback(url, for: request)
            }
        }
    }

    @Test("refuses a callback whose issuer is missing or names another server")
    func issuerMismatch() throws {
        let fixture = try begin()
        let request = fixture.request
        for query in ["code=c&state=\(request.state)&iss=https://evil.test", "code=c&state=\(request.state)"] {
            let url = try callback(query)
            #expect(throws: SignInError.issuerMismatch) {
                try HostedSignIn.readCallback(url, for: request)
            }
        }
    }

    @Test("reports the server's refusal with its description")
    func refused() throws {
        let fixture = try begin()
        let request = fixture.request
        let url = try callback(
            "error=access_denied&error_description=Account%20suspended&state=\(request.state)&iss=\(request.issuer)")
        #expect(throws: SignInError.refused(code: "access_denied", description: "Account suspended")) {
            try HostedSignIn.readCallback(url, for: request)
        }
    }

    @Test("a refusal is not believed before state and issuer are checked")
    func refusalNeedsState() throws {
        let fixture = try begin()
        let request = fixture.request
        let url = try callback("error=access_denied&state=forged&iss=\(request.issuer)")
        #expect(throws: SignInError.stateMismatch) {
            try HostedSignIn.readCallback(url, for: request)
        }
    }

    @Test("refuses a callback with neither a code nor an error")
    func missingCode() throws {
        let fixture = try begin()
        let request = fixture.request
        for query in [
            "state=\(request.state)&iss=\(request.issuer)", "code=&state=\(request.state)&iss=\(request.issuer)",
        ] {
            let url = try callback(query)
            #expect(throws: SignInError.missingCode) {
                try HostedSignIn.readCallback(url, for: request)
            }
        }
    }

    @Test("the first-party identity is the one the server hard-codes")
    func identity() {
        #expect(FirstPartyClient.clientID == "dravr-mobile")
        #expect(FirstPartyClient.redirectURI == "dravr://auth/callback")
        #expect(FirstPartyClient.callbackScheme == "dravr")
        #expect(FirstPartyClient.offlineAccessScope == "offline_access")
    }

    @Test("a log label never carries the code, the state or a description")
    func logLabels() {
        #expect(
            SignInError.refused(code: "access_denied", description: "alice is suspended").logLabel
                == "refused (access_denied)")
        #expect(SignInError.stateMismatch.logLabel == "state mismatch")
        #expect(SignInError.issuerMismatch.logLabel == "issuer mismatch")
        #expect(SignInError.foreignCallback.logLabel == "foreign callback")
        #expect(SignInError.missingCode.logLabel == "no code")
        #expect(SignInError.invalidAuthorizeURL.logLabel == "invalid authorize URL")
        #expect(SignInError.presentation(code: 2).logLabel == "web session failed (2)")
        #expect(SignInError.deviceIntegrityRefused.logLabel == "device integrity refused")
        #expect(SignInError.exchange(.signedOut).logLabel == "exchange failed: signed out request_id=-")
    }
}
