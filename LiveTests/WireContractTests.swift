// ABOUTME: The wire contract: every route the scripted servers answer, asked of the live stack, compared by shape.
// ABOUTME: A key or a kind the scripted bodies and the real server disagree on fails here, before any screen is read.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

/// The UI tests run on scripted bodies (`UITests/ScriptedPierre.swift`, `UITests/ScriptedAccount.swift`)
/// that claim to keep the shapes of the server's own. This class holds them to that claim: for each
/// route they answer, it asks the scripted router in-process and the live stack over HTTP, and
/// compares the two bodies with ``JSONShape``. The React Native app's turn-wire-contract suite
/// guarded one turn body; this guards every body the native UI tests are scripted on.
/// On the main actor, where XCTest records failures and attachments; the requests themselves run
/// off it.
@MainActor
final class WireContractTests: XCTestCase {
    /// The base URL the app under test was built against, which is the live stack's.
    private var baseURL: URL {
        get throws {
            let address = try ScriptedAddress(bundle: Bundle(for: Self.self))
            guard let url = URL(string: address.baseURL) else {
                throw LiveSuiteError.request("\(address.baseURL) is not a URL")
            }
            return url
        }
    }

    /// The token answer, the session read and the authorization redirect of a real sign-in.
    func testSignInAnswersKeepTheirShape() async throws {
        let base = try baseURL
        let live = try await LiveSession.signIn(try LiveAccount.of(.athlete), at: base)
        let account = ScriptedAccount(plan: .week, issuer: base.absoluteString)
        let pierre = ScriptedPierre(rows: [], turns: [], issuer: base.absoluteString)

        for router in [account.answer, pierre.answer] as [ScriptedServer.Router] {
            try await assertSameShape(router, .init("POST", "/oauth/token"), live.tokenAnswer)
            try await assertSameShape(
                router, .init("GET", "/api/auth/session"), try await live.get("/api/auth/session"))
        }
        let scripted = await account.answer(.init("GET", "/oauth2/authorize", query: ["state": "s"]))
        guard case .redirect(let location) = scripted else {
            return XCTFail("The scripted authorize answer is not a redirect: \(scripted)")
        }
        XCTAssertEqual(
            Self.queryNames(location), Set(live.callback.queryItems?.map(\.name) ?? []),
            "The scripted callback and the server's carry different parameters.")
        XCTAssertEqual(
            live.callback.string?.hasPrefix(LiveSession.redirectURI), true,
            "The server does not call the app back on \(LiveSession.redirectURI).")
    }

    /// The plan and the calendar of an athlete with a season, and the plan of one with none.
    func testPlanReadsKeepTheirShape() async throws {
        let base = try baseURL
        let athlete = try await LiveSession.signIn(try LiveAccount.of(.athlete), at: base)
        let withWeek = ScriptedAccount(plan: .week, issuer: base.absoluteString)
        let plan = try await athlete.get("/api/me/training-plan")
        let planBody = try XCTUnwrap(plan.json as? [String: Any], "The plan read is not a JSON object.")
        XCTAssertFalse(
            planBody["plan"] is NSNull, "The seeded athlete has no plan, so the plan's shape cannot be compared.")
        try await assertSameShape(withWeek.answer, .init("GET", "/api/me/training-plan"), plan)
        let today = try XCTUnwrap(planBody["today"] as? String, "The plan read carries no today.")
        let calendar = try await athlete.get("/api/me/calendar", query: ["from": today, "to": today])
        try await assertSameShape(withWeek.answer, .init("GET", "/api/me/calendar"), calendar)

        let planless = try await LiveSession.signIn(try LiveAccount.of(.rooms), at: base)
        let none = try await planless.get("/api/me/training-plan")
        XCTAssertTrue(
            (none.json as? [String: Any])?["plan"] is NSNull,
            "The account read for the planless shape has a plan; pick one with none.")
        try await assertSameShape(
            ScriptedAccount(plan: .none, issuer: base.absoluteString).answer, .init("GET", "/api/me/training-plan"),
            none)
    }

