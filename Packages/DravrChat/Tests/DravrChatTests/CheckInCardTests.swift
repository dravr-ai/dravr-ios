// ABOUTME: Tests the check-in card a thread read serves on the answer's row: its answer, its window and the coach.
// ABOUTME: Whether the coach was told is the card's `coach_alerted`, as the server read it off the answer, never its words.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrPlan
import Foundation
import Testing

@Suite("The check-in card on a thread row")
struct CheckInCardTests {
    /// The served row `CheckInBodies.card` with its card's answer and `coach_alerted` replaced.
    private static func row(answer: String, coachAlerted: Bool) throws -> ChatMessage {
        let json = CheckInBodies.card
            .replacingOccurrences(of: #""answer":"fatigue""#, with: #""answer":"\#(answer)""#)
            .replacingOccurrences(of: #""coach_alerted":false"#, with: #""coach_alerted":\#(coachAlerted)"#)
        return try CheckInBodies.decode(ChatMessage.self, json)
    }

    @Test("a row reads its card: the answer, its day, its window and whether the coach was told")
    func readsTheCard() throws {
        let card = try #require(try CheckInBodies.decode(ChatMessage.self, CheckInBodies.card).checkIn)

        #expect(card.answerID == "7d444840-9dc0-4f3c-8a3a-1b8a2cf8e1a1")
        #expect(card.date == (try #require(CivilDate(year: 2026, month: 11, day: 29))))
        #expect(card.answer == (try .tap(.fatigue)))
        #expect(card.editableUntil == (try Date("2026-11-29T12:18:00Z", strategy: .iso8601)))
        #expect(!card.coachAlerted)
    }

    @Test("a card the server says it told the coach of says so")
    func toldWhenTheServerSaysSo() throws {
        let card = try #require(try Self.row(answer: "pain_or_ill", coachAlerted: true).checkIn)

        #expect(card.coachAlerted)
    }

    @Test("a card whose answer alerts says nothing of the coach when the server told nobody")
    func neverFromTheWords() throws {
        let card = try #require(try Self.row(answer: "pain_or_ill", coachAlerted: false).checkIn)

        #expect(card.answer.alertsCoach)
        #expect(!card.coachAlerted)
    }

    @Test("a card that does not say whether the coach was told is refused, never read as untold")
    func refusedWithoutTheServersWord() {
        let json = CheckInBodies.card.replacingOccurrences(of: #","coach_alerted":false"#, with: "")

        #expect(throws: DecodingError.self) {
            try CheckInBodies.decode(ChatMessage.self, json)
        }
    }
}
