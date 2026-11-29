// ABOUTME: The positioned primitives of a chart the server has already laid out, and the formatted cells of a table.
// ABOUTME: Mirrors photograveur's Scene (ChartScene here: SwiftUI owns Scene) and TableView; nothing is measured here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// A semantic colour, which a renderer resolves in its own theme: the four pillar accents and the
/// chrome of a chart. The wire never carries a hex value, which is what lets one scene draw
/// correctly in both appearances.
///
/// A token this build does not know is drawn in the label ink: a server ahead of the app costs a
/// series its accent, never the chart.
public enum SceneColor: String, Decodable, Equatable, Sendable {
    /// The activity pillar.
    case activity
    /// The nutrition pillar.
    case nutrition
    /// The recovery pillar.
    case recovery
    /// The mobility pillar.
    case mobility
    /// An axis line.
    case axis
    /// A grid line.
    case grid
    /// Text and the quiet ink.
    case label

    /// Decodes the token the server wrote, reading one it does not know as ``label``.
    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: raw) ?? .label
    }
}

/// What a piece of text in a scene is for, which decides its size and weight on each platform.
public enum SceneTextRole: String, Decodable, Equatable, Sendable {
    /// A value along an axis.
    case axisTick = "axis_tick"
    /// The name of an axis.
    case axisTitle = "axis_title"

    /// Decodes the role the server wrote, reading one it does not know as ``axisTick``.
    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: raw) ?? .axisTick
    }
}

/// Where a text sits along x relative to its anchor point, as SVG `text-anchor`.
public enum SceneTextAnchor: String, Decodable, Equatable, Sendable {
    /// The text starts at the anchor.
    case start
    /// The text is centred on the anchor.
    case middle
    /// The text ends at the anchor.
    case end

    /// Decodes the anchor the server wrote, reading one it does not know as ``start``.
    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: raw) ?? .start
    }
}

/// Where a text sits along y relative to its anchor point, as SVG `dominant-baseline`.
public enum SceneBaseline: String, Decodable, Equatable, Sendable {
    /// The letters' baseline is on the anchor.
    case alphabetic
    /// The text is centred on the anchor.
    case middle
    /// The text hangs from the anchor.
    case hanging

    /// Decodes the baseline the server wrote, reading one it does not know as ``alphabetic``.
    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: raw) ?? .alphabetic
    }
}

/// A stroked SVG path.
public struct ScenePath: Decodable, Equatable, Sendable {
    /// The SVG path data.
    public let data: String
    /// The stroke colour.
    public let stroke: SceneColor
    /// The stroke width, in scene units.
    public let width: Double

    /// Creates a path.
    public init(data: String, stroke: SceneColor, width: Double) {
        self.data = data
        self.stroke = stroke
        self.width = width
    }

    private enum CodingKeys: String, CodingKey {
        case data = "d"
        case stroke
        case width
    }
}

/// A filled, closed SVG path.
public struct SceneRegion: Decodable, Equatable, Sendable {
    /// The SVG path data, already closed.
    public let data: String
    /// The fill colour.
    public let fill: SceneColor
    /// The fill's opacity, from 0 to 1.
    public let opacity: Double

    /// Creates a region.
    public init(data: String, fill: SceneColor, opacity: Double) {
        self.data = data
        self.fill = fill
        self.opacity = opacity
    }

    private enum CodingKeys: String, CodingKey {
        case data = "d"
        case fill
        case opacity
    }
}

/// A filled rectangle: a bar.
public struct SceneRect: Decodable, Equatable, Sendable {
    /// The left edge.
    public let originX: Double
    /// The top edge.
    public let originY: Double
    /// The width, in scene units.
    public let width: Double
    /// The height, in scene units.
    public let height: Double
    /// The fill colour.
    public let fill: SceneColor

    /// Creates a rectangle.
    public init(originX: Double, originY: Double, width: Double, height: Double, fill: SceneColor) {
        self.originX = originX
        self.originY = originY
        self.width = width
        self.height = height
        self.fill = fill
    }

    private enum CodingKeys: String, CodingKey {
        case originX = "x"
        case originY = "y"
        case width
        case height
        case fill
    }
}