    /// The personal thread: opened, listed, read, marked read and stopped, a turn sent to it, the
    /// rows it left, and a command that opens a new topic, with the rows that wrote.
    func testThreadRoutesKeepTheirShape() async throws {
        let base = try baseURL
        let live = try await LiveSession.signIn(try LiveAccount.of(.coached), at: base)
        let account = ScriptedAccount(plan: .none, issuer: base.absoluteString)
        let pierre = ScriptedPierre(
            rows: ScriptedPierre.history(pairs: 1), turns: [Self.scriptedTurn, .topic], issuer: base.absoluteString)
        let scriptedThread = "/api/chat/conversations/\(ScriptedPierre.conversationID)"

        let opened = try await live.post("/api/chat/personal/topics", json: [:])
        try await assertSameShape(account.answer, .init("POST", "/api/chat/personal/topics"), opened)
        let conversation = try XCTUnwrap(
            (opened.json as? [String: Any])?["conversation"] as? [String: Any], "Opening a topic answered no thread.")
        let id = try XCTUnwrap(conversation["id"] as? String, "The opened thread has no id.")
        let thread = "/api/chat/conversations/\(id)"

        try await assertSameShape(
            pierre.answer, .init("GET", "/api/chat/conversations"), try await live.get("/api/chat/conversations"))
        try await assertSameShape(
            pierre.answer, .init("GET", "/api/chat/personal"), try await live.get("/api/chat/personal"))
        try await assertSameShape(
            pierre.answer, .init("GET", scriptedThread + "/messages"), try await live.get(thread + "/messages"))
        try await assertSameShape(
            pierre.answer, .init("POST", scriptedThread + "/read"), try await live.post(thread + "/read"))
        try await assertSameShape(
            pierre.answer, .init("POST", scriptedThread + "/stop"), try await live.post(thread + "/stop"))

        let turn = try await live.post(
            thread + "/messages", json: ["content": "How did my week go?"],
            accept: "text/event-stream, application/json")
        let scripted = await pierre.answer(
            .init("POST", scriptedThread + "/messages", body: Data(#"{"content":"How did my week go?"}"#.utf8)))
        assertSameFrames(scripted, turn)
        // The rows the turn left, read back: the question and the reply the server filed for it.
        try await assertSameShape(
            pierre.answer, .init("GET", scriptedThread + "/messages"), try await live.get(thread + "/messages"))
        // A command turn, which no model answers in any mode: `/reset` in the personal thread opens
        // a new topic, as the scripted `.topic` turn does, and the rows it wrote.
        let reset = try await live.post(
            thread + "/messages", json: ["content": "/reset"], accept: "text/event-stream, application/json")
        assertSameFrames(
            await pierre.answer(.init("POST", scriptedThread + "/messages", body: Data(#"{"content":"/reset"}"#.utf8))),
            reset)
        try await assertSameShape(
            pierre.answer, .init("GET", scriptedThread + "/messages"), try await live.get(thread + "/messages"))
        try await assertSameShape(
            pierre.answer, .init("POST", "/api/auth/logout"), try await live.post("/api/auth/logout"))
    }

    /// A refusal: the scripted 503 a turn is refused with (`.refused`), against the envelope the
    /// server refuses a turn with, here a thread the caller cannot reach. The statuses differ by
    /// design; the body is the API's error envelope in both, which the app reads a retry from.
    func testARefusedTurnKeepsTheAPIErrorEnvelope() async throws {
        let base = try baseURL
        let live = try await LiveSession.signIn(try LiveAccount.of(.coached), at: base)
        let pierre = ScriptedPierre(rows: [], turns: [.refused], issuer: base.absoluteString)
        let route = "POST /api/chat/conversations/{id}/messages"
        let refused = try await live.post(
            "/api/chat/conversations/\(UUID().uuidString.lowercased())/messages", json: ["content": "Hello"],
            accept: "text/event-stream, application/json")
        XCTAssertGreaterThanOrEqual(refused.status, 400, "\(route) to an unknown thread was not refused.")
        let liveBody = try XCTUnwrap(refused.json, "\(route): the refusal is not JSON (HTTP \(refused.status))")
        let scripted = await pierre.answer(
            .init(
                "POST", "/api/chat/conversations/\(ScriptedPierre.conversationID)/messages",
                body: Data(#"{"content":"Hello"}"#.utf8)))
        guard case .json(_, let body) = scripted else {
            return XCTFail("The scripted refusal is not a JSON body: \(scripted)")
        }
        report(
            JSONShape.compare(scripted: try JSONSerialization.jsonObject(with: body), live: liveBody),
            for: "\(route), refused")
    }

    // MARK: - Comparing

    /// The turn the script answers with the same outcome the live stack's chain gives: a reply
    /// when a model answers, the failure frame when none does.
    private static var scriptedTurn: TurnScript {
        LiveAccount.stackRunsAModel
            ? .reply("Your week was steady.", hold: nil, slices: 2, pace: .zero) : .unavailable
    }

    /// Asks `router` for `request` and fails on every difference of status or shape with `live`.
    private func assertSameShape(
        _ router: ScriptedServer.Router, _ request: ServedRequest, _ live: LiveAnswer,
        file: StaticString = #filePath, line: UInt = #line
    ) async throws {
        let route = "\(request.method) \(request.path)"
        switch await router(request) {
        case .json(let status, let body):
            XCTAssertEqual(
                status, live.status, "\(route): the script answers \(status), the server \(live.status)", file: file,
                line: line)
            let scripted = try JSONSerialization.jsonObject(with: body)
            guard let liveBody = live.json else {
                return XCTFail("\(route): the server answered no JSON (HTTP \(live.status))", file: file, line: line)
            }
            report(JSONShape.compare(scripted: scripted, live: liveBody), for: route, file: file, line: line)
        case .noContent:
            XCTAssertEqual(
                live.status, 204, "\(route): the script answers 204, the server \(live.status)", file: file, line: line)
        case let other:
            XCTFail("\(route): the script answers \(other), not a JSON body to compare", file: file, line: line)
        }
    }

    /// Fails on the drift of `found`, and records what it could not verify on the run's log and
    /// as an attachment, so a key no live body carried stays visible.
    private func report(_ found: ShapeReport, for route: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(
            found.drift, [], "\(route) drifted from the server:\n" + found.drift.joined(separator: "\n"), file: file,
            line: line)
        guard !found.unverified.isEmpty else {
            return
        }
        let note =
            "\(route): not compared, carried by one side only: "
            + found.unverified.joined(separator: ", ")
        let attachment = XCTAttachment(string: note)
        attachment.name = route
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Compares the frames of a scripted event stream with the live one, event by event name:
    /// every event the server sends is one the script sends, and each name's data has its shape.
    private func assertSameFrames(_ scripted: ServedResponse, _ live: LiveAnswer) {
        guard case .eventStream(let steps) = scripted else {
            return XCTFail("The scripted turn is not an event stream: \(scripted)")
        }
        XCTAssertEqual(
            live.status, 200,
            "The server answered the turn with HTTP \(live.status): \(String(bytes: live.body, encoding: .utf8) ?? "")")
        XCTAssertTrue(
            live.contentType.hasPrefix("text/event-stream"),
            "The server's turn is not an event stream: \(live.contentType)")
        let scriptedFrames = Self.group(
            steps.compactMap { step -> (String, String)? in
                if case .frame(let event, let data) = step { (event, data) } else { nil }
            })
        let liveFrames = Self.group(Self.frames(of: String(bytes: live.body, encoding: .utf8) ?? ""))
        report(
            ShapeReport(
                drift: Set(liveFrames.keys).subtracting(scriptedFrames.keys).sorted().map {
                    "event \($0): the server sends it, the script never does"
                },
                unverified: Set(scriptedFrames.keys).subtracting(liveFrames.keys).sorted().map { "event \($0)" }),
            for: "the turn's events")
        for (event, scriptedData) in scriptedFrames {
            guard let liveData = liveFrames[event] else {
                continue
            }
            report(JSONShape.compare(scripted: scriptedData, live: liveData, at: event), for: "the \(event) frame")
        }
    }

    /// The `(event, data)` pairs of an event stream body.
    private static func frames(of body: String) -> [(String, String)] {
        body.replacing("\r\n", with: "\n").components(separatedBy: "\n\n").compactMap { block in
            var event = "message"
            var data: [String] = []
            for line in block.split(separator: "\n", omittingEmptySubsequences: true) {
                if line.hasPrefix("event:") {
                    event = line.dropFirst("event:".count).trimmingCharacters(in: .whitespaces)
                } else if line.hasPrefix("data:") {
                    data.append(line.dropFirst("data:".count).trimmingCharacters(in: .whitespaces))
                }
            }
            return data.isEmpty ? nil : (event, data.joined(separator: "\n"))
        }
    }

    /// Each event name with the parsed data of every frame it names.
    private static func group(_ frames: [(String, String)]) -> [String: [Any]] {
        frames.reduce(into: [:]) { grouped, frame in
            if let value = try? JSONSerialization.jsonObject(with: Data(frame.1.utf8)) {
                grouped[frame.0, default: []].append(value)
            }
        }
    }

    private static func queryNames(_ url: String) -> Set<String> {
        Set(URLComponents(string: url)?.queryItems?.map(\.name) ?? [])
    }
}

extension ServedRequest {
    /// A request as the scripted routers read it.
    init(_ method: String, _ path: String, query: [String: String] = [:], body: Data = Data()) {
        self.init(method: method, path: path, query: query, body: body)
    }
}
