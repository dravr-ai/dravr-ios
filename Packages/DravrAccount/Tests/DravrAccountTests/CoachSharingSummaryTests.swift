// ABOUTME: Tests what the coach's screen says the coach and their AI tools get, and which refusals it can word.
// ABOUTME: Each summary is read from the captured relationship with the answers a member can give applied to it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

@Suite("Coach sharing summary")
struct CoachSharingSummaryTests {
    /// The captured relationship (a member who shares, with only the missed-session check on),
    /// with `sharing` and `consents` set over the captured documents.
    private func relationship(
        sharing: Bool = true, consents: [String: Any] = [:]
    ) throws -> CoachRelationship {
        let decoder = WireCoding.makeDecoder()
        var sharingDocument = try #require(
            try JSONSerialization.jsonObject(with: Fixture.coachSharing.data()) as? [String: Any])
        sharingDocument["consent"] = sharing
        var consentsDocument = try #require(
            try JSONSerialization.jsonObject(with: Fixture.coachConsents.data()) as? [String: Any])
        consentsDocument.merge(consents) { _, set in set }
        return CoachRelationship(
            group: try decoder.decode(CoachedGroup.self, from: Fixture.group.data()),
            sharing: try decoder.decode(
                CoachSharing.self, from: JSONSerialization.data(withJSONObject: sharingDocument)),
            consents: try decoder.decode(
                CoachConsents.self, from: JSONSerialization.data(withJSONObject: consentsDocument)))
    }

    @Test("a member who shares and granted nothing more: the coach sees the training, the tools read it")
    func sharingOnly() throws {
        let summary = try relationship().summary
        #expect(summary.isSharing)
        #expect(summary.seen == [.training, .plan, .messages])
        #expect(summary.readByTools == [.training, .plan])
        #expect(summary.told == [.missedSessions])
        #expect(summary.withheld == [.wellness, .healthRecords])
    }

    @Test("each grant adds what it lets through, and health records never reach the tools")
    func everythingGranted() throws {
        let summary = try relationship(consents: [
            "wellness_read": true, "sensitive_t2_read": true, "assistant_read": true, "routine_detection": true,
        ]).summary
        #expect(summary.seen == [.training, .plan, .messages, .wellness, .healthRecords])
        #expect(summary.readByTools == [.training, .plan, .wellness, .groupOverview])
        #expect(summary.told == [.missedSessions, .unusualBreaks])
        #expect(summary.withheld.isEmpty)
    }

    @Test("a member who stopped sharing gives the coach and the tools nothing, whatever else they granted")
    func notSharing() throws {
        let summary = try relationship(
            sharing: false,
            consents: ["wellness_read": true, "assistant_read": true, "routine_detection": true]
        ).summary
        #expect(summary == CoachSharingSummary(isSharing: false, seen: [], readByTools: [], told: [], withheld: []))
    }

    @Test("a consent the relationship does not offer is neither seen nor withheld")
    func unsupported() throws {
        let summary = try relationship(consents: [
            "wellness_read": true, "wellness_read_supported": false, "sensitive_t2_read_supported": false,
            "missed_session_check_supported": false,
        ]).summary
        #expect(summary.seen == [.training, .plan, .messages])
        #expect(summary.readByTools == [.training, .plan])
        #expect(summary.told.isEmpty)
        #expect(summary.withheld.isEmpty)
    }
}

@Suite("Coach write refusal")
struct CoachWriteRefusalTests {
    private static func refused(code: ServerErrorCode, status: Int = 403, reason: String?) -> AccountError {
        .api(.server(ServerError(status: status, code: code, message: "refused", reason: reason)))
    }

    @Test("a grant refused outside Dravr's app is named, from the server's own reason")
    func grantNeedsApp() {
        let error = Self.refused(code: .permissionDenied, reason: "consent_grant_needs_app")
        #expect(CoachWriteRefusal(error) == .grantNeedsApp)
    }

    @Test(
        "any other failure names no cause the screen can offer a way past",
        arguments: [
            refused(code: .permissionDenied, reason: nil),
            refused(code: .permissionDenied, reason: "something_else"),
            refused(code: .resourceNotFound, status: 404, reason: "consent_grant_needs_app"),
            AccountError.api(.transport(.offline)),
        ])
    func otherFailures(error: AccountError) {
        #expect(CoachWriteRefusal(error) == nil)
    }
}
