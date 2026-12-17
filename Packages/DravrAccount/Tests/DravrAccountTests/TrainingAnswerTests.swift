// ABOUTME: What the onboarding status says of a person's training and of who writes their plan.
// ABOUTME: An answer the server does not hold never takes training away, and never opens the screens that write a plan.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Testing

@testable import DravrAccount

@Suite("Whether a person trains, and owns their plan")
struct TrainingAnswerTests {
    /// The captured onboarding status with `members` set over it, as the server serves them.
    private static func status(_ members: [String: Any]) throws -> OnboardingStatus {
        let captured = try JSONSerialization.jsonObject(with: try Fixture.onboardingStatus.data())
        var body = try #require(captured as? [String: Any])
        for key in ["trains", "self_coached"] {
            body[key] = members[key]
        }
        return try JSONDecoder().decode(OnboardingStatus.self, from: try JSONSerialization.data(withJSONObject: body))
    }

    @Test("a coach who does not train is shown no training of their own")
    func doesNotTrain() throws {
        let status = try Self.status(["trains": false, "self_coached": true])
        #expect(status.trains == false)
        #expect(!status.servesTraining)
    }

    @Test("a coach who trains is shown their training")
    func trains() throws {
        let status = try Self.status(["trains": true, "self_coached": true])
        #expect(status.trains == true)
        #expect(status.servesTraining)
        #expect(status.ownsPlan)
    }

    @Test("a person another coach trains does not own their plan")
    func coachedBySomeoneElse() throws {
        let status = try Self.status(["trains": true, "self_coached": false])
        #expect(status.servesTraining)
        #expect(!status.ownsPlan)
    }

    @Test("an answer the server does not hold takes no training away and opens no plan")
    func unknown() throws {
        let status = try Self.status(["trains": NSNull(), "self_coached": NSNull()])
        #expect(status.trains == nil)
        #expect(status.selfCoached == nil)
        #expect(status.servesTraining)
        #expect(!status.owesHealthCheck)
        #expect(!status.ownsPlan)
    }

    @Test("a server that serves neither field reads as one that holds no answer")
    func absent() throws {
        let status = try Self.status([:])
        #expect(status.servesTraining)
        #expect(!status.owesHealthCheck)
        #expect(!status.ownsPlan)
    }
}