/// A stroked line: a grid line or an axis.
public struct SceneLine: Decodable, Equatable, Sendable {
    /// Where the line starts.
    public let start: SceneCoordinate
    /// Where the line ends.
    public let end: SceneCoordinate
    /// The stroke colour.
    public let stroke: SceneColor
    /// The stroke width, in scene units.
    public let width: Double

    /// Creates a line.
    public init(start: SceneCoordinate, end: SceneCoordinate, stroke: SceneColor, width: Double) {
        self.start = start
        self.end = end
        self.stroke = stroke
        self.width = width
    }

    private enum CodingKeys: String, CodingKey {
        case startX = "x1"
        case startY = "y1"
        case endX = "x2"
        case endY = "y2"
        case stroke
        case width
    }

    /// Decodes the line from its two end points.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        start = SceneCoordinate(
            horizontal: try container.decode(Double.self, forKey: .startX),
            vertical: try container.decode(Double.self, forKey: .startY))
        end = SceneCoordinate(
            horizontal: try container.decode(Double.self, forKey: .endX),
            vertical: try container.decode(Double.self, forKey: .endY))
        stroke = try container.decode(SceneColor.self, forKey: .stroke)
        width = try container.decode(Double.self, forKey: .width)
    }
}

/// A point in scene units.
public struct SceneCoordinate: Equatable, Sendable {
    /// The distance from the left edge.
    public let horizontal: Double
    /// The distance from the top edge.
    public let vertical: Double

    /// Creates a point.
    public init(horizontal: Double, vertical: Double) {
        self.horizontal = horizontal
        self.vertical = vertical
    }
}

/// A text, anchored at a point.
public struct SceneText: Decodable, Equatable, Sendable {
    /// The anchor point.
    public let anchorPoint: SceneCoordinate
    /// The string to draw.
    public let content: String
    /// Where the text sits along x relative to the anchor.
    public let anchor: SceneTextAnchor
    /// Where the text sits along y relative to the anchor.
    public let baseline: SceneBaseline
    /// What the text is for.
    public let role: SceneTextRole
    /// The text colour.
    public let color: SceneColor

    /// Creates a text.
    public init(
        anchorPoint: SceneCoordinate, content: String, anchor: SceneTextAnchor, baseline: SceneBaseline,
        role: SceneTextRole, color: SceneColor
    ) {
        self.anchorPoint = anchorPoint
        self.content = content
        self.anchor = anchor
        self.baseline = baseline
        self.role = role
        self.color = color
    }

    private enum CodingKeys: String, CodingKey {
        case horizontal = "x"
        case vertical = "y"
        case content
        case anchor
        case baseline
        case role
        case color
    }

    /// Decodes the text from its anchor point and its style.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        anchorPoint = SceneCoordinate(
            horizontal: try container.decode(Double.self, forKey: .horizontal),
            vertical: try container.decode(Double.self, forKey: .vertical))
        content = try container.decode(String.self, forKey: .content)
        anchor = try container.decode(SceneTextAnchor.self, forKey: .anchor)
        baseline = try container.decode(SceneBaseline.self, forKey: .baseline)
        role = try container.decode(SceneTextRole.self, forKey: .role)
        color = try container.decode(SceneColor.self, forKey: .color)
    }
}

/// One drawable primitive, in scene units.
public enum SceneNode: Decodable, Equatable, Sendable {
    /// A stroked SVG path.
    case path(ScenePath)
    /// A filled, closed SVG path.
    case region(SceneRegion)
    /// A filled rectangle.
    case rect(SceneRect)
    /// A stroked line.
    case line(SceneLine)
    /// A text.
    case text(SceneText)
    /// A primitive of a kind this build does not know. It is skipped, so a server ahead of the app
    /// degrades the chart rather than blanking it.
    case unsupported(node: String)

    private enum CodingKeys: String, CodingKey {
        case node
    }

    private enum Kind {
        static let path = "path"
        static let region = "region"
        static let rect = "rect"
        static let line = "line"
        static let text = "text"
    }

    /// Decodes the primitive its `node` names.
    public init(from decoder: any Decoder) throws {
        let kind = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .node)
        switch kind {
        case Kind.path: self = .path(try ScenePath(from: decoder))
        case Kind.region: self = .region(try SceneRegion(from: decoder))
        case Kind.rect: self = .rect(try SceneRect(from: decoder))
        case Kind.line: self = .line(try SceneLine(from: decoder))
        case Kind.text: self = .text(try SceneText(from: decoder))
        default: self = .unsupported(node: kind)
        }
    }
}

