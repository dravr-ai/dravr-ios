// ABOUTME: The scripted coach's draft of Léa's plan: the subject-plan read of her work thread, its publish and its revert.
// ABOUTME: Proposes her Thursday and Friday; a publish, or a revert of a date, changes what the next read answers.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Synchronization

extension ScriptedCoach {
    /// How a publish of Léa's draft answers.
    enum PublishAnswer: Sendable {
        /// 200: the draft is her plan, and her calendar is not written (she connects none).
        case lands
        /// 503: the publish fails and nothing is written.
        case unavailable
    }

    /// Where Léa's draft stands.
    struct DraftStage: Equatable, Sendable {
        /// Whether a draft is open: a publish consumes it.
        var isOpen = true
        /// The dates the draft still changes: a revert puts one back to her live plan.
        var proposed = [ScriptedCoach.proposedDate, ScriptedCoach.addedDate]
    }

    /// The session the agent's draft puts on Léa's Thursday, and what her plan holds there.
    static let draftedSession = "Threshold 3 × 8 min"
    static let plannedSession = "Easy run, 40 min"
    /// The date the draft rewrites: the recorded week's Thursday.
    static let proposedDate = "2026-11-26"
    /// The date the draft adds a session on, which the live plan leaves free.
    static let addedDate = "2026-11-27"
    static let addedSession = "Easy run, 30 min"

    /// The subject-plan routes of the coach's threads about an athlete.
    func draft(_ request: ServedRequest) -> ServedResponse? {
        let prefix = "/api/chat/conversations/"
        guard request.path.hasPrefix(prefix), request.path.contains("/subject-plan") else {
            return nil
        }
        let parts = request.path.dropFirst(prefix.count).split(separator: "/").map(String.init)
        let thread = parts.first ?? ""
        guard thread == Self.leaWorkThreadID else {
            let closed = DraftStage(isOpen: false, proposed: [])
            return .json(200, Recorded.encode(Self.subjectPlan(athlete: Self.tomID, name: "Tom", stage: closed)))
        }
        let base = "\(prefix)\(thread)/subject-plan"
        switch (request.method, request.path) {
        case ("GET", base):
            return .json(200, Recorded.encode(Self.subjectPlan(stage: state.withLock(\.draftStage))))
        case ("POST", "\(base)/publish"):
            guard state.withLock(\.publishAnswer) == .lands else {
                return .json(
                    Self.publishUnavailable,
                    Recorded.encode([
                        "code": "ResourceUnavailable", "message": "unavailable", "request_id": "coach-draft",
                    ]))
            }
            state.withLock { $0.draftStage = DraftStage(isOpen: false, proposed: []) }
            return .json(200, Recorded.encode(Self.published))
        case ("POST", let path) where path.hasPrefix("\(base)/draft/dates/") && path.hasSuffix("/revert"):
            let date = parts.dropLast().last ?? ""
            let stage = state.withLock { state in
                state.draftStage.proposed.removeAll { $0 == date }
                return state.draftStage
            }
            return .json(200, Recorded.encode(Self.subjectPlan(stage: stage)))
        default:
            return nil
        }
    }

    /// `GET …/subject-plan` as the server answers it, around the recorded plan of the
    /// coach-plan-thread athlete: her live plan, and the draft over it while one is open, with
    /// Thursday rewritten and a session added on Friday while each is still proposed.
    static func subjectPlan(athlete: String = leaID, name: String = "Léa", stage: DraftStage) -> [String: Any] {
        let recorded = Recorded.object("planathlete.training-plan")
        let live = recorded["plan"] ?? NSNull()
        var body: [String: Any] = [
            "athlete": ["user_id": athlete, "display_name": name], "today": recorded["today"] ?? NSNull(),
            "live": live, "draft": NSNull(), "draft_state": NSNull(), "proposed_dates": [String](),
        ]
        guard stage.isOpen, var draft = live as? [String: Any], var weeks = draft["weeks"] as? [[String: Any]],
            var days = weeks.first?["days"] as? [[String: Any]],
            let thursday = days.firstIndex(where: { $0["date"] as? String == proposedDate })
        else {
            return body
        }
        if stage.proposed.contains(proposedDate) {
            days[thursday]["workout"] = draftedSession
            days[thursday]["intensity"] = "3x8min @ threshold"
        }
        if stage.proposed.contains(addedDate) {
            days.insert(
                [
                    "date": addedDate, "sport": "run", "workout": addedSession, "duration_min": 30,
                    "intensity": "Z1", "rest": false, "family_sport": "run", "position": 0, "added": true,
                ], at: thursday + 1)
        }
        weeks[0]["days"] = days
        draft["weeks"] = weeks
        body["draft"] = draft
        body["proposed_dates"] = stage.proposed
        body["draft_state"] = [
            "draft_id": "coach-draft-lea", "updated_at": "2026-11-26T08:42:00Z", "conflicts": [Any](),
            "season_relaid": false,
        ]
        return body
    }

    /// `POST …/subject-plan/publish` answered 200, for an athlete who connects no calendar.
    static var published: [String: Any] {
        [
            "plan_id": "coach-plan-lea-2", "superseded_plan_id": NSNull(), "athlete_notified": true,
            "posted_in_room": true,
            "calendar_push": [
                "status": "not_pushed", "reason": "no_calendar",
                "message": "The athlete has no calendar Dravr can write to",
            ],
        ]
    }

    private static let publishUnavailable = 503
}
