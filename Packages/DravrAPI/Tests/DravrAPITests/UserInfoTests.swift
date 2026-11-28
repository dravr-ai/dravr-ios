// ABOUTME: Tests that UserInfo decodes exactly what the server serialises, optional fields present or omitted.
// ABOUTME: Fixtures are built field by field from the server's DTO, cited below; the server has no JSON fixture of it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

/// Fixtures of the server's `UserInfo`.
///
/// Source: dravr-platform `crates/pierre-auth/src/dto/auth.rs`, `pub struct UserInfo` and
/// `EmailTombstoneInfo` (serde `Serialize`, field names as declared, `skip_serializing_if =
/// "Option::is_none"` on `tenant_id`, `email_verified`, `email_tombstone` and `activation`;
/// `display_name` is always written, `null` when unset). `activation` is `RegistrationActivation`
/// with `rename_all = "snake_case"`. `created_at` is `to_rfc3339()` of the user's timestamp
/// (`crates/pierre-routes-auth/src/login.rs`, `handle_session`). The server's tests do not
/// serialise this struct to JSON, so there is no fixture to copy: these are written from the DTO.
enum UserInfoFixture {
    /// An active account: what a sign-in returns for most people.
    static let active = """
        {
          "id": "0d5f3a52-8f0b-4c53-9d0e-3b1f6b7a9c11",
          "user_id": "0d5f3a52-8f0b-4c53-9d0e-3b1f6b7a9c11",
          "email": "lea@example.com",
          "display_name": "Léa",
          "is_admin": false,
          "role": "user",
          "user_status": "active",
          "tenant_id": "7b0c1f0e-2a53-4f2b-8a3e-5d0b8d6f4e21",
          "email_verified": true,
          "activation": "active",
          "created_at": "2026-06-09T14:03:22.418731+00:00",
          "locale": "fr",
          "coaching_persona": "enthusiast",
          "manages_roster": false,
          "analytics_consent": true,
          "analytics_consent_answered": true
        }
        """

    /// A pending account whose email belonged to a deleted account, with every optional field
    /// the server omits when it has nothing to say left out.
    static let pending = """
        {
          "id": "5a1e0a39-0b0f-4a9d-b4f7-7b8e2f0d3c44",
          "user_id": "5a1e0a39-0b0f-4a9d-b4f7-7b8e2f0d3c44",
          "email": "marc@example.com",
          "display_name": null,
          "is_admin": false,
          "role": "user",
          "user_status": "pending",
          "email_verified": false,
          "email_tombstone": {"tombstone_id": "t-1", "deleted_at": "2026-10-01T08:00:00+00:00"},
          "activation": "confirm_email",
          "created_at": "2026-11-27T17:15:02+00:00",
          "locale": "en",
          "coaching_persona": "casual",
          "manages_roster": false,
          "analytics_consent": false,
          "analytics_consent_answered": false
        }
        """

    /// A suspended admin with roster access: `tenant_id`, `email_verified`, `email_tombstone`
    /// and `activation` are all omitted.
    static let minimal = """
        {
          "id": "9c2b7d10-55aa-4e0c-a1b2-0f9e8d7c6b5a",
          "user_id": "9c2b7d10-55aa-4e0c-a1b2-0f9e8d7c6b5a",
          "email": "coach@example.com",
          "display_name": "Coach",
          "is_admin": true,
          "role": "admin",
          "user_status": "suspended",
          "created_at": "2025-06-09T00:00:00Z",
          "locale": "de",
          "coaching_persona": "coach",
          "manages_roster": true,
          "analytics_consent": false,
          "analytics_consent_answered": true
        }
        """

    static func decode(_ json: String) throws -> UserInfo {
        try WireCoding.makeDecoder().decode(UserInfo.self, from: Data(json.utf8))
    }
}

@Suite("UserInfo")
struct UserInfoTests {
    @Test("decodes an active account with every field")
    func active() throws {
        let user = try UserInfoFixture.decode(UserInfoFixture.active)
        #expect(user.id == "0d5f3a52-8f0b-4c53-9d0e-3b1f6b7a9c11")
        #expect(user.userID == user.id)
        #expect(user.email == "lea@example.com")
        #expect(user.displayName == "Léa")
        #expect(user.isAdmin == false)
        #expect(user.role == .user)
        #expect(user.userStatus == .active)
        #expect(user.tenantID == "7b0c1f0e-2a53-4f2b-8a3e-5d0b8d6f4e21")
        #expect(user.emailVerified == true)
        #expect(user.emailTombstone == nil)
        #expect(user.activation == .active)
        #expect(user.createdAt == WireCoding.timestamp("2026-06-09T14:03:22.418731+00:00"))
        #expect(user.locale == "fr")
        #expect(user.coachingPersona == .enthusiast)
        #expect(user.managesRoster == false)
        #expect(user.analyticsConsent == true)
        #expect(user.analyticsConsentAnswered == true)
    }

