// ABOUTME: The scripted coach's own training: whether they train, the setting that says so, and the health check it owes.
// ABOUTME: As the server does, turning training on leaves a health check never completed to answer, and off forgets nothing.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Synchronization

extension ScriptedCoach {
    /// The coach's training answer and health check, as the server's onboarding steps hold them.
    struct Training: Sendable {
        /// `false` for a coach who joined by an invitation, whom nobody asked.
        var trains = true
        var completedHealthCheck = true
    }

    /// A coach who joined by an invitation: recorded as not training, the health check never asked.
    static let invited = Training(trains: false, completedHealthCheck: false)

    /// The two of the server's seven health questions the script asks, by id.
    static let healthQuestions = [
        (id: "heart_condition", text: "Has a doctor ever said that you have a heart condition?"),
        (id: "medication", text: "Are you taking prescribed medication for a chronic condition?"),
    ]

    /// The routes of the coach's own training.
    func training(_ request: ServedRequest) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("GET", "/api/me/onboarding-status"):
            return .json(200, Recorded.encode(onboardingStatus()))
        case ("PUT", "/api/me/trains"):
            guard let trains = request.json["trains"] as? Bool else {
                return nil
            }
            state.withLock { $0.training.trains = trains }
            return .json(200, Recorded.encode(["trains": trains]))
        case ("GET", "/api/me/parq"):
            let questions = Self.healthQuestions.map { ["id": $0.id, "text": $0.text] }
            return .json(200, Recorded.encode(["questions": questions]))
        case ("POST", "/api/me/parq"):
            let answers = request.json["answers"] as? [[String: Any]] ?? []
            return .json(200, Recorded.encode(["flags_raised": answers.filter { $0["yes"] as? Bool == true }.count]))
        case ("PUT", "/api/me/onboarding/steps/parq"):
            state.withLock { $0.training.completedHealthCheck = request.json["status"] as? String == "complete" }
            return .noContent
        default:
            return nil
        }
    }

    /// The recorded onboarding status with this coach's role, training and health check over it.
    private func onboardingStatus() -> [String: Any] {
        let training = state.withLock { $0.training }
        var steps = [["step_id": "profile_type", "status": "complete"]]
        if training.completedHealthCheck {
            steps.append(["step_id": "parq", "status": "complete"])
        } else if !training.trains {
            steps.append(["step_id": "parq", "status": "not_applicable"])
        }
        // The server reads « I do not train » from the athlete's steps it waived.
        if !training.trains {
            steps.append(["step_id": "about_you", "status": "not_applicable"])
        }
        var status = Recorded.object("onboarding-status")
        status["steps"] = steps
        status["coaches_others"] = true
        status["trains"] = training.trains
        status["self_coached"] = true
        return status
    }
}
