// ABOUTME: What the check-in routes answer: the day's stored answer, the day's state, last night as a source measured it.
// ABOUTME: Mirrors `AnswerBody` and `TodayBody` of dravr-platform `crates/pierre-server/src/routes/check_in_answers.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrPlan
public import Foundation

extension KeyedDecodingContainer {
    /// The day under `key`, written as the server writes one: `YYYY-MM-DD`.
    fileprivate func civilDate(forKey key: Key) throws -> CivilDate {
        let text = try decode(String.self, forKey: key)
        guard let date = CivilDate(text) else {
            throw DecodingError.dataCorruptedError(
                forKey: key, in: self, debugDescription: "not a YYYY-MM-DD day")
        }
        return date
    }
}

/// An answer the server holds (`POST` and `PUT /api/me/check-in/answers`, and the day's read).
public struct StoredCheckIn: Decodable, Equatable, Identifiable, Sendable {
    /// The answer's id, which a change names.
    public let id: String
    /// The athlete's local day it answers.
    public let date: CivilDate
    /// The answer.
    public let answer: CheckInAnswer
    /// When it was first given.
    public let answeredAt: Date
    /// Until when it can be changed.
    public let editableUntil: Date
    /// The thread its card is in; `nil` when no card could be posted.
    public let conversationID: String?
    /// Whether the human coach was told of it.
    public let coachAlerted: Bool

    private enum CodingKeys: String, CodingKey {
        case id, date
        case answeredAt = "answered_at"
        case editableUntil = "editable_until"
        case conversationID = "conversation_id"
        case coachAlerted = "coach_alerted"
    }

    /// Creates an answer as the server holds it.
    public init(
        id: String, date: CivilDate, answer: CheckInAnswer, answeredAt: Date, editableUntil: Date,
        conversationID: String? = nil, coachAlerted: Bool = false
    ) {
        self.id = id
        self.date = date
        self.answer = answer
        self.answeredAt = answeredAt
        self.editableUntil = editableUntil
        self.conversationID = conversationID
        self.coachAlerted = coachAlerted
    }

    /// Reads an answer; the answer's own keys sit beside the record's.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        date = try container.civilDate(forKey: .date)
        answer = try CheckInAnswer(from: decoder)
        answeredAt = try container.decode(Date.self, forKey: .answeredAt)
        editableUntil = try container.decode(Date.self, forKey: .editableUntil)
        conversationID = try container.decodeIfPresent(String.self, forKey: .conversationID)
        coachAlerted = try container.decode(Bool.self, forKey: .coachAlerted)
    }

    /// Whether the answer can still be changed at `now`.
    public func isEditable(at now: Date) -> Bool {
        now < editableUntil
    }
}

/// The night a source measured, shown as a fact beside the form and never asked.
public struct MeasuredNight: Decodable, Equatable, Sendable {
    /// Minutes asleep.
    public let minutes: Int
    /// When the night ended.
    public let endedAt: Date
    /// The source that measured it.
    public let source: String
    /// What a Garmin night owes wherever it is shown (`Garmin Forerunner 965`); `nil` for others.
    public let attribution: String?

    private enum CodingKeys: String, CodingKey {
        case minutes, source, attribution
        case endedAt = "ended_at"
    }

    /// Creates a night.
    public init(minutes: Int, endedAt: Date, source: String, attribution: String? = nil) {
        self.minutes = minutes
        self.endedAt = endedAt
        self.source = source
        self.attribution = attribution
    }
}

/// The pause standing from the athlete's latest answer.
public struct CheckInStandingPause: Decodable, Equatable, Sendable {
    /// Why they pause.
    public let reason: CheckInPause
    /// The day of the answer that carries it.
    public let since: CivilDate

    private enum CodingKeys: String, CodingKey {
        case reason, since
    }

    /// Creates a pause.
    public init(reason: CheckInPause, since: CivilDate) {
        self.reason = reason
        self.since = since
    }

    /// Reads a pause.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        reason = try container.decode(CheckInPause.self, forKey: .reason)
        since = try container.civilDate(forKey: .since)
    }
}

