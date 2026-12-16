// ABOUTME: Tests the readings the settings screens are drawn from: source rows, routine choices, quiet hours, deletion.
// ABOUTME: Each reading runs on captured answers, so a row shows what the live server's card asks for.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

private struct CardList: Decodable {
    let providers: [ProviderCard]
}

private func cards(_ fixture: Fixture) throws -> [String: ProviderCard] {
    let list = try WireCoding.makeDecoder().decode(CardList.self, from: fixture.data())
    return Dictionary(uniqueKeysWithValues: list.providers.map { ($0.provider, $0) })
}

private func decoded<Value: Decodable>(_ type: Value.Type, _ fixture: Fixture) throws -> Value {
    try WireCoding.makeDecoder().decode(type, from: fixture.data())
}

/// A card body with `edit` applied to one captured card, for the states no capture holds.
private func card(_ key: String, in fixture: Fixture, _ edit: (inout [String: Any]) -> Void) throws -> ProviderCard {
    let document = try #require(try JSONSerialization.jsonObject(with: fixture.data()) as? [String: Any])
    var row = try #require((document["providers"] as? [[String: Any]])?.first { $0["provider"] as? String == key })
    edit(&row)
    return try WireCoding.makeDecoder().decode(ProviderCard.self, from: JSONSerialization.data(withJSONObject: row))
}

