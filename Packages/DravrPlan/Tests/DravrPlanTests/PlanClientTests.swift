// ABOUTME: Tests the live PlanClient over the real URLSession transport and signed-in session.
// ABOUTME: Checks each read's path, query and bearer, the captured answers, and how a failure arrives.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrPlan
import Foundation
import Testing

@Suite("Plan client")
struct PlanClientTests {
    @Test("reads the season with the app's locale and the session's token")
    func season() async throws {
        let body = try Fixture.capture("athlete.training-plan")
        let server = StubServer { _ in .json(200, body) }
        let client = PlanClient(session: try server.signedInSession(), locale: "en")

        let response = try await client.trainingPlan()

        #expect(response.plan?.goalRace.name == "IM 70.3 Indian Wells")
        let request = try #require(server.requests.first)
        #expect(server.requests.count == 1)
        #expect(request.method == "GET")
        #expect(request.path == "/api/me/training-plan")
        #expect(request.query == "locale=en")
        #expect(request.header("Authorization") == "Bearer \(StubServer.accessToken)")
    }

    @Test("leaves the locale to the account when the app gives none")
    func noLocale() async throws {
        let body = try Fixture.capture("training-plan")
        let server = StubServer { _ in .json(200, body) }
        let client = PlanClient(session: try server.signedInSession(), locale: nil)

        let response = try await client.trainingPlan()

        #expect(response.plan == nil)
        #expect(server.requests.first?.query == nil)
    }

    @Test("reads a span of days by its first and last day")
    func calendar() async throws {
        let body = try Fixture.capture("calendar")
        let server = StubServer { _ in .json(200, body) }
        let client = PlanClient(session: try server.signedInSession(), locale: "en")
        let span = try CalendarSpan(
            first: try #require(CivilDate("2026-11-23")), last: try #require(CivilDate("2026-12-06")))

        let response = try await client.calendar(span)

        #expect(response.activities.count == 3)
        let request = try #require(server.requests.first)
        #expect(request.path == "/api/me/calendar")
        #expect(request.query == "from=2026-11-23&to=2026-12-06&locale=en")
    }

    @Test("a refusal arrives as the server's error, with its code")
    func refusal() async throws {
        let body = try Fixture.capture("error-404-conversation")
        let server = StubServer { _ in .json(404, body) }
        let client = PlanClient(session: try server.signedInSession(), locale: "en")

        let error = await #expect(throws: APIError.self) {
            try await client.trainingPlan()
        }
        guard case .server(let refusal) = error else {
            Issue.record("expected a server error, got \(String(describing: error))")
            return
        }
        #expect(refusal.status == 404)
        #expect(refusal.code == ServerErrorCode(rawValue: "ResourceNotFound"))
    }

    @Test("no network arrives as a transport failure")
    func offline() async throws {
        let server = StubServer { _ in .failure(.notConnectedToInternet) }
        let client = PlanClient(session: try server.signedInSession(), locale: "en")

        let error = await #expect(throws: APIError.self) {
            try await client.calendar(.week(containing: try #require(CivilDate("2026-11-28"))))
        }
        #expect(error == .transport(.offline))
    }

    @Test("a body that is not a plan answer is a decoding failure")
    func undecodable() async throws {
        let body = try Fixture.capture("error-404-conversation")
        let server = StubServer { _ in .json(200, body) }
        let client = PlanClient(session: try server.signedInSession(), locale: "en")

        let error = await #expect(throws: APIError.self) {
            try await client.trainingPlan()
        }
        guard case .decoding = error else {
            Issue.record("expected a decoding failure, got \(String(describing: error))")
            return
        }
    }
}

@Suite("Calendar span")
struct CalendarSpanTests {
    private func day(_ text: String) throws -> CivilDate {
        try #require(CivilDate(text))
    }

    @Test("a week runs Monday to Sunday", arguments: ["2026-11-23", "2026-11-26", "2026-11-29"])
    func week(date: String) throws {
        let span = CalendarSpan.week(containing: try day(date))
        #expect(span.first.description == "2026-11-23")
        #expect(span.last.description == "2026-11-29")
        #expect(span.days.count == 7)
        #expect(span.contains(try day(date)))
        #expect(!span.contains(try day("2026-11-30")))
    }

    @Test("one day is a span")
    func oneDay() throws {
        let today = try day("2026-11-28")
        #expect(try CalendarSpan(first: today, last: today).days == [today])
    }

    @Test("refuses a span that ends before it starts")
    func backwards() throws {
        let saturday = try day("2026-11-28")
        let friday = try day("2026-11-27")
        #expect(throws: CalendarSpanError.endsBeforeStart(first: saturday, last: friday)) {
            try CalendarSpan(first: saturday, last: friday)
        }
    }

    @Test("accepts 42 days and refuses 43, as the server does")
    func limit() throws {
        let monday = try day("2026-11-23")
        #expect(try CalendarSpan(first: monday, last: monday.adding(days: 41)).days.count == CalendarSpan.maximumDays)
        #expect(throws: CalendarSpanError.tooLong(days: 43)) {
            try CalendarSpan(first: monday, last: monday.adding(days: 42))
        }
    }
}
