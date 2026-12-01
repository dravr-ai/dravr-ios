// ABOUTME: One renderable piece of an agent's reply, as a live turn carries it in `block` frames and its envelope.
// ABOUTME: Mirrors ReplyBlockResponse, tagged on `type`; a type this build does not know decodes as unsupported.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import DravrPlan
public import Foundation

/// One claim a reply made that the platform flagged.
public struct VerdictChip: Decodable, Equatable, Sendable {
    /// The claim's own sentence.
    public let claim: String
    /// `true` when the claim broke a deterministic bound; `false` when it only lacked evidence.
    public let contradicted: Bool
}

/// The athlete a coach's plan card is about.
public struct PlanSubject: Decodable, Equatable, Sendable {
    /// The athlete's user id.
    public let userID: String
    /// The athlete's roster name.
    public let displayName: String

    private enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case displayName = "display_name"
    }
}

/// A provider connection that must be made again: a sign-in, or an authorization where the provider has only that.
public struct ReconnectPrompt: Decodable, Equatable, Sendable {
    /// The provider's slug, such as `whoop`.
    public let provider: String
    /// The provider's brand name.
    public let displayName: String
    /// The one-time link that starts it.
    public let url: String
    /// The platform's sentence saying why, with or without the link written into it. Empty when the
    /// reply's prose says it.
    public let text: String

    private enum CodingKeys: String, CodingKey {
        case provider
        case displayName = "display_name"
        case url
        case text
    }
}

/// A usage cap that is close, or whose burst allowance is in use.
public struct QuotaWarning: Decodable, Equatable, Sendable {
    /// `approaching` or `burst`.
    public let level: String
    /// The counter at the check before the turn.
    public let current: Int
    /// The cap the counter is measured against.
    public let limit: Int
    /// When the counter resets.
    public let resetsAt: Date

    /// The `level` of a cap whose burst allowance is in use.
    private static let burstLevel = "burst"
    private static let wholePercent = 100

    /// Whether the burst allowance is in use, rather than the cap only being close.
    public var isBurst: Bool {
        level == Self.burstLevel
    }

    /// The share of the cap used, in whole percent; a cap of zero counts as used up.
    public var percentUsed: Int {
        limit > 0 ? current * Self.wholePercent / limit : Self.wholePercent
    }

    private enum CodingKeys: String, CodingKey {
        case level
        case current
        case limit
        case resetsAt = "resets_at"
    }
}

/// A platform notice about a turn: a fact about the turn, not part of the reply.
public enum ReplyNotice: Decodable, Equatable, Sendable {
    /// A usage cap is close.
    case quotaWarning(QuotaWarning)
    /// A notice of a kind this build does not know.
    case unsupported(kind: String)

    private enum CodingKeys: String, CodingKey {
        case kind
    }

    private static let quotaWarningKind = "quota_warning"

    /// Decodes the notice its `kind` names.
    public init(from decoder: any Decoder) throws {
        let kind = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .kind)
        self =
            kind == Self.quotaWarningKind ? .quotaWarning(try QuotaWarning(from: decoder)) : .unsupported(kind: kind)
    }
}

/// One renderable piece of a reply, in the order the server decided.
///
/// The server has already chosen which pieces this client gets; the client lays out what it is
/// given. A scene block keeps its blocks whole and in the array's order, since the prose points at
/// them by position; a block that does not parse is kept as one this build does not draw.
public enum ReplyBlock: Decodable, Equatable, Sendable {
    /// Markdown text. May hold `⟦viz:N⟧` markers.
    case prose(text: String)
    /// Charts or tables already resolved into positioned primitives, in the array's order.
    case scene(blocks: [RenderBlock])
    /// A chart to fetch as an image, from a signed short-lived URL.
    case sceneImage(url: String, mimeType: String, caption: String?)
    /// A workout plan card. `subject` and `draft` are present only in a coach's thread about
    /// one athlete; `draft` is JSON `null` there when no draft is open. A plan that is not a card
    /// (the server's own check, ``PlanCard``) decodes as ``unsupported(type:)``.
    case workoutPlan(plan: PlanCard, subject: PlanSubject?, draft: JSONValue?)
    /// The athlete's activities, as pre-formatted text.
    case activityList(text: String)
    /// The claims the platform flagged in the reply.
    case verdicts(chips: [VerdictChip])
    /// Controls the person can press.
    case actions(MessageActions)
    /// A provider connection that must be made again.
    case reconnect(ReconnectPrompt)
    /// What the envelope check found on the turn's sessions.
    case envelopeNotice(EnvelopeNotice)
    /// A platform notice about the turn.
    case notice(ReplyNotice)
    /// A block of a type this build does not know. Nothing is drawn for it.
    case unsupported(type: String)

    private enum CodingKeys: String, CodingKey {
        case type
        case text
        case sceneBlocks = "scene_blocks"
        case url
        case mimeType = "mime_type"
        case caption
        case plan
        case subject
        case draft
        case chips
        case notice
    }

    private enum BlockType {
        static let prose = "prose"
        static let scene = "scene"
        static let sceneImage = "scene_image"
        static let workoutPlan = "workout_plan"
        static let activityList = "activity_list"
        static let verdicts = "verdicts"
        static let actions = "actions"
        static let reconnect = "reconnect"
        static let envelopeNotice = "envelope_notice"
        static let notice = "notice"
    }

    /// Decodes the block its `type` names.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case BlockType.prose:
            self = .prose(text: try container.decode(String.self, forKey: .text))
        case BlockType.scene:
            self = .scene(blocks: RenderBlock.blocks(in: try container.decode(String.self, forKey: .sceneBlocks)))
        case BlockType.sceneImage:
            self = .sceneImage(
                url: try container.decode(String.self, forKey: .url),
                mimeType: try container.decode(String.self, forKey: .mimeType),
                caption: try container.decodeIfPresent(String.self, forKey: .caption))
        case BlockType.workoutPlan:
            guard let plan = try? container.decode(PlanCard.self, forKey: .plan) else {
                self = .unsupported(type: type)
                return
            }
            self = .workoutPlan(
                plan: plan, subject: try container.decodeIfPresent(PlanSubject.self, forKey: .subject),
                draft: container.contains(.draft) ? try container.decode(JSONValue.self, forKey: .draft) : nil)
        case BlockType.activityList:
            self = .activityList(text: try container.decode(String.self, forKey: .text))
        default:
            self = try Self.control(type: type, decoder: decoder, container: container)
        }
    }

    /// Decodes the blocks that are controls and notices around the reply rather than its content,
    /// and every type this build does not know.
    private static func control(
        type: String,
        decoder: any Decoder,
        container: KeyedDecodingContainer<CodingKeys>
    ) throws -> Self {
        switch type {
        case BlockType.verdicts:
            .verdicts(chips: try container.decode([VerdictChip].self, forKey: .chips))
        case BlockType.actions:
            .actions(try MessageActions(from: decoder))
        case BlockType.reconnect:
            .reconnect(try ReconnectPrompt(from: decoder))
        case BlockType.envelopeNotice:
            .envelopeNotice(try EnvelopeNotice(from: decoder))
        case BlockType.notice:
            .notice(try container.decode(ReplyNotice.self, forKey: .notice))
        default:
            .unsupported(type: type)
        }
    }
}
