// ABOUTME: Splits a reply into the prose the thread writes and the cards hung under it, live or read from history.
// ABOUTME: Names the cause of a failed turn the screen words; both are pure rules, so the view only draws.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrPlan
import Foundation

/// The prose and the cards of one reply.
///
/// A reply that streamed here carries its blocks (``ThreadStore/replyBlocks``); one read from
/// history carries its controls and its envelope notice on the row itself. Prose is the row's
/// content either way: a prose block repeats it.
public enum ReplyLayout {
    /// The marker a reply's text holds where a chart of its scenes goes: `⟦viz:N⟧`. A `Regex` is
    /// not `Sendable`, so each use builds its own.
    private static var vizMarker: Regex<Substring> { /⟦viz:\d+⟧/ }

    /// The text a reply writes on the page: `content` without its chart markers. The scenes they
    /// point at hang under the prose as cards (``isCard(_:)``), in the array's order, which is the
    /// order the markers number them in.
    public static func prose(_ content: String) -> String {
        content.replacing(vizMarker, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The prose of a reply still streaming: the text streamed so far, else, for a provider that
    /// streams no text, the prose blocks that carry the reply whole.
    public static func streamingProse(text: String, blocks: [ReplyBlock]) -> String {
        guard text.isEmpty else {
            return prose(text)
        }
        let whole = blocks.compactMap { block -> String? in
            if case .prose(let text) = block { text } else { nil }
        }
        return prose(whole.joined(separator: "\n\n"))
    }

    /// The cards under a reply: its streamed blocks when it streamed here, else what the row
    /// carries. Only the cards this thread draws are kept, in the server's order.
    public static func cards(for message: ChatMessage, streamed: [ReplyBlock]?) -> [ReplyBlock] {
        if let streamed {
            return streamed.filter(isCard)
        }
        var cards: [ReplyBlock] = []
        let visuals = RenderBlock.blocks(in: message.sceneBlocks)
        cards.append(.scene(blocks: visuals))
        if let plan = visuals.lazy.compactMap(Self.plan).first {
            cards.append(.workoutPlan(plan: plan, subject: nil, draft: nil))
        }
        if let notice = message.envelopeNotice {
            cards.append(.envelopeNotice(notice))
        }
        if let actions = message.actions, !actions.actions.isEmpty {
            cards.append(.actions(actions))
        }
        return cards.filter(isCard)
    }

    /// The plan card a visual block carries, when it is one.
    private static func plan(_ block: RenderBlock) -> PlanCard? {
        if case .workoutPlan(let card) = block { card } else { nil }
    }

    /// Whether the thread draws `block` as a card under the prose.
    ///
    /// Prose is the row's text. A notice is about the turn and shows at the foot of the thread.
    /// A scene is a card when it holds a chart or a table. A block of a kind this build does not
    /// know is drawn nowhere.
    ///
    /// LIMITATION(registre#1893): a route block has no map card, so a scene that holds one and no
    /// chart or table is no card.
    public static func isCard(_ block: ReplyBlock) -> Bool {
        switch block {
        case .actions(let actions): !actions.actions.isEmpty
        case .verdicts(let chips): !chips.isEmpty
        case .scene(let blocks): blocks.contains(where: \.isDrawn)
        case .reconnect, .envelopeNotice, .activityList, .sceneImage, .workoutPlan: true
        case .prose, .notice, .unsupported: false
        }
    }
}

/// Which usage cap a quota refusal names; which one it was is the one actionable part.
public enum QuotaLimit: Equatable, Sendable {
    /// Messages per day.
    case dailyMessages
    /// Tokens per day.
    case dailyTokens
    /// Messages per week.
    case weeklyMessages
    /// Any other cap.
    case other
}

/// The sentence a failed turn is worded with, chosen from its cause.
public enum TurnFailureWording: Equatable, Sendable {
    /// The device is offline.
    case offline
    /// The request timed out.
    case timeout
    /// The service is down for a moment.
    case unavailable
    /// The stream broke while the reply was coming; it may still land.
    case interrupted
    /// Too many requests at once.
    case rateLimited
    /// The route is not offered to the app.
    case notInApp
    /// A usage quota is used up, at `current` of `limit`.
    case quota(QuotaLimit, current: Int, limit: Int)
    /// The server refused the message for another reason.
    case notSent
    /// The turn began and failed for another reason.
    case replyFailed

    private static let serviceUnavailableStatus = 503
    private static let limitTypeKey = "limit_type"
    private static let currentKey = "current"
    private static let limitKey = "limit"

    /// The `limit_type` values of a quota refusal that name a limit the app words on its own.
    private enum LimitType {
        static let dailyMessages = "daily_messages"
        static let dailyTokens = "daily_tokens"
        static let weeklyMessages = "weekly_messages"
    }

    /// The wording of `reason`.
    public init(_ reason: TurnFailureReason) {
        switch reason {
        case .refused(.transport(.offline)):
            self = .offline
        case .refused(.transport(.timedOut)):
            self = .timeout
        case .refused(.server(let error)):
            self = Self.coded(error.code, details: error.details) ?? .notSent
        case .refused(.unexpectedStatus(let status, _, _)):
            self = status == Self.serviceUnavailableStatus ? .unavailable : .notSent
        case .refused:
            self = .notSent
        case .failed(let failure):
            self = failure.code.flatMap { Self.coded($0, details: failure.details) } ?? .replyFailed
        case .stream(.connectionLost), .stream(.cancelled):
            self = .interrupted
        case .stream:
            self = .replyFailed
        }
    }

    private static func coded(_ code: ServerErrorCode, details: JSONValue?) -> Self? {
        switch code {
        case .resourceUnavailable, .externalServiceUnavailable: .unavailable
        case .rateLimitExceeded, .externalRateLimited: .rateLimited
        case .unavailableOverTransport: .notInApp
        case .quotaExceeded: quota(details)
        default: nil
        }
    }

    /// The quota a refusal names, with its counts. Every quota sentence states them, so a refusal
    /// that carries none has no sentence of its own.
    private static func quota(_ details: JSONValue?) -> Self? {
        guard let current = details?[currentKey]?.numberValue, let limit = details?[limitKey]?.numberValue else {
            return nil
        }
        let cap: QuotaLimit =
            switch details?[limitTypeKey]?.stringValue {
            case LimitType.dailyMessages: .dailyMessages
            case LimitType.dailyTokens: .dailyTokens
            case LimitType.weeklyMessages: .weeklyMessages
            default: .other
            }
        return .quota(cap, current: Int(current), limit: Int(limit))
    }
}
