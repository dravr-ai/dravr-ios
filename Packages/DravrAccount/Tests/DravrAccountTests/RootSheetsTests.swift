// ABOUTME: Tests the root's one sheet: the legal notice before any requested sheet, and an open sheet never replaced.
// ABOUTME: What arrives under an open sheet waits for it to close; a closed notice stays closed until the next session check.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

/// A sheet a shell asks for, by name.
private struct Asked: Identifiable, Equatable, Sendable {
    let id: String
    /// What the request carries beyond its sheet, as a link's own token.
    var detail = ""

    static let checkIn = Self(id: "checkIn")
    static let settings = Self(id: "settings")
    static let today = Self(id: "today")
}

@Suite("Root sheets")
struct RootSheetsTests {
    private static func user(_ legal: [String: Any]?) throws -> UserInfo {
        let response = try LegalBodies.session(legal)
        let document = try #require(try JSONSerialization.jsonObject(with: response.body) as? [String: Any])
        let user = try JSONSerialization.data(withJSONObject: try #require(document["user"]))
        return try WireCoding.makeDecoder().decode(UserInfo.self, from: user)
    }

    /// An account in its notice period.
    private static func noticeUser() throws -> UserInfo {
        try user(LegalBodies.status(outstanding: true, blocking: false, accepted: true))
    }

    /// An account that owes nothing.
    private static func settledUser() throws -> UserInfo {
        try user(LegalBodies.status(outstanding: false, blocking: false, accepted: true))
    }

    private static var notice: RootSheet<Asked> {
        .legalNotice(
            LegalStatus(
                required: LegalRequirement(
                    termsVersion: LegalBodies.current, privacyVersion: LegalBodies.current, minAge: 16,
                    termsURL: "https://dravr.ai/terms", privacyURL: "https://dravr.ai/privacy", effectiveAt: nil),
                accepted: nil, outstanding: true, blocking: false, askOnly: nil))
    }

    @Test("a request made under the notice waits for it, then opens")
    func requestWaitsForNotice() throws {
        var sheets = RootSheets<Asked>()
        sheets.update(for: try Self.noticeUser(), check: 1)
        #expect(sheets.presented?.id == Self.notice.id)
        sheets.request(.checkIn)
        #expect(sheets.presented?.id == Self.notice.id)
        #expect(sheets.waiting == [.checkIn])
        sheets.close(Self.notice)
        #expect(sheets.presented == .requested(.checkIn))
        #expect(sheets.waiting.isEmpty)
    }

    @Test("a notice due under an open sheet waits for it, then opens")
    func noticeWaitsForOpenSheet() throws {
        var sheets = RootSheets<Asked>()
        sheets.update(for: try Self.settledUser(), check: 1)
        sheets.request(.checkIn)
        #expect(sheets.presented == .requested(.checkIn))
        sheets.update(for: try Self.noticeUser(), check: 2)
        #expect(sheets.presented == .requested(.checkIn))
        sheets.close(.requested(.checkIn))
        #expect(sheets.presented?.id == Self.notice.id)
    }

    @Test("the notice opens before requests made earlier that are still waiting")
    func noticeBeforeWaitingRequests() throws {
        var sheets = RootSheets<Asked>()
        sheets.update(for: try Self.settledUser(), check: 1)
        sheets.request(.settings)
        sheets.request(.checkIn)
        sheets.update(for: try Self.noticeUser(), check: 2)
        sheets.close(.requested(.settings))
        #expect(sheets.presented?.id == Self.notice.id)
        sheets.close(Self.notice)
        #expect(sheets.presented == .requested(.checkIn))
    }

    @Test("requests open in the order they were made, each once")
    func requestsInOrderOnce() throws {
        var sheets = RootSheets<Asked>()
        sheets.update(for: try Self.settledUser(), check: 1)
        sheets.request(.today)
        sheets.request(.checkIn)
        sheets.request(.today)
        sheets.request(.checkIn)
        #expect(sheets.presented == .requested(.today))
        #expect(sheets.waiting == [.checkIn])
        sheets.close(.requested(.today))
        #expect(sheets.presented == .requested(.checkIn))
        sheets.close(.requested(.checkIn))
        #expect(sheets.presented == nil)
    }

    @Test("a closed notice stays closed for its session check and comes back at the next")
    func closedNoticeUntilNextCheck() throws {
        var sheets = RootSheets<Asked>()
        let user = try Self.noticeUser()
        sheets.update(for: user, check: 1)
        sheets.close(Self.notice)
        #expect(sheets.presented == nil)
        sheets.update(for: user, check: 1)
        #expect(sheets.presented == nil)
        sheets.update(for: user, check: 2)
        #expect(sheets.presented?.id == Self.notice.id)
    }

    @Test("an accepted notice goes, and what waited under it opens")
    func acceptedNoticeGoes() throws {
        var sheets = RootSheets<Asked>()
        sheets.update(for: try Self.noticeUser(), check: 1)
        sheets.request(.checkIn)
        sheets.update(for: try Self.settledUser(), check: 1)
        #expect(sheets.presented == .requested(.checkIn))
    }

    @Test("closing a sheet that is not on screen closes nothing")
    func staleCloseIgnored() throws {
        var sheets = RootSheets<Asked>()
        sheets.update(for: try Self.noticeUser(), check: 1)
        sheets.request(.checkIn)
        sheets.close(.requested(.checkIn))
        #expect(sheets.presented?.id == Self.notice.id)
        #expect(sheets.waiting == [.checkIn])
    }

    @Test("a root seeded for an account in its notice period opens on the notice")
    func seededRootOpensOnNotice() throws {
        var sheets = RootSheets<Asked>(for: try Self.noticeUser(), check: 1)
        #expect(sheets.presented?.id == Self.notice.id)
        sheets.request(.checkIn)
        #expect(sheets.presented?.id == Self.notice.id)
        #expect(sheets.waiting == [.checkIn])
    }

    @Test("a push that opens elsewhere closes the requested sheet and drops what waited")
    func withdrawClosesRequests() throws {
        var sheets = RootSheets<Asked>(for: try Self.settledUser(), check: 1)
        sheets.request(.settings)
        sheets.request(.today)
        sheets.withdrawRequests()
        #expect(sheets.presented == nil)
        #expect(sheets.waiting.isEmpty)
    }

    @Test("a push that opens elsewhere leaves the notice on screen, not closed")
    func withdrawKeepsNotice() throws {
        let user = try Self.noticeUser()
        var sheets = RootSheets<Asked>(for: user, check: 1)
        sheets.request(.checkIn)
        sheets.withdrawRequests()
        #expect(sheets.presented?.id == Self.notice.id)
        #expect(sheets.waiting.isEmpty)
        // Not recorded as closed: the same session check still shows it.
        sheets.update(for: user, check: 1)
        #expect(sheets.presented?.id == Self.notice.id)
    }

    @Test("a push that opens elsewhere over a requested sheet brings the due notice, not a request")
    func withdrawThenNotice() throws {
        var sheets = RootSheets<Asked>(for: try Self.settledUser(), check: 1)
        sheets.request(.settings)
        sheets.request(.today)
        sheets.update(for: try Self.noticeUser(), check: 2)
        sheets.withdrawRequests()
        #expect(sheets.presented?.id == Self.notice.id)
        #expect(sheets.waiting.isEmpty)
    }

    @Test("a check-in asked for by a link replaces the open Settings")
    func replaceOpenRequest() throws {
        var sheets = RootSheets<Asked>(for: try Self.settledUser(), check: 1)
        sheets.request(.settings)
        sheets.request(.today)
        sheets.replaceRequests(with: .checkIn)
        #expect(sheets.presented == .requested(.checkIn))
        #expect(sheets.waiting.isEmpty)
    }

    @Test("a check-in asked for again while it is open stays open as it is")
    func replaceKeepsSameSheet() throws {
        var sheets = RootSheets<Asked>(for: try Self.settledUser(), check: 1)
        sheets.request(.checkIn)
        sheets.request(.today)
        sheets.replaceRequests(with: .checkIn)
        #expect(sheets.presented == .requested(.checkIn))
        #expect(sheets.waiting.isEmpty)
    }

    @Test("a link asked for again while its sheet is open keeps the sheet and hands it the new request")
    func replaceHandsSameSheetNewValue() throws {
        var sheets = RootSheets<Asked>(for: try Self.settledUser(), check: 1)
        sheets.replaceRequests(with: Asked(id: "link", detail: "first"))
        sheets.request(.today)
        sheets.replaceRequests(with: Asked(id: "link", detail: "second"))
        #expect(sheets.presented == .requested(Asked(id: "link", detail: "second")))
        #expect(sheets.waiting.isEmpty)
    }

    @Test("a check-in asked for by a link under the notice waits for it")
    func replaceWaitsForNotice() throws {
        var sheets = RootSheets<Asked>(for: try Self.noticeUser(), check: 1)
        sheets.request(.settings)
        sheets.replaceRequests(with: .checkIn)
        #expect(sheets.presented?.id == Self.notice.id)
        #expect(sheets.waiting == [.checkIn])
    }

    @Test("the notice on screen follows new versions in place")
    func noticeRedrawsInPlace() throws {
        var sheets = RootSheets<Asked>(for: try Self.noticeUser(), check: 1)
        let later = try Self.user(
            LegalBodies.status(outstanding: true, blocking: false, accepted: true, version: "2099-02-01"))
        sheets.update(for: later, check: 1)
        guard case .legalNotice(let legal) = sheets.presented else {
            Issue.record("The notice left the screen: \(String(describing: sheets.presented))")
            return
        }
        #expect(legal.required.termsVersion == "2099-02-01")
    }

    @Test("a notice closed after the session check moved on stays closed for the newest check")
    func noticeClosedAtNewestCheck() throws {
        let user = try Self.noticeUser()
        var sheets = RootSheets<Asked>(for: try Self.settledUser(), check: 1)
        sheets.request(.settings)
        sheets.update(for: user, check: 2)
        sheets.close(.requested(.settings))
        #expect(sheets.presented?.id == Self.notice.id)
        sheets.close(Self.notice)
        sheets.update(for: user, check: 2)
        #expect(sheets.presented == nil)
        sheets.update(for: user, check: 3)
        #expect(sheets.presented?.id == Self.notice.id)
    }

    @Test("a check-in asked for again under the notice waits once")
    func replaceUnderNoticeNoDuplicate() throws {
        var sheets = RootSheets<Asked>(for: try Self.noticeUser(), check: 1)
        sheets.replaceRequests(with: .checkIn)
        sheets.replaceRequests(with: .checkIn)
        #expect(sheets.waiting == [.checkIn])
    }

    @Test("two sheets of one kind for different things each open")
    func distinctIDsBothOpen() throws {
        var sheets = RootSheets<Asked>(for: try Self.settledUser(), check: 1)
        let strava = Asked(id: "reconnect-strava")
        let garmin = Asked(id: "reconnect-garmin")
        sheets.request(strava)
        sheets.request(garmin)
        #expect(sheets.presented == .requested(strava))
        #expect(sheets.waiting == [garmin])
    }
}
