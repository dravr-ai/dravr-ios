// ABOUTME: LiveCheckInService on the real URLSession transport: an answer's body, with the day a push named and without.
// ABOUTME: Pins the `for_date` field and the stale-day refusal as dravr-platform `routes/check_in_answers.rs` reads and writes them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import DravrPlan
import Foundation
import Testing

@Suite("The check-in routes on the live session")
struct LiveCheckInServiceTests {
    private static let stored = Data(CheckInBodies.stored.utf8)
    /// The refusal `refuse_stale` writes: the API error envelope, `details` naming both days.
    private static let stale = Data(
        """
        {"code":"ResourceLocked","message":"This check-in was for 2026-11-28; today's is 2026-11-29",
         "details":{"reason":"stale_check_in","for_date":"2026-11-28","today":"2026-11-29"},
         "request_id":"r-1","timestamp":"2026-11-29T12:03:00Z"}
        """.utf8)

    @Test("an answer from a push names its day as for_date beside the answer's own fields")
    func answerWithDay() async throws {
        let server = try ChatServer { _ in .json(201, Self.stored) }
        let service = LiveCheckInService(session: server.session)

        _ = try await service.answer(try .tap(.planOk), forDate: CivilDate("2026-11-29"))

        let request = try #require(server.requests.first)
        #expect(request.method == "POST")
        #expect(request.path == "/api/me/check-in/answers")
        let body = try #require(try JSONSerialization.jsonObject(with: request.body) as? [String: String])
        #expect(body == ["answer": "plan_ok", "for_date": "2026-11-29"])
    }

    @Test("a change from a push names its day too, and the sheet's answer names none")
    func changeWithDayAndSheetWithout() async throws {
        let server = try ChatServer { _ in .json(200, Self.stored) }
        let service = LiveCheckInService(session: server.session)

        _ = try await service.change("a-1", to: try .tap(.fatigue), forDate: CivilDate("2026-11-29"))
        _ = try await service.answer(try .tap(.fatigue), forDate: nil)

        let change = try #require(server.requests.first)
        #expect(change.method == "PUT")
        #expect(change.path == "/api/me/check-in/answers/a-1")
        let changed = try #require(try JSONSerialization.jsonObject(with: change.body) as? [String: String])
        #expect(changed == ["answer": "fatigue", "for_date": "2026-11-29"])
        let sheet = try #require(server.requests.last)
        let given = try #require(try JSONSerialization.jsonObject(with: sheet.body) as? [String: String])
        #expect(given == ["answer": "fatigue"])
    }

    @Test("a day that is no longer today is refused 409 stale_check_in")
    func staleRefusal() async throws {
        let server = try ChatServer { _ in .json(409, Self.stale) }
        let service = LiveCheckInService(session: server.session)

        await #expect {
            _ = try await service.answer(try .tap(.planOk), forDate: CivilDate("2026-11-28"))
        } throws: { error in
            guard case .server(let refusal) = error as? APIError else {
                return false
            }
            return refusal.status == 409 && refusal.reason == CheckInStaleness.reason
        }
    }
}