/// The day's check-in answered on a chat app rather than here.
public struct CheckInChatAnswer: Decodable, Equatable, Sendable {
    /// The chat app (`telegram`).
    public let channel: String
    /// When.
    public let answeredAt: Date

    private enum CodingKeys: String, CodingKey {
        case channel
        case answeredAt = "at"
    }
}

/// The check-in as the athlete's day stands (`GET /api/me/check-in/today`).
public struct CheckInToday: Decodable, Equatable, Sendable {
    /// The athlete's local day.
    public let date: CivilDate
    /// The day's answer, `nil` until given.
    public let answer: StoredCheckIn?
    /// The chat app the check-in was already answered on, `nil` when it was not.
    public let answeredOnChat: CheckInChatAnswer?
    /// The pause standing, `nil` when none.
    public let pause: CheckInStandingPause?
    /// Last night as a source measured it, `nil` when none did.
    public let lastNight: MeasuredNight?

    private enum CodingKeys: String, CodingKey {
        case date, answer, pause
        case answeredOnChat = "answered_on_chat"
        case lastNight = "last_night"
    }

    /// Creates the day's state.
    public init(
        date: CivilDate, answer: StoredCheckIn? = nil, answeredOnChat: CheckInChatAnswer? = nil,
        pause: CheckInStandingPause? = nil, lastNight: MeasuredNight? = nil
    ) {
        self.date = date
        self.answer = answer
        self.answeredOnChat = answeredOnChat
        self.pause = pause
        self.lastNight = lastNight
    }

    /// Reads the day's state.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        date = try container.civilDate(forKey: .date)
        answer = try container.decodeIfPresent(StoredCheckIn.self, forKey: .answer)
        answeredOnChat = try container.decodeIfPresent(CheckInChatAnswer.self, forKey: .answeredOnChat)
        pause = try container.decodeIfPresent(CheckInStandingPause.self, forKey: .pause)
        lastNight = try container.decodeIfPresent(MeasuredNight.self, forKey: .lastNight)
    }

    /// Whether the app still asks: nothing answered here, and not on a chat app either.
    public var asksAgain: Bool {
        answer == nil && answeredOnChat == nil
    }
}

/// The card of the athlete's tap answer on the `user` row it posted (`check_in` of a message).
public struct CheckInCard: Decodable, Equatable, Sendable {
    /// The stored answer the card shows.
    public let answerID: String
    /// The athlete's local day it answers.
    public let date: CivilDate
    /// The answer.
    public let answer: CheckInAnswer
    /// Until when it can be changed.
    public let editableUntil: Date
    /// Whether the server told the athlete's human coach of this answer (`coach_alerted`).
    ///
    /// The server reads it from the answer each time it serves the thread, so the card says it
    /// for every day's answer, not only today's; the answer's words alone never say it, since the
    /// server tells the coach once a day and only when the athlete shares their training.
    public let coachAlerted: Bool

    private enum CodingKeys: String, CodingKey {
        case answerID = "answer_id"
        case date
        case editableUntil = "editable_until"
        case coachAlerted = "coach_alerted"
    }

    /// Creates a card.
    public init(answerID: String, date: CivilDate, answer: CheckInAnswer, editableUntil: Date, coachAlerted: Bool) {
        self.answerID = answerID
        self.date = date
        self.answer = answer
        self.editableUntil = editableUntil
        self.coachAlerted = coachAlerted
    }

    /// Reads a card; the answer's own keys sit beside the card's.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        answerID = try container.decode(String.self, forKey: .answerID)
        date = try container.civilDate(forKey: .date)
        answer = try CheckInAnswer(from: decoder)
        editableUntil = try container.decode(Date.self, forKey: .editableUntil)
        coachAlerted = try container.decode(Bool.self, forKey: .coachAlerted)
    }

    /// Whether the card can still be edited at `now`.
    public func isEditable(at now: Date) -> Bool {
        now < editableUntil
    }
}
