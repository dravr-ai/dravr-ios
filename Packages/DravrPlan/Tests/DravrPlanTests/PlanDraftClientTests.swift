// ABOUTME: Tests the live PlanDraftClient over the real transport: each subject-plan route's path, query, body and answer.
// ABOUTME: Also how a read decodes into the dates the draft changes, and the words the card says them in.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrPlan
import Foundation
import Testing

@Suite("Plan draft client")
struct PlanDraftClientTests {
    private static let thread = "work-thread-1"
    private static let english = Locale(identifier: "en")

    @Test("reads the subject plan of the coach's thread in the app's locale")
    func read() async throws {
        let body = try DraftFixture.open()
        let server = StubServer { _ in .json(200, body) }
        let client = PlanDraftClient(session: try server.signedInSession(), locale: "fr")

        let read = try await client.subjectPlan(conversationID: Self.thread)

        let request = try #require(server.requests.first)
        #expect(request.method == "GET")
        #expect(request.path == "/api/chat/conversations/\(Self.thread)/subject-plan")
        #expect(request.query == "locale=fr")
        #expect(request.header("Authorization") == "Bearer \(StubServer.accessToken)")
        #expect(read.athlete == PlanSubject(userID: DraftFixture.athleteID, displayName: DraftFixture.athleteName))
        #expect(read.proposedDates.map(\.description) == [DraftFixture.thursday, DraftFixture.friday])
        #expect(read.draftState == DraftState(conflicts: [], seasonRelaid: false))
    }

    @Test("each proposed date carries the draft's sessions and the live plan's, by title")
    func changes() throws {
        let read = try Fixture.decode(SubjectPlan.self, from: try DraftFixture.open())

        #expect(
            read.changes.map { [$0.date.description] + $0.proposed + ["/"] + $0.planned } == [
                [DraftFixture.thursday, DraftFixture.thresholdWorkout, "/", DraftFixture.plannedThursday],
                [DraftFixture.friday, DraftFixture.addedWorkout, "/"],
            ])
    }

    @Test("a read with no draft open changes no date")
    func noDraft() throws {
        let read = try Fixture.decode(SubjectPlan.self, from: try DraftFixture.closed())

        #expect(read.draft == nil)
        #expect(read.draftState == nil)
        #expect(read.changes.isEmpty)
    }

    @Test("publish posts whether to overwrite the athlete's changes, and reads the calendar push")
    func publish() async throws {
        let body = try DraftFixture.published(push: DraftFixture.pushed(skipped: 1))
        let server = StubServer { _ in .json(200, body) }
        let client = PlanDraftClient(session: try server.signedInSession(), locale: "fr")

        let published = try await client.publish(conversationID: Self.thread, overwrite: true)

        let request = try #require(server.requests.first)
        #expect(request.method == "POST")
        #expect(request.path == "/api/chat/conversations/\(Self.thread)/subject-plan/publish")
        #expect(request.body == #"{"overwrite_athlete_changes":true}"#)
        #expect(published.calendarPush == .pushed(complete: false))
    }

    @Test("revert posts no body to the date's route, in the app's locale, and reads the plan it answers")
    func revert() async throws {
        let body = try DraftFixture.open(proposed: [DraftFixture.friday])
        let server = StubServer { _ in .json(200, body) }
        let client = PlanDraftClient(session: try server.signedInSession(), locale: "fr")
        let thursday = try #require(CivilDate(DraftFixture.thursday))

        let read = try await client.revert(conversationID: Self.thread, date: thursday)

        let request = try #require(server.requests.first)
        #expect(request.method == "POST")
        #expect(
            request.path
                == "/api/chat/conversations/\(Self.thread)/subject-plan/draft/dates/\(DraftFixture.thursday)/revert")
        #expect(request.query == "locale=fr")
        #expect(request.body.isEmpty)
        #expect(read.changes.map(\.date.description) == [DraftFixture.friday])
    }

    @Test("a publish the athlete's changes refused arrives as a conflict, though its body has no code")
    func conflict() async throws {
        let body = try DraftFixture.conflict(weeks: ["2026-11-23"])
        let server = StubServer { _ in .json(409, body) }
        let client = PlanDraftClient(session: try server.signedInSession(), locale: "fr")

        let error = await #expect(throws: APIError.self) {
            try await client.publish(conversationID: Self.thread, overwrite: false)
        }
        #expect(error?.isConflict == true)
    }

    @Test("a changed date reads as the digest reads a proposal, with nothing planned said in words")
    func changeWords() throws {
        let read = try Fixture.decode(SubjectPlan.self, from: try DraftFixture.open())

        #expect(
            read.changes.map { PlanDraftWords.change($0, locale: Self.english) } == [
                "Thursday, Nov 26: Threshold 3 × 8 min instead of Easy run, 40 min",
                "Friday, Nov 27: Easy run, 30 min instead of nothing planned",
            ])
        #expect(PlanDraftWords.moreDates(read.changes, locale: Self.english) == nil)
    }

    @Test("past the dates the card names, the rest are counted")
    func moreDates() throws {
        let monday = try #require(CivilDate("2026-11-23"))
        let dates = (0..<9).map { monday.adding(days: $0).description }
        let read = try Fixture.decode(SubjectPlan.self, from: try DraftFixture.open(proposed: dates))

        #expect(PlanDraftWords.moreDates(read.changes, locale: Self.english) == "2 more dates")
    }

    @Test("a refused publish names the weeks both sides changed and a re-laid season")
    func conflictWords() throws {
        let state = DraftState(
            conflicts: [DraftConflict(weekStart: try #require(CivilDate("2026-11-23")))], seasonRelaid: true)

        #expect(
            PlanDraftWords.conflict(state, name: "Léa", locale: Self.english) == [
                "Léa's plan changed since this draft began",
                "Weeks changed in both the draft and the live plan: Nov 23",
                "Léa's season was rebuilt after this draft began, so the draft's weeks may no longer fit it.",
            ])
    }

    @Test(
        "a publish says the athlete was told, then their calendar by the gate's code",
        arguments: [
            (CalendarPush.pushed(complete: true), "It's on Léa's calendar too."),
            (
                .notPushed(reason: "no_calendar"),
                "Not on Léa's calendar: they haven't connected one Dravr can write to."
            ),
            (
                .notPushed(reason: "coach_follower"),
                "Not on Léa's calendar: their calendar app doesn't let you write it yet."
            ),
            (.notPushed(reason: "push_failed"), "Not on Léa's calendar yet. Ask the agent here why."),
        ])
    func publishedWords(push: CalendarPush, calendar: String) {
        #expect(
            PlanDraftWords.published(push, name: "Léa", locale: Self.english) == [
                "Published. Léa has been notified.", calendar,
            ])
    }

    @Test("the buttons say Propose to the athlete, then Publish anyway after a conflict, and Later")
    func buttonWords() {
        #expect(PlanDraftWords.publish(name: "Léa", overwrite: false, locale: Self.english) == "Propose to Léa")
        #expect(PlanDraftWords.publish(name: "Léa", overwrite: true, locale: Self.english) == "Publish anyway")
        #expect(PlanDraftWords.later(locale: Self.english) == "Later")
        #expect(
            PlanDraftWords.publish(name: "Léa", overwrite: false, locale: Locale(identifier: "fr")) == "Proposer à Léa")
        #expect(PlanDraftWords.later(locale: Locale(identifier: "fr")) == "Plus tard")
    }
}
