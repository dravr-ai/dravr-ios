// ABOUTME: One visual block of a reply's scene_blocks: a chart, a table, a plan or a route, decoded from the array it travels in.
// ABOUTME: Reading is lenient per block: one that does not parse costs that block, never the reply or its siblings.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrDesign
public import DravrPlan
import Foundation

/// What a renderer receives for one visual block (photograveur's `RenderBlock`), tagged on `kind`.
///
/// A reply's `scene_blocks` is a JSON array of these, as text. The prose points at a block by its
/// position in the array (`⟦viz:N⟧`), so the array is kept whole and in order: dropping a block
/// would renumber the ones after it.
public enum RenderBlock: Decodable, Equatable, Sendable {
    /// A chart as positioned primitives.
    case chart(ChartScene)
    /// A table as formatted cells.
    case table(SceneTable)
    /// The saved plan, as the card the server projects from it.
    case workoutPlan(PlanCard)
    /// A recorded or proposed track, carried in degrees for a map to draw.
    case route(RouteScene)
    /// A block this build does not draw: a kind the server added, or one that did not parse.
    case unsupported(kind: String)

    private enum CodingKeys: String, CodingKey {
        case kind
        case plan
    }

    /// What a block that did not parse reports as its kind.
    fileprivate static let malformedKind = "malformed"

    private enum Kind {
        static let chart = "chart"
        static let table = "table"
        static let workoutPlan = "workout_plan"
        static let route = "route"
    }

    /// Decodes the block its `kind` names; a block whose body does not parse is ``unsupported(kind:)``.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(String.self, forKey: .kind)
        do {
            switch kind {
            case Kind.chart:
                self = .chart(try ChartScene(from: decoder))
            case Kind.table:
                self = .table(try SceneTable(from: decoder))
            case Kind.workoutPlan:
                self = .workoutPlan(try container.decode(PlanCard.self, forKey: .plan))
            case Kind.route:
                self = .route(try RouteScene(from: decoder))
            default:
                self = .unsupported(kind: kind)
            }
        } catch is DecodingError {
            self = .unsupported(kind: Self.malformedKind)
        }
    }

    /// Whether a scene card draws the block: a chart, a table or a route. A plan has its own card.
    public var isDrawn: Bool {
        switch self {
        case .chart, .table, .route: true
        case .workoutPlan, .unsupported: false
        }
    }

    /// The blocks of a reply's `scene_blocks`, in order.
    ///
    /// Text that is not a JSON array of blocks is no blocks: the field is decoration on a reply that
    /// stands on its own, so a payload that does not parse costs the charts and nothing else.
    public static func blocks(in sceneBlocks: String?) -> [Self] {
        guard let data = sceneBlocks?.data(using: .utf8),
            let elements = try? JSONDecoder().decode([Lenient].self, from: data)
        else {
            return []
        }
        return elements.map(\.block)
    }
}

/// One array element that always decodes: a block that fails to read becomes
/// ``RenderBlock/unsupported(kind:)``.
private struct Lenient: Decodable {
    let block: RenderBlock

    init(from decoder: any Decoder) throws {
        block = (try? RenderBlock(from: decoder)) ?? .unsupported(kind: RenderBlock.malformedKind)
    }
}