@Suite("Data-source rows")
struct SourceRowTests {
    @Test("a connected card asks nothing and offers to disconnect")
    func connected() throws {
        let row = SourceRow(try #require(try cards(.providers)["sciotte"]))
        #expect(row.status == .connected)
        #expect(row.action == nil)
        #expect(row.canDisconnect)
    }

    @Test("an authorization card connects through the system's web sheet, with WHOOP's notice first")
    func authorize() throws {
        let all = try cards(.providers)
        let wahoo = SourceRow(try #require(all["wahoo"]))
        #expect(wahoo.action == .authorize(provider: "wahoo", notice: nil, offered: []))
        #expect(!wahoo.canDisconnect)
        let whoop = SourceRow(try #require(all["whoop"]))
        #expect(whoop.action == .authorize(provider: "whoop", notice: .whoop, offered: []))
    }

    @Test("Garmin on its account sign-in offers its two consents; TrainingPeaks owes nothing it did not ask")
    func accountSignIn() throws {
        let all = try cards(.providersAthlete)
        let garmin = SourceRow(try #require(all["sciotte_garmin"]))
        #expect(garmin.action == .accountSignIn(.garmin, notice: nil, offered: [.garminAI, .garminWorkoutTransfer]))
        let trainingPeaks = SourceRow(try #require(all["sciotte_trainingpeaks"]))
        #expect(trainingPeaks.action == .accountSignIn(.trainingpeaks, notice: nil, offered: []))
    }

    @Test("Intervals.icu opens its key form when no authorization app serves it, else the choice")
    func intervals() throws {
        let keyOnly = SourceRow(try #require(try cards(.providers)["intervals_icu"]))
        #expect(keyOnly.action == .intervals(.key))
        let both = try card("intervals_icu", in: .providers) { $0["own_app_required"] = false }
        #expect(SourceRow(both).action == .intervals(.choose))
    }

    @Test("a dead connection reconnects through the account sign-in, whichever backend served it")
    func reconnect() throws {
        let dead = try card("sciotte", in: .providers) { $0["needs_reauth"] = true }
        let row = SourceRow(dead)
        #expect(row.status == .reconnect)
        #expect(row.action == .accountSignIn(.strava, notice: nil, offered: []))
    }

    @Test("a connected card with no history offers the sign-in that brings it in")
    func history() throws {
        let card = try card("sciotte", in: .providers) {
            $0["history"] = ["state": "needed", "sign_in_target": "sciotte_garmin"]
        }
        let row = SourceRow(card)
        #expect(row.status == .historyNeeded)
        #expect(row.action == .addHistory(.garmin))
    }

    @Test("a card read through a coach names the coach, and is not the person's to disconnect")
    func delegated() throws {
        let card = try card("sciotte_trainingpeaks", in: .providers) {
            $0["connection_type"] = "delegated"
            $0["delegation"] = [
                "connection_id": "c1", "group_id": "g1", "group_name": "Squad", "coach_display_name": "Marc",
                "status": "confirmed", "coach_needs_reauth": false,
            ]
        }
        let row = SourceRow(card)
        #expect(row.delegation == .connectedThrough(coach: "Marc"))
        #expect(!row.canDisconnect)
    }

    @Test("the consent switches show only on a connected card that asks the consent")
    func consents() throws {
        let garmin = try card("sciotte_garmin", in: .providers) { $0["connected"] = true }
        #expect(SourceRow(garmin).offersAIConsent)
        #expect(SourceRow(garmin).offersTransferConsent)
        let notConnected = SourceRow(try #require(try cards(.providers)["sciotte_garmin"]))
        #expect(!notConnected.offersAIConsent)
    }
}

@Suite("Browser sign-in landing")
struct BrowserSignInLandingTests {
    private let garmin = BrowserSignIn(
        provider: "garmin", loginURL: "https://sso.garmin.com/portal/sso/en-US/sign-in",
        successPatterns: ["connect.garmin.com/app", "connect.garmin.com/modern"], cookieDomain: "garmin.com",
        rememberCookie: "CASRMC")

    @Test(
        "a page is the landing only over https, under the cookie domain, with a pattern in its host and path",
        arguments: [
            ("https://connect.garmin.com/app/home", true),
            ("https://connect.garmin.com/modern/", true),
            ("http://connect.garmin.com/app/home", false),
            ("https://sso.garmin.com/portal/sso/en-US/sign-in?service=https://connect.garmin.com/app", false),
            ("https://connect.garmin.com.evil.example/app", false),
            ("https://evil.example/connect.garmin.com/app", false),
        ])
    func landing(address: String, landed: Bool) throws {
        #expect(garmin.landed(at: try #require(URL(string: address))) == landed)
    }

    @Test("only the cookies set under the cookie domain are handed over")
    func cookies() throws {
        func cookie(_ name: String, _ domain: String) throws -> HTTPCookie {
            try #require(
                HTTPCookie(properties: [.name: name, .value: "v", .domain: domain, .path: "/", .secure: "TRUE"]))
        }
        let handed = garmin.sessionCookies(from: [
            try cookie("session", ".garmin.com"), try cookie("sso", "sso.garmin.com"),
            try cookie("tracker", ".ads.example"),
        ])
        #expect(handed.map(\.name) == ["session", "sso"])
    }
}

@Suite("Routine choices")
struct RoutineChoiceTests {
    @Test("a routine whose cadence was never chosen reads as off, with no hour")
    func neverChosen() throws {
        let checkIn = try decoded(CheckInPreference.self, .checkIn)
        #expect(CheckInChoice.selected(checkIn) == .off)
        #expect(CheckInChoice.hour(of: checkIn) == nil)
    }

    @Test("a running cadence goes out at the server's hour")
    func hour() throws {
        let checkIn = try WireCoding.makeDecoder().decode(
            CheckInPreference.self, from: Data(#"{"cadence":"daily","local_hour":8}"#.utf8))
        #expect(CheckInChoice.hour(of: checkIn) == DateComponents(hour: 8, minute: 0))
    }

    @Test("the brief's last run reads its outcome; one never run says so")
    func lastRun() throws {
        let brief = try decoded(CoachBrief.self, .coachBrief)
        guard case .ran(let outcome, _) = try #require(BriefRunLine(brief)) else {
            Issue.record("a brief that ran read as never run")
            return
        }
        #expect(outcome == .withheld)
        #expect(brief.isActive)
        #expect(CoachBrief.hours.contains(brief.hour))
    }

    @Test("a moment is today, yesterday or another day in the reader's calendar")
    func relativeDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Toronto"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 9)))
        let earlier = try #require(calendar.date(byAdding: .hour, value: -3, to: now))
        let lastNight = try #require(calendar.date(byAdding: .hour, value: -12, to: now))
        let lastWeek = try #require(calendar.date(byAdding: .day, value: -6, to: now))
        #expect(RelativeDay(earlier, now: now, calendar: calendar) == .today)
        #expect(RelativeDay(lastNight, now: now, calendar: calendar) == .yesterday)
        #expect(RelativeDay(lastWeek, now: now, calendar: calendar) == .other)
    }
}

@Suite("Quiet hours")
struct QuietHoursTests {
    @Test("HH:MM reads both ways; anything else is no time", arguments: ["22:00", "07:05", "00:00", "23:59"])
    func roundTrip(wire: String) throws {
        #expect(try #require(TimeOfDay(wire: wire)).wire == wire)
    }

    @Test("a value the server cannot read is no time", arguments: ["7:00", "24:00", "12:60", "noon", "", "12:00:00"])
    func unreadable(wire: String) {
        #expect(TimeOfDay(wire: wire) == nil)
    }

    @Test("setting a window keeps every other member of the row; clearing it drops both ends")
    func setting() throws {
        let row = NotificationPreference(category: .coach, enabled: true, maxPerDay: 4)
        let start = QuietHours.defaultStart
        let quiet = QuietHours.setting(row, start: start, end: QuietHours.defaultEnd, timezone: "America/Toronto")
        #expect(quiet.quietHoursStart == "22:00")
        #expect(quiet.quietHoursEnd == "07:00")
        #expect(quiet.timezone == "America/Toronto")
        #expect(quiet.maxPerDay == 4)
        #expect(QuietHours.window(of: quiet)?.start == start)
        let cleared = QuietHours.setting(quiet, start: nil, end: nil, timezone: "Europe/Paris")
        #expect(QuietHours.window(of: cleared) == nil)
        #expect(cleared.quietHoursStart == nil && cleared.quietHoursEnd == nil)
        #expect(cleared.timezone == "America/Toronto")
        #expect(cleared.enabled && cleared.maxPerDay == 4)
    }
}

@Suite("Account deletion form")
struct DeletionFormTests {
    @Test("a blocked account cannot send the delete, whatever is typed")
    func blocked() throws {
        let preview = try decoded(AccountDeletionPreview.self, .accountDeletionPreview)
        #expect(!DeletionForm(email: "alice@acme.com", password: "secret").canSubmit(against: preview))
        #expect(preview.blockers.map(DeletionBlockerKind.init) == [.coachesCoachingGroup])
    }

    @Test("an unblocked account sends once the email and the asked password are typed")
    func ready() throws {
        let body = #"{"email":"a@b.c","requires_password":true,"providers":[],"blockers":[]}"#
        let preview = try WireCoding.makeDecoder().decode(AccountDeletionPreview.self, from: Data(body.utf8))
        #expect(!DeletionForm(email: " ", password: "secret").canSubmit(against: preview))
        #expect(!DeletionForm(email: "a@b.c").canSubmit(against: preview))
        let form = DeletionForm(email: " a@b.c ", password: "secret")
        #expect(form.canSubmit(against: preview))
        #expect(form.trimmedEmail == "a@b.c")
        #expect(form.passwordToSend(for: preview) == "secret")
    }

    @Test("the typed email confirms the account's once it is the same address, whatever its case")
    func confirmsEmail() throws {
        let body = #"{"email":"Alice@acme.com","requires_password":false,"providers":[],"blockers":[]}"#
        let preview = try WireCoding.makeDecoder().decode(AccountDeletionPreview.self, from: Data(body.utf8))
        #expect(!DeletionForm().confirmsEmail(of: preview))
        #expect(!DeletionForm(email: "alice@acme.co").confirmsEmail(of: preview))
        #expect(!DeletionForm(email: "bob@acme.com").confirmsEmail(of: preview))
        #expect(DeletionForm(email: " alice@ACME.com ").confirmsEmail(of: preview))
    }

    @Test("a blocker kind this build does not know still gets a sentence")
    func unknownBlocker() {
        #expect(DeletionBlockerKind(DeletionBlocker(kind: "something_new", detail: "x")) == .other)
    }

    @Test("a display name is stored trimmed, not empty and within the limit")
    func displayName() {
        #expect(DisplayName.isValid(" Léa "))
        #expect(DisplayName.normalized(" Léa ") == "Léa")
        #expect(!DisplayName.isValid("   "))
        #expect(!DisplayName.isValid(String(repeating: "a", count: DisplayName.maximumLength + 1)))
    }
}

@Suite("Coach relationship reading")
struct CoachRelationshipReadingTests {
    private func relationship() throws -> CoachRelationship {
        CoachRelationship(
            group: try decoded(CoachedGroup.self, .group), sharing: try decoded(CoachSharing.self, .coachSharing),
            consents: try decoded(CoachConsents.self, .coachConsents))
    }

    @Test("the coach is named for the people they coach, never for themselves")
    func coachName() throws {
        let relationship = try relationship()
        let coach = try #require(relationship.group.coachUserID)
        #expect(relationship.coachName(viewerID: "someone-else") == relationship.group.coachDisplayName)
        #expect(relationship.coachName(viewerID: coach) == nil)
    }

    @Test("the consents list what the relationship supports, in a fixed order, with their answers")
    func consents() throws {
        let rows = try relationship().consentRows
        #expect(rows.map(\.kind) == CoachConsentKind.allCases)
        #expect(rows.first { $0.kind == .missedSessions }?.granted == true)
        #expect(rows.first { $0.kind == .wellness }?.granted == false)
    }

    @Test("a read names the class of data it reached")
    func readClass() throws {
        let reads = try decoded(CoachReads.self, .coachReads)
        let read = try #require(reads.reads.first)
        #expect(CoachReadClass(read) != .other)
    }
}
