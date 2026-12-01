// ABOUTME: Splits replies into prose and cards, live and from history, and words a failed turn from its cause.
// ABOUTME: Blocks come from the captured streams; failures from the server's own codes and statuses.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrPlan
import Foundation
import Testing

@testable import DravrChat

@Suite("A reply lays out as prose and cards")
struct ReplyLayoutTests {
    @Test("chart markers leave the prose: the scenes they point at hang under it as cards")
    func stripsChartMarkers() {
        #expect(
            ReplyLayout.prose("Your week ⟦viz:0⟧ looks steady.\n⟦viz:12⟧", beside: []) == "Your week  looks steady.")
    }

    @Test("a streaming reply shows its streamed text, else the prose blocks of a provider that streams none")
    func streamingProse() {
        #expect(ReplyLayout.streamingProse(text: "Rest", blocks: [.prose(text: "ignored")]) == "Rest")
        #expect(
            ReplyLayout.streamingProse(
                text: "", blocks: [.prose(text: "One."), .actions(sampleActions), .prose(text: "Two.")])
                == "One.\n\nTwo.")
        #expect(ReplyLayout.streamingProse(text: "", blocks: []).isEmpty)
    }

    @Test("a streamed reply's cards are its blocks less prose, notices and what the thread does not draw")
    func streamedCards() async throws {
        let events = try await capturedEvents(.slashStatusStream)
        let blocks = events.compactMap { event -> ReplyBlock? in
            if case .block(let block) = event { block } else { nil }
        }
        let message = ChatMessage(id: "m", role: .assistant, content: "", createdAt: .now)
        let cards = ReplyLayout.cards(
            for: message, streamed: blocks + [.scene(blocks: [.unsupported(kind: "spiral")]), .unsupported(type: "x")])
        #expect(cards.count == 1)
        guard case .actions(let actions) = cards.first else {
            Issue.record("the status command's controls are not its card")
            return
        }
        #expect(actions.actions.map(\.value) == ["nx:0:about_me_more"])
    }

    @Test("a reply read from history shows the notice and the controls stored on its row")
    func storedCards() {
        let notice = EnvelopeNotice(heading: "Checked", lines: ["Tuesday: in range"])
        let message = ChatMessage(
            id: "m", role: .assistant, content: "Done.", createdAt: .now, actions: sampleActions,
            envelopeNotice: notice)
        #expect(ReplyLayout.cards(for: message, streamed: nil) == [.envelopeNotice(notice), .actions(sampleActions)])
        let bare = ChatMessage(id: "n", role: .assistant, content: "Done.", createdAt: .now)
        #expect(ReplyLayout.cards(for: bare, streamed: nil).isEmpty)
    }

    @Test("an empty control group or verdict list is no card")
    func emptyCards() {
        #expect(!ReplyLayout.isCard(.actions(MessageActions(title: nil, actions: []))))
        #expect(!ReplyLayout.isCard(.verdicts(chips: [])))
        #expect(ReplyLayout.isCard(.verdicts(chips: [VerdictChip(claim: "20 km", contradicted: true)])))
    }

    @Test("a quota notice says whether the burst allowance is in use and the whole share of the cap used")
    func quotaShare() throws {
        let body =
            #"{"kind":"quota_warning","level":"approaching","current":45,"limit":50,"resets_at":"2026-11-29T00:00:00Z"}"#
        let notice = try WireCoding.makeDecoder().decode(ReplyNotice.self, from: Data(body.utf8))
        guard case .quotaWarning(let quota) = notice else {
            Issue.record("the notice is not a quota warning")
            return
        }
        #expect(!quota.isBurst)
        #expect(quota.percentUsed == 90)
        let burst = QuotaWarning(level: "burst", current: 3, limit: 0, resetsAt: .now)
        #expect(burst.isBurst)
        #expect(burst.percentUsed == 100)
    }

    @Test("every kind of block is a card or not, as the thread draws it", arguments: CardVerdict.all)
    func cardVerdict(_ verdict: CardVerdict) {
        #expect(ReplyLayout.isCard(verdict.block) == verdict.isCard)
    }

    @Test("a scene is a card when it holds a chart, a table or a route, and a plan is always one")
    func sceneAndPlanVerdicts() throws {
        let chart = try Fixture.loadTrend.decode(RenderBlock.self)
        let table = try Fixture.sessionTable.decode(RenderBlock.self)
        let route = try Fixture.routeLoop.decode(RenderBlock.self)
        let plan = try planCard()
        #expect(ReplyLayout.isCard(.scene(blocks: [.unsupported(kind: "spiral"), chart])))
        #expect(ReplyLayout.isCard(.scene(blocks: [table])))
        #expect(ReplyLayout.isCard(.scene(blocks: [route])))
        #expect(!ReplyLayout.isCard(.scene(blocks: [.workoutPlan(plan)])))
        #expect(ReplyLayout.isCard(.workoutPlan(plan: plan, subject: nil, draft: nil)))
    }

    @Test("a streamed reply keeps its scene and its plan, in the server's order, under the prose")
    func streamedSceneCards() async throws {
        let blocks = try await capturedEvents(.sceneStream).compactMap { event -> ReplyBlock? in
            if case .block(let block) = event { block } else { nil }
        }
        let message = ChatMessage(id: "m", role: .assistant, content: "", createdAt: .now)
        let cards = ReplyLayout.cards(for: message, streamed: blocks)
        #expect(cards.count == 2)
        guard case .scene(let scenes) = cards.first, case .workoutPlan(let plan, _, _) = cards.last else {
            Issue.record("the stream's scene and plan are not its two cards")
            return
        }
        #expect(scenes.count == 2)
        #expect(plan.goalRace.name == "Parkrun PB")
    }

    @Test("a reply read from history draws the charts and the plan its row stores, before its notice")
    func historyCards() throws {
        let row = try Fixture.sceneMessage.decode(ChatMessage.self)
        let notice = EnvelopeNotice(heading: "Checked", lines: ["Tuesday: in range"])
        let withNotice = ChatMessage(
            id: row.id, role: row.role, content: row.content, createdAt: row.createdAt, sceneBlocks: row.sceneBlocks,
            envelopeNotice: notice)
        let cards = ReplyLayout.cards(for: withNotice, streamed: nil)
        #expect(cards.count == 3)
        guard case .scene(let scenes) = cards[0], case .workoutPlan(let plan, let subject, let draft) = cards[1] else {
            Issue.record("the stored charts and plan are not the first two cards")
            return
        }
        #expect(scenes.filter(\.isDrawn).count == 2)
        #expect(plan.weeks.count == 2)
        #expect(subject == nil)
        #expect(draft == nil)
        #expect(cards[2] == .envelopeNotice(notice))
    }

    @Test("a row whose scene blocks hold no chart or table and no plan has no card")
    func noVisuals() {
        let row = ChatMessage(
            id: "m", role: .assistant, content: "Done.", createdAt: .now,
            sceneBlocks: #"[{"kind":"route","source_tool":"x"}]"#)
        #expect(ReplyLayout.cards(for: row, streamed: nil).isEmpty)
    }

    private func planCard() throws -> PlanCard {
        guard case .workoutPlan(let plan, _, _) = try Fixture.planCardBlock.decode(ReplyBlock.self) else {
            throw Fixture.Missing(name: Fixture.planCardBlock.rawValue)
        }
        return plan
    }

    private var sampleActions: MessageActions {
        MessageActions(
            title: "Next", actions: [MessageAction(label: "More", actionType: MessageAction.postback, value: "more")])
    }
}

