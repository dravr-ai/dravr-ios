// ABOUTME: The four auth calls a session is made of: redeem a code, refresh, restore, log out.
// ABOUTME: Wire shapes mirror dravr-platform `crates/pierre-auth/src/dto/auth.rs`; nothing here holds state.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// The response of `POST /oauth/token` (`OAuth2TokenResponse`).
struct TokenResponse: Decodable, Equatable, Sendable {
    let accessToken: String
    let tokenType: String
    let expiresIn: Int
    /// Present when the sign-in asked for `offline_access`, and on every refresh.
    let refreshToken: String?
    let scope: String?
    let user: UserInfo?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
        case scope
        case user
    }
}

/// The response of `GET /api/auth/session` (`SessionResponse`): the user and a fresh JWT.
struct SessionResponse: Decodable, Equatable, Sendable {
    let user: UserInfo
    let accessToken: String

    enum CodingKeys: String, CodingKey {
        case user
        case accessToken = "access_token"
    }
}

/// The body of `POST /api/auth/logout` (`LogoutRequest`).
private struct LogoutBody: Encodable {
    let refreshToken: String

    enum CodingKeys: String, CodingKey {
        case refreshToken = "refresh_token"
    }
}

/// The auth routes, as functions of an ``APIClient``.
///
/// The CSRF token and the cookies these routes also return are for the web app. A bearer client
/// needs neither, and the transport stores no cookie.
struct AuthEndpoints: Sendable {
    private enum Path {
        static let token = "/oauth/token"
        static let session = "/api/auth/session"
        static let logout = "/api/auth/logout"
    }

    private enum Field {
        static let grantType = "grant_type"
        static let clientID = "client_id"
        static let code = "code"
        static let redirectURI = "redirect_uri"
        static let codeVerifier = "code_verifier"
        static let scope = "scope"
        static let refreshToken = "refresh_token"
        static let appAttestKeyID = "app_attest_key_id"
        static let appAttestAttestation = "app_attest_attestation"
        static let appAttestAssertion = "app_attest_assertion"
    }

    private enum Grant {
        static let authorizationCode = "authorization_code"
        static let refreshToken = "refresh_token"
    }

    let client: APIClient

    /// Redeems an authorization code with its PKCE verifier, asking for a refresh token.
    func redeem(code: String, codeVerifier: String, evidence: DeviceEvidence?) async throws(APIError) -> TokenResponse {
        var fields = [
            FormField(Field.grantType, Grant.authorizationCode),
            FormField(Field.clientID, FirstPartyClient.clientID),
            FormField(Field.code, code),
            FormField(Field.redirectURI, FirstPartyClient.redirectURI),
            FormField(Field.codeVerifier, codeVerifier),
            FormField(Field.scope, FirstPartyClient.offlineAccessScope),
        ]
        switch evidence {
        case .attestation(let keyID, let attestation):
            fields.append(FormField(Field.appAttestKeyID, keyID))
            fields.append(FormField(Field.appAttestAttestation, attestation))
        case .assertion(let keyID, let assertion):
            fields.append(FormField(Field.appAttestKeyID, keyID))
            fields.append(FormField(Field.appAttestAssertion, assertion))
        case nil:
            break
        }
        return try await client.send(APIRequest(.post, Path.token, body: .form(fields)), accessToken: nil)
            .decode(TokenResponse.self)
    }

    /// Exchanges a refresh token. The grant names no client: the token is already bound to one.
    func refresh(refreshToken: String) async throws(APIError) -> TokenResponse {
        let fields = [
            FormField(Field.grantType, Grant.refreshToken),
            FormField(Field.refreshToken, refreshToken),
        ]
        return try await client.send(APIRequest(.post, Path.token, body: .form(fields)), accessToken: nil)
            .decode(TokenResponse.self)
    }

    /// Reads the signed-in user and a fresh access token.
    func session(accessToken: String) async throws(APIError) -> SessionResponse {
        try await client.send(APIRequest(.get, Path.session), accessToken: accessToken)
            .decode(SessionResponse.self)
    }

    /// Tells the server to revoke the refresh token's whole family. Needs no bearer, so it works
    /// with a lapsed access token.
    func logout(refreshToken: String?) async throws(APIError) {
        let body: RequestBody =
            if let refreshToken {
                try .json(encoding: LogoutBody(refreshToken: refreshToken))
            } else {
                .none
            }
        _ = try await client.send(APIRequest(.post, Path.logout, body: body), accessToken: nil)
    }
}
