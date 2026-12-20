// ABOUTME: The scripted athlete's thread once the check-in posted its card: the recorded rows and the card row after them.
// ABOUTME: The row is written field for field as the server's message serialiser writes a check-in card (`check_in`).
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

extension ScriptedAthlete {
    /// The words the server's catalogue gives each canonical answer in English.
    private static let answerWords = [
        "plan_ok": "The plan works for me", "fatigue": "Tired: ease off a little", "pain_or_ill": "Pain or ill",
    ]

    /// The personal thread's recorded rows with the card of the answer given so far at their end;
    /// `nil` before an answer, when the recorded rows alone are the thread.
    func threadWithCheckInCard() -> ServedResponse? {
        guard let stored = checkIn.storedAnswer else {
            return nil
        }
        var page = Recorded.object("conversation-messages-after-send")
        var messages = page["messages"] as? [[String: Any]] ?? []
        // Whether the coach was told is read off the stored answer, as the server's thread read does.
        var card: [String: Any] = [
            "answer_id": stored["id"] ?? "", "date": stored["date"] ?? "", "answer": stored["answer"] ?? "",
            "editable_until": stored["editable_until"] ?? "", "coach_alerted": stored["coach_alerted"] ?? false,
        ]
        card["detail"] = stored["detail"]
        messages.append([
            "id": "check-in-card", "role": "user", "content": Self.cardWords(stored), "token_count": NSNull(),
            "channel_type": "mobile", "scene_blocks": NSNull(), "created_at": stored["answered_at"] ?? "",
            "finish_reason": NSNull(), "check_in": card,
        ])
        page["messages"] = messages
        return .json(200, Recorded.encode(page))
    }

    private static func cardWords(_ stored: [String: Any]) -> String {
        let answer = stored["answer"] as? String ?? ""
        guard answer == "detailed", let detail = stored["detail"] as? [String: Any] else {
            return answerWords[answer] ?? answer
        }
        return "Legs: \(detail["legs"] ?? "") · Energy: \(detail["energy"] ?? "") · Pain: \(detail["pain"] ?? "")"
    }
}