/// One row of a chart's legend.
public struct SceneLegendEntry: Decodable, Equatable, Sendable {
    /// The series' name.
    public let label: String
    /// The swatch colour.
    public let color: SceneColor

    /// Creates an entry.
    public init(label: String, color: SceneColor) {
        self.label = label
        self.color = color
    }
}

/// A chart resolved into positioned primitives.
public struct ChartScene: Decodable, Equatable, Sendable {
    /// The coordinate space every node is positioned in.
    public struct ViewBox: Decodable, Equatable, Sendable {
        /// The width, in scene units.
        public let width: Double
        /// The height, in scene units.
        public let height: Double

        /// Creates a view box.
        public init(width: Double, height: Double) {
            self.width = width
            self.height = height
        }
    }

    /// The coordinate space.
    public let viewBox: ViewBox
    /// The primitives, in draw order: grid and axes first, series after, labels last.
    public let nodes: [SceneNode]
    /// One entry per series.
    public let legend: [SceneLegendEntry]
    /// The caption the chart carried.
    public let title: String?
    /// The tool the numbers came from.
    public let sourceTool: String
    /// The line the data's source asks to be shown with beneath the title, such as a provider's
    /// attribution. The platform sets it, never an agent, and every renderer draws it.
    public let attribution: String?

    /// Creates a scene.
    public init(
        viewBox: ViewBox, nodes: [SceneNode], legend: [SceneLegendEntry], title: String?, sourceTool: String,
        attribution: String?
    ) {
        self.viewBox = viewBox
        self.nodes = nodes
        self.legend = legend
        self.title = title
        self.sourceTool = sourceTool
        self.attribution = attribution
    }

    private enum CodingKeys: String, CodingKey {
        case viewBox = "view_box"
        case nodes
        case legend
        case title
        case sourceTool = "source_tool"
        case attribution
    }

    /// What the chart is about in a few words: its caption, else its series.
    public var summary: String {
        if let title, !title.isEmpty {
            return title
        }
        return legend.map(\.label).joined(separator: ", ")
    }
}

/// Which side of its column a table's cells sit on.
public enum SceneColumnAlignment: String, Decodable, Equatable, Sendable {
    /// Text.
    case left
    /// Numbers.
    case right

    /// Decodes the alignment the server wrote, reading one it does not know as ``left``.
    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: raw) ?? .left
    }
}

/// A table resolved to display strings: every cell is already formatted, so a renderer never
/// decides how a number looks.
public struct SceneTable: Decodable, Equatable, Sendable {
    /// The column headers.
    public let columns: [String]
    /// The rows, each as long as ``columns``.
    public let rows: [[String]]
    /// Each column's alignment, derived by the server from the data.
    public let alignments: [SceneColumnAlignment]
    /// The caption the table carried.
    public let title: String?
    /// The tool the numbers came from.
    public let sourceTool: String
    /// The line the data's source asks to be shown with beneath the title.
    public let attribution: String?

    /// Creates a table.
    public init(
        columns: [String], rows: [[String]], alignments: [SceneColumnAlignment], title: String?, sourceTool: String,
        attribution: String?
    ) {
        self.columns = columns
        self.rows = rows
        self.alignments = alignments
        self.title = title
        self.sourceTool = sourceTool
        self.attribution = attribution
    }

    private enum CodingKeys: String, CodingKey {
        case columns
        case rows
        case alignments
        case title
        case sourceTool = "source_tool"
        case attribution
    }

    /// The alignment of column `index`; a column the server gave none for reads as text.
    public func alignment(of index: Int) -> SceneColumnAlignment {
        alignments.indices.contains(index) ? alignments[index] : .left
    }

    /// One row as VoiceOver reads it: each cell after the header of its column.
    public func spokenRow(_ index: Int) -> String {
        guard rows.indices.contains(index) else {
            return ""
        }
        return rows[index].enumerated().map { column, cell in
            columns.indices.contains(column) ? "\(columns[column]) \(cell)" : cell
        }.joined(separator: ", ")
    }
}
