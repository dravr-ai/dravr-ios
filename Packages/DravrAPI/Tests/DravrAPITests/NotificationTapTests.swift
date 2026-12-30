// ABOUTME: Tests reading a delivered push: the `dravr` fields a v1 payload carries, and where each tap leads.
// ABOUTME: Payloads are shaped as dravr-commere `push.rs` and the platform's check-in and digest triggers write them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@Suite("A tapped push")
struct NotificationTapTests {
    /// The check-in push as the platform sends it: the route to the athlete's coach conversation.
    private static var checkIn: [AnyHashable: Any] {
        [
            "aps": ["alert": ["title": "Dravr", "body": "How do you feel today?"], "category": "check_in"],
            "dravr": [
                "v": "1", "notification_id": "n-1", "event": "check_in", "screen": "coach", "action": "chat",
                "id": "conv-1", "check_in_date": "2026-11-29",
            ],
        ]
    }

    /// A one-proposal digest push for the coach.
    private static var digest: [AnyHashable: Any] {
        [
            "aps": ["alert": ["title": "Dravr", "body": "One decision waits"], "category": "coach_decision"],
            "dravr": [
                "v": "1", "notification_id": "n-2", "event": "coach_digest", "screen": "coach", "action": "chat",
                "id": "conv-2", "athlete_user_id": "athlete-9", "proposal": "draft-7:1765000000000",
            ],
        ]
    }

    @Test("a v1 check-in push reads its event, route and day")
    func checkInFields() throws {
        let routing = try #require(PushRouting(userInfo: Self.checkIn))

        #expect(routing.notificationID == "n-1")
        #expect(routing.event == "check_in")
        #expect(routing.screen == "coach")
        #expect(routing.action == "chat")
        #expect(routing.id == "conv-1")
        #expect(routing.checkInDate == "2026-11-29")
        #expect(routing.athleteUserID == nil)
        #expect(routing.proposal == nil)
    }

    @Test("a one-proposal digest reads the athlete and the proposal version")
    func digestFields() throws {
        let routing = try #require(PushRouting(userInfo: Self.digest))

        #expect(routing.athleteUserID == "athlete-9")
        #expect(routing.proposal == "draft-7:1765000000000")
        #expect(routing.checkInDate == nil)
    }

    @Test(
        "a payload that is not a v1 Dravr push routes nothing",
        arguments: [
            ["v": "2", "notification_id": "n", "event": "check_in"],
            ["notification_id": "n", "event": "check_in"],
            ["v": "1", "event": "check_in"],
            ["v": "1", "notification_id": "", "event": "check_in"],
            ["v": "1", "notification_id": "n"],
        ])
    func refused(fields: [String: String]) {
        #expect(PushRouting(fields: fields) == nil)
    }

    @Test("a payload with no dravr object, or a non-string value, is read as far as it is strings")
    func foreign() {
        #expect(PushRouting(userInfo: ["aps": ["alert": "hi"]]) == nil)
        let numeric: [AnyHashable: Any] = ["dravr": ["v": 1, "notification_id": "n", "event": "e"]]
        #expect(PushRouting(userInfo: numeric) == nil)
    }

    @Test("the check-in opens the check-in, by category or by event")
    func checkInDestination() {
        let routing = PushRouting(userInfo: Self.checkIn)
        #expect(NotificationTap(category: "check_in", choice: .open, routing: routing).destination == .checkIn)
        #expect(NotificationTap(category: "", choice: .open, routing: routing).destination == .checkIn)
    }

    @Test("a coach decision or digest opens the coach's Aujourd'hui")
    func coachDestination() {
        let routing = PushRouting(userInfo: Self.digest)
        #expect(NotificationTap(category: "coach_decision", choice: .open, routing: routing).destination == .coachToday)
        #expect(NotificationTap(category: "", choice: .open, routing: routing).destination == .coachToday)
    }

    @Test("a plan the coach published opens the person's own plan, whatever screen the web opens")
    func publishedPlanDestination() {
        let routing = PushRouting(fields: [
            "v": "1", "notification_id": "n-5", "event": "coach_plan_published", "screen": "activities",
        ])
        #expect(NotificationTap(category: "", choice: .open, routing: routing).destination == .ownPlan)
    }

    @Test("a push about an athlete opens them, and one that also names a conversation opens that")
    func athleteDestination() {
        var fields = [
            "v": "1", "notification_id": "n-6", "event": "own_plan_changed_coach", "athlete_user_id": "athlete-9",
        ]
        #expect(
            NotificationTap(category: "", choice: .open, routing: PushRouting(fields: fields)).destination
                == .athlete(userID: "athlete-9"))
        fields["athlete_user_id"] = ""
        #expect(
            NotificationTap(category: "", choice: .open, routing: PushRouting(fields: fields)).destination == .home)
        fields["athlete_user_id"] = "athlete-9"
        fields["action"] = "chat"
        fields["id"] = "conv-9"
        #expect(
            NotificationTap(category: "", choice: .open, routing: PushRouting(fields: fields)).destination
                == .thread(conversationID: "conv-9"))
    }

    @Test("any other push with a chat route opens its conversation, and one without opens the app")
    func otherDestinations() {
        let message = PushRouting(fields: [
            "v": "1", "notification_id": "n-3", "event": "coach_message", "screen": "coach", "action": "chat",
            "id": "conv-3",
        ])
        #expect(
            NotificationTap(category: "", choice: .open, routing: message).destination
                == .thread(conversationID: "conv-3"))
        let bare = PushRouting(fields: ["v": "1", "notification_id": "n-4", "event": "plan_ready"])
        #expect(NotificationTap(category: "", choice: .open, routing: bare).destination == .home)
        #expect(NotificationTap(category: "", choice: .open, routing: nil).destination == .home)
    }

    @Test("a button reads its identifier; opening and dismissing are not buttons")
    func button() {
        #expect(NotificationTap(category: "c", choice: .button("keep"), routing: nil).button == "keep")
        #expect(NotificationTap(category: "c", choice: .open, routing: nil).button == nil)
        #expect(NotificationTap(category: "c", choice: .dismiss, routing: nil).button == nil)
    }
}
