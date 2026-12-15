// ABOUTME: Tests that the user's legal status decodes as the server sends it: present, absent, never accepted, notice period.
// ABOUTME: Also the refusal that names a requirement, and the standing each status and refusal gives the account.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

/// Fixtures of the server's `LegalStatus`.
///
/// Source: dravr-platform `crates/pierre-core/src/models/legal_acceptance.rs`, `LegalStatus`,
/// `LegalRequirement` and `LegalAcceptedVersions` (serde `Serialize`, field names as declared;
/// `accepted` is written `null` when the account never accepted). `blocking` and
/// `required.effective_at` are the notice period's fields, which older servers omit.
enum LegalFixture {
    /// The requirement in force, as the server writes it.
    static func required(effectiveAt: String? = nil, terms: String = "2026-12-01") -> String {
        let effective = effectiveAt.map { #","effective_at":"\#($0)""# } ?? ""
        return """
            {"terms_version":"\(terms)","privacy_version":"2026-12-01","min_age":16,\
            "terms_url":"https://dravr.ai/terms","privacy_url":"https://dravr.ai/privacy"\(effective)}
            """
    }

    /// An account that accepted earlier versions.
    static let acceptedEarlier =
        #"{"terms_version":"2026-06-01","privacy_version":"2026-06-01","accepted_at":"2026-06-09T14:03:22.418731+00:00"}"#

    /// A status: `blocking` and `ask_only` are written only when given.
    static func status(
        outstanding: Bool, blocking: Bool? = nil, accepted: String? = nil, required: String = required(),
        askOnly: Bool? = nil
    ) -> String {
        let blockingMember = blocking.map { #","blocking":\#($0)"# } ?? ""
        let askOnlyMember = askOnly.map { #","ask_only":\#($0)"# } ?? ""
        return
            #"{"required":\#(required),"accepted":\#(accepted ?? "null"),"outstanding":\#(outstanding)\#(blockingMember)\#(askOnlyMember)}"#
    }

    /// The active user of ``UserInfoFixture`` carrying `legal`.
    static func user(legal: String) -> String {
        UserInfoFixture.active.replacingOccurrences(
            of: "\"analytics_consent_answered\": true",
            with: "\"analytics_consent_answered\": true, \"legal\": \(legal)")
    }

    /// A `403 LegalAcceptanceRequired` as the server answers any call, with the
    /// requirement in `details.required`.
    static func refusal(status: Int = 403, code: String = "LegalAcceptanceRequired", required: String? = required())
        -> String
    {
        let requiredMember = required.map { #","required":\#($0)"# } ?? ""
        return """
            {"code":"\(code)","message":"m","details":{"action":"accept_legal_terms"\(requiredMember)},\
            "timestamp":"2026-12-08T17:15:02Z"}
            """
    }
}

@Suite("Legal status")
struct LegalStatusTests {
    @Test("decodes a user that owes a first acceptance: accepted is null, outstanding, no notice fields")
    func neverAccepted() throws {
        let user = try UserInfoFixture.decode(LegalFixture.user(legal: LegalFixture.status(outstanding: true)))
        let legal = try #require(user.legal)
        #expect(legal.accepted == nil)
        #expect(legal.outstanding)
        #expect(legal.blocking == nil)
        #expect(legal.isBlocking, "an older server's outstanding acceptance refuses")
        #expect(!legal.isNoticeDue)
        #expect(legal.required.termsVersion == "2026-12-01")
        #expect(legal.required.privacyVersion == "2026-12-01")
        #expect(legal.required.minAge == 16)
        #expect(legal.required.termsPage == URL(string: "https://dravr.ai/terms"))
        #expect(legal.required.privacyPage == URL(string: "https://dravr.ai/privacy"))
        #expect(legal.required.effectiveAt == nil)
        #expect(legal.required.effectiveDay == nil)
    }

    @Test("decodes a notice period: accepted earlier, outstanding, not blocking, with the effective day")
    func noticePeriod() throws {
        let json = LegalFixture.status(
            outstanding: true, blocking: false, accepted: LegalFixture.acceptedEarlier,
            required: LegalFixture.required(effectiveAt: "2027-01-07"))
        let legal = try #require(try UserInfoFixture.decode(LegalFixture.user(legal: json)).legal)
        #expect(legal.accepted?.termsVersion == "2026-06-01")
        #expect(legal.accepted?.acceptedAt == WireCoding.timestamp("2026-06-09T14:03:22.418731+00:00"))
        #expect(legal.isNoticeDue)
        #expect(!legal.isBlocking)
        #expect(legal.required.effectiveAt == "2027-01-07")
        let day = try #require(legal.required.effectiveDay)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        #expect(utc.dateComponents([.year, .month, .day], from: day) == DateComponents(year: 2027, month: 1, day: 7))
    }

    @Test("decodes an existing account that is only asked: never accepted, not blocking, no day to meet")
    func askOnly() throws {
        let json = LegalFixture.status(outstanding: true, blocking: false, askOnly: true)
        let legal = try #require(try UserInfoFixture.decode(LegalFixture.user(legal: json)).legal)
        #expect(legal.askOnly == true)
        #expect(legal.isAskOnly)
        #expect(legal.accepted == nil)
        #expect(legal.isNoticeDue)
        #expect(!legal.isBlocking)
        #expect(legal.required.effectiveDay == nil)
    }

    @Test("a status with no ask_only, from an older server, is not an ask")
    func askOnlyAbsent() throws {
        let json = LegalFixture.status(
            outstanding: true, blocking: false, accepted: LegalFixture.acceptedEarlier,
            required: LegalFixture.required(effectiveAt: "2027-01-07"))
        let legal = try #require(try UserInfoFixture.decode(LegalFixture.user(legal: json)).legal)
        #expect(legal.askOnly == nil)
        #expect(!legal.isAskOnly)
    }

    @Test("blocking true refuses, and a settled status neither refuses nor prompts")
    func blockingAndSettled() throws {
        let blocking = try #require(
            try UserInfoFixture.decode(LegalFixture.user(legal: LegalFixture.status(outstanding: true, blocking: true)))
                .legal)
        #expect(blocking.isBlocking)
        #expect(!blocking.isNoticeDue)
        let settled = try #require(
            try UserInfoFixture.decode(
                LegalFixture.user(
                    legal: LegalFixture.status(
                        outstanding: false, blocking: false, accepted: LegalFixture.acceptedEarlier)
                )
            ).legal)
        #expect(!settled.isBlocking)
        #expect(!settled.isNoticeDue)
    }

    @Test("a user from a server that does not send legal decodes with none")
    func absent() throws {
        #expect(try UserInfoFixture.decode(UserInfoFixture.active).legal == nil)
    }

    @Test("an effective day that is not a date is no day, and the user still decodes")
    func malformedDay() throws {
        let json = LegalFixture.status(
            outstanding: true, blocking: false, required: LegalFixture.required(effectiveAt: "next month"))
        let legal = try #require(try UserInfoFixture.decode(LegalFixture.user(legal: json)).legal)
        #expect(legal.required.effectiveDay == nil)
    }

    @Test("a stored user with its legal status decodes back to the same status")
    func roundTrip() throws {
        let json = LegalFixture.status(
            outstanding: true, blocking: false, accepted: LegalFixture.acceptedEarlier,
            required: LegalFixture.required(effectiveAt: "2027-01-07"))
        let user = try UserInfoFixture.decode(LegalFixture.user(legal: json))
        let data = try WireCoding.makeEncoder().encode(user)
        let text = try #require(String(bytes: data, encoding: .utf8))
        #expect(text.contains("\"effective_at\""))
        #expect(text.contains("\"terms_url\""))
        let decoded = try WireCoding.makeDecoder().decode(UserInfo.self, from: data)
        #expect(decoded.legal?.required == user.legal?.required)
        #expect(decoded.legal?.blocking == false)
        #expect(decoded.legal?.accepted?.termsVersion == "2026-06-01")
    }

    @Test("a refusal names the action and the requirement it carries")
    func refusalRequirement() throws {
        let error = APIError(status: 403, body: Data(LegalFixture.refusal().utf8))
        guard case .server(let server) = error else {
            Issue.record("expected the API envelope: \(error)")
            return
        }
        #expect(server.refusal == .legalAcceptanceRequired)
        #expect(server.asksForLegalAcceptance)
        #expect(server.legalRequirement?.termsVersion == "2026-12-01")
        let stale = APIError(status: 400, body: Data(LegalFixture.refusal(status: 400, code: "InvalidInput").utf8))
        guard case .server(let staleServer) = stale else {
            Issue.record("expected the API envelope: \(stale)")
            return
        }
        #expect(staleServer.refusal == nil, "a 400 is not a refusal of the account")
        #expect(staleServer.asksForLegalAcceptance)
    }
}