@Suite("A failed turn is worded from its cause")
struct TurnFailureWordingTests {
    private func server(_ code: ServerErrorCode, status: Int = 400, details: JSONValue? = nil) -> APIError {
        .server(
            ServerError(
                status: status, code: code, message: "", reason: nil, details: details, requestID: nil, timestamp: nil,
                retryAfter: nil))
    }

    @Test("a request that never reached the server says why: offline, timed out, or not sent")
    func transport() {
        #expect(TurnFailureWording(.refused(.transport(.offline))) == .offline)
        #expect(TurnFailureWording(.refused(.transport(.timedOut))) == .timeout)
        #expect(TurnFailureWording(.refused(.transport(.invalidResponse))) == .notSent)
    }

    @Test("a refusal is worded from its code, and a quota from the limit it names")
    func refusals() {
        #expect(TurnFailureWording(.refused(server(.rateLimitExceeded, status: 429))) == .rateLimited)
        #expect(TurnFailureWording(.refused(server(.unavailableOverTransport, status: 403))) == .notInApp)
        #expect(TurnFailureWording(.refused(server(.resourceUnavailable, status: 503))) == .unavailable)
        for (limitType, cap) in [
            ("daily_messages", QuotaLimit.dailyMessages), ("daily_tokens", .dailyTokens),
            ("weekly_messages", .weeklyMessages), ("monthly_cost", .other),
        ] {
            let details: JSONValue = .object([
                "limit_type": .string(limitType), "current": .number(50), "limit": .number(50),
            ])
            #expect(
                TurnFailureWording(.refused(server(.quotaExceeded, details: details)))
                    == .quota(cap, current: 50, limit: 50))
        }
        #expect(TurnFailureWording(.refused(server(.quotaExceeded))) == .notSent)
        #expect(TurnFailureWording(.failed(TurnFailure(code: .quotaExceeded))) == .replyFailed)
        #expect(TurnFailureWording(.refused(server(.invalidInput))) == .notSent)
        #expect(
            TurnFailureWording(.refused(.unexpectedStatus(status: 503, requestID: nil, retryAfter: nil)))
                == .unavailable)
        #expect(
            TurnFailureWording(.refused(.unexpectedStatus(status: 502, requestID: nil, retryAfter: nil))) == .notSent)
    }

    @Test("a turn that failed on its frame is worded from the frame's code, else as a failed reply")
    func failedFrames() async throws {
        let events = try await capturedEvents(.sendFailedStream)
        guard case .failed(let failure) = events.first else {
            Issue.record("the capture does not end on a failed frame")
            return
        }
        #expect(TurnFailureWording(.failed(failure)) == .unavailable)
        #expect(TurnFailureWording(.failed(TurnFailure())) == .replyFailed)
    }

    @Test("a broken stream may still land its reply; one that ended unreadable failed")
    func streams() {
        #expect(TurnFailureWording(.stream(.connectionLost)) == .interrupted)
        #expect(TurnFailureWording(.stream(.cancelled)) == .interrupted)
        #expect(TurnFailureWording(.stream(.endedWithoutReply)) == .replyFailed)
        #expect(TurnFailureWording(.stream(.unreadableReply)) == .replyFailed)
    }
}