    @Test("decodes a pending account, its tombstone and a null display name")
    func pending() throws {
        let user = try UserInfoFixture.decode(UserInfoFixture.pending)
        #expect(user.displayName == nil)
        #expect(user.userStatus == .pending)
        #expect(user.tenantID == nil)
        #expect(user.emailVerified == false)
        #expect(user.activation == .confirmEmail)
        #expect(user.emailTombstone?.tombstoneID == "t-1")
        #expect(user.emailTombstone?.deletedAt == WireCoding.timestamp("2026-10-01T08:00:00Z"))
        #expect(user.analyticsConsentAnswered == false)
    }

    @Test("an omitted optional is absent, never false")
    func minimal() throws {
        let user = try UserInfoFixture.decode(UserInfoFixture.minimal)
        #expect(user.role == .admin)
        #expect(user.isAdmin)
        #expect(user.userStatus == .suspended)
        #expect(user.managesRoster)
        #expect(user.coachingPersona == .coach)
        #expect(user.tenantID == nil)
        #expect(user.emailVerified == nil)
        #expect(user.emailTombstone == nil)
        #expect(user.activation == nil)
    }

    @Test("the payload has no tier: a tier the server does not send is not required, and one it adds is ignored")
    func noTier() throws {
        #expect(!UserInfoFixture.active.contains("tier"))
        let withExtras = UserInfoFixture.active.replacingOccurrences(
            of: "\"locale\": \"fr\",", with: "\"locale\": \"fr\", \"tier\": \"pro\", \"coaches_others\": true,")
        #expect(try UserInfoFixture.decode(withExtras) == UserInfoFixture.decode(UserInfoFixture.active))
    }

    @Test("values this build does not know still decode")
    func openValues() throws {
        let json = UserInfoFixture.active
            .replacingOccurrences(of: "\"role\": \"user\"", with: "\"role\": \"support\"")
            .replacingOccurrences(of: "\"activation\": \"active\"", with: "\"activation\": \"waitlist\"")
            .replacingOccurrences(
                of: "\"coaching_persona\": \"enthusiast\"", with: "\"coaching_persona\": \"power_athlete\"")
        let user = try UserInfoFixture.decode(json)
        #expect(user.role == UserRole(rawValue: "support"))
        #expect(user.activation == AccountActivation(rawValue: "waitlist"))
        #expect(user.coachingPersona == .powerAthlete)
        #expect(AccountActivation.review.rawValue == "review")
    }

    @Test(
        "a required field that is missing fails the decode",
        arguments: ["email", "role", "user_status", "created_at", "manages_roster"])
    func requiredFields(field: String) throws {
        let lines = UserInfoFixture.active.split(separator: "\n").filter { !$0.contains("\"\(field)\"") }
        #expect(throws: DecodingError.self) {
            try UserInfoFixture.decode(lines.joined(separator: "\n"))
        }
    }

    @Test("what the client stores decodes back to the same user, under the wire's key names")
    func roundTrip() throws {
        for fixture in [UserInfoFixture.active, UserInfoFixture.pending, UserInfoFixture.minimal] {
            let user = try UserInfoFixture.decode(fixture)
            let data = try WireCoding.makeEncoder().encode(user)
            let decoded = try WireCoding.makeDecoder().decode(UserInfo.self, from: data)
            #expect(decoded.id == user.id)
            #expect(decoded.userStatus == user.userStatus)
            #expect(decoded.emailTombstone?.tombstoneID == user.emailTombstone?.tombstoneID)
            #expect(abs(decoded.createdAt.timeIntervalSince(user.createdAt)) < 0.001)
            let text = try #require(String(bytes: data, encoding: .utf8))
            #expect(text.contains("\"user_status\""))
            #expect(text.contains("\"manages_roster\""))
            #expect(!text.contains("userStatus"))
        }
    }
}
