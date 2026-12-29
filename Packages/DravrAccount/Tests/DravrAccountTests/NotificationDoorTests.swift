// ABOUTME: Tests where Dravr reaches the person: the choices offered, the body written and the door shown after it.
// ABOUTME: Answers are written as dravr-platform `routes/messaging/notification_doors.rs` serializes them.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

@Suite("Notification door")
@MainActor
struct NotificationDoorTests {
    private static let get = "GET /api/notifications/door"
    private static let put = "PUT /api/notifications/door"

    /// The answer for a person two chat apps reach, or none.
    private static func answer(_ door: String, chosen: String?, linked: Bool = true) -> StubResponse {
        let chosen = chosen.map { "\"\($0)\"" } ?? "null"
        let choices = linked ? #"["app","chat","both"]"# : #"["app"]"#
        let channel = linked ? #""messenger""# : "null"
        let body = """
            {"room":"personal","door":"\(door)","chosen":\(chosen),"choices":\(choices),\
            "chat_channel":\(channel),"chat_reachable":\(linked),"app_quiet_until":null,\
            "reach":{"push":\(door != "chat"),"chat":\(door != "app")}}
            """
        return StubResponse(status: 200, body: Data(body.utf8))
    }

    @Test("a person who never chose reads the door in force and every choice")
    func readsDefault() async throws {
        let harness = try AccountHarness(routes: [Self.get: Self.answer("both", chosen: nil)])
        let model = NotificationDoorModel(session: harness.session)
        await model.load()
        let door = try #require(model.door.value)
        #expect(door.door == .both)
        #expect(door.choices == [.app, .chat, .both])
        #expect(door.offersChoice)
    }

    @Test("choosing the app writes only the door and shows the one the server put in force")
    func choosesApp() async throws {
        let harness = try AccountHarness(routes: [
            Self.get: Self.answer("both", chosen: nil), Self.put: Self.answer("app", chosen: "app"),
        ])
        let model = NotificationDoorModel(session: harness.session)
        await model.load()
        #expect(await model.choose(.app))
        let request = try #require(harness.server.requests.last)
        #expect(request.route == Self.put)
        #expect(try #require(request.jsonBody) as NSDictionary == ["door": "app"] as NSDictionary)
        #expect(model.door.value?.door == .app)
    }

    @Test("a refused write keeps the door in force and says why")
    func refusedWrite() async throws {
        let harness = try AccountHarness(routes: [Self.get: Self.answer("both", chosen: nil), Self.put: .status(500)])
        let model = NotificationDoorModel(session: harness.session)
        await model.load()
        #expect(await model.choose(.app) == false)
        #expect(model.door.value?.door == .both)
        #expect(model.saving.error?.apiError?.status == 500)
    }

    @Test("with no chat app linked there is nothing to choose, and no chat door is written")
    func noChatLinked() async throws {
        let harness = try AccountHarness(routes: [Self.get: Self.answer("app", chosen: nil, linked: false)])
        let model = NotificationDoorModel(session: harness.session)
        await model.load()
        #expect(model.door.value?.offersChoice == false)
        #expect(await model.choose(.chat) == false)
        #expect(harness.server.requests.allSatisfy { $0.method == "GET" })
    }

    @Test("only the chat door leaves this app out")
    func reachesApp() {
        #expect(NotificationDoor.app.reachesApp)
        #expect(NotificationDoor.both.reachesApp)
        #expect(!NotificationDoor.chat.reachesApp)
    }
}