/// One block and whether the thread draws it as a card: every case of `ReplyBlock`, so a case
/// whose verdict flips (a chart image no longer drawn) fails here.
struct CardVerdict: Sendable, CustomTestStringConvertible {
    let name: String
    let block: ReplyBlock
    let isCard: Bool

    var testDescription: String {
        "\(name) → \(isCard ? "card" : "no card")"
    }

    static let all: [Self] = [
        Self(name: "prose", block: .prose(text: "Rest."), isCard: false),
        Self(
            name: "scene with a kind this build does not know", block: .scene(blocks: [.unsupported(kind: "spiral")]),
            isCard: false),
        Self(name: "scene with no block", block: .scene(blocks: []), isCard: false),
        Self(
            name: "scene image",
            block: .sceneImage(url: "https://app.dravr.ai/chart.png", mimeType: "image/png", caption: "Load"),
            isCard: true),
        Self(name: "activity list", block: .activityList(text: "Mon 10 km"), isCard: true),
        Self(
            name: "verdicts", block: .verdicts(chips: [VerdictChip(claim: "20 km", contradicted: false)]), isCard: true),
        Self(name: "no verdicts", block: .verdicts(chips: []), isCard: false),
        Self(
            name: "actions",
            block: .actions(
                MessageActions(
                    title: nil, actions: [MessageAction(label: "More", actionType: MessageAction.postback, value: "m")])
            ),
            isCard: true),
        Self(name: "no actions", block: .actions(MessageActions(title: nil, actions: [])), isCard: false),
        Self(
            name: "reconnect",
            block: .reconnect(
                ReconnectPrompt(
                    provider: "whoop", displayName: "WHOOP", url: "https://app.dravr.ai/r", text: "Reconnect WHOOP.")),
            isCard: true),
        Self(
            name: "envelope notice", block: .envelopeNotice(EnvelopeNotice(heading: "Checked", lines: ["In range"])),
            isCard: true),
        Self(
            name: "notice",
            block: .notice(.quotaWarning(QuotaWarning(level: "approaching", current: 45, limit: 50, resetsAt: .now))),
            isCard: false),
        Self(name: "unsupported", block: .unsupported(type: "poll"), isCard: false),
    ]
}
