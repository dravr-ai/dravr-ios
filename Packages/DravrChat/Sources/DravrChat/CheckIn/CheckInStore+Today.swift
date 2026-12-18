// ABOUTME: The check-in as Today shows it: waiting, answered, or answered and not sent, for the day the Today read shows.
// ABOUTME: Today's read lists the check-in a cadence asks and never its answer, so its row and the strip read the store through this.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrPlan

extension CheckInStore {
    /// Where the check-in of the day `response` shows stands; `nil` when that day is not the one
    /// this store's check-in is for, such as the tomorrow the server shows in the evening.
    ///
    /// Before the day's state is read, or when its read failed, the store's day is taken to be the
    /// athlete's today, and the check-in waits, as ``canAnswer`` says.
    ///
    /// ```swift
    /// TodayWords.rows(response, checkIn: checkIn.standing(on: response), locale: locale)
    /// ```
    public func standing(on response: TodayResponse) -> TodayCheckIn? {
        let day = response.day.date
        guard (today?.date ?? response.today) == day else {
            return nil
        }
        // An answer a notification's action gave for an earlier day is not this day's.
        if let pending, pending.forDate.map({ $0 == day }) ?? true {
            return .unsent(given: pending.queuedAt)
        }
        if let answer = today?.answer {
            return .answered(
                given: answer.answeredAt, changeableUntil: changeable == nil ? nil : answer.editableUntil)
        }
        if let chat = today?.answeredOnChat {
            return .answered(given: chat.answeredAt, changeableUntil: nil)
        }
        return canAnswer ? .waiting : nil
    }
}
