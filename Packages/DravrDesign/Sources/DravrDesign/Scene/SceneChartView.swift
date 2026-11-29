// ABOUTME: Draws a resolved chart scene on a SwiftUI Canvas, scaled to the card's width, with its caption and legend.
// ABOUTME: Colours resolve through Boreal in the current appearance; one VoiceOver element carries the chart's summary.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

extension SceneColor {
    /// The Boreal colour of the token, in the appearance the view is drawn in.
    var ink: Color {
        switch self {
        case .activity: BorealTokens.Colors.activity
        case .nutrition: BorealTokens.Colors.nutrition
        case .recovery: BorealTokens.Colors.recovery
        case .mobility: BorealTokens.Colors.mobility
        case .axis: BorealTokens.Colors.outline
        case .grid: BorealTokens.Colors.outlineVariant
        case .label: BorealTokens.Colors.onSurfaceVariant
        }
    }
}

/// A chart the server laid out, on a card: its caption and the source's attribution above, the
/// drawing, then its legend.
///
/// The scene's geometry is the server's and arrives in scene units; the drawing scales it to the
/// width it is given and keeps the aspect ratio. Text is drawn in a Boreal text role at the
/// reader's Dynamic Type size, up to the largest ordinary size: past that the labels inside the
/// drawing would run into each other, so the caption and the legend, which wrap, carry the large
/// text and VoiceOver carries the content.
///
/// ```swift
/// SceneChartView(scene, spokenLabel: "Chart: Training load over six weeks")
/// ```
public struct SceneChartView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let scene: ChartScene
    private let spokenLabel: String

    /// Creates the card.
    ///
    /// - Parameters:
    ///   - scene: The chart, as the server resolved it.
    ///   - spokenLabel: What VoiceOver calls the chart, such as "Chart: " and ``ChartScene/summary``.
    public init(_ scene: ChartScene, spokenLabel: String) {
        self.scene = scene
        self.spokenLabel = spokenLabel
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            SceneCaption(title: scene.title, attribution: scene.attribution)
            SceneCanvas(scene: scene)
                .aspectRatio(aspectRatio, contentMode: .fit)
                .dynamicTypeSize(...SceneCanvas.largestDrawnSize)
                .accessibilityHidden(true)
            if !scene.legend.isEmpty {
                legend
                    .accessibilityHidden(true)
            }
        }
        .padding(BorealTokens.Spacing.smPlus)
        .frame(maxWidth: .infinity, alignment: .leading)
        .borealCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spokenLabel))
        .accessibilityAddTraits(.isImage)
    }

    private var aspectRatio: CGFloat {
        let box = scene.viewBox
        return box.width > 0 && box.height > 0 ? CGFloat(box.width / box.height) : 1
    }

    @ViewBuilder private var legend: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.xsPlus) { entries }
        } else {
            WrappingRow(spacing: BorealTokens.Spacing.smMd) { entries }
        }
    }

    private var entries: some View {
        ForEach(Array(scene.legend.enumerated()), id: \.offset) { _, entry in
            HStack(spacing: BorealTokens.Spacing.xsPlus) {
                RoundedRectangle(cornerRadius: BorealTokens.Radius.small)
                    .fill(entry.color.ink)
                    .frame(width: BorealTokens.Spacing.smMd, height: BorealTokens.Radius.medium)
                Text(verbatim: entry.label)
                    .borealText(.caption)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
    }
}

/// A block's caption and the attribution its data source asks to be shown with, on a card.
///
/// The attribution is the platform's, never the agent's, and is shown wherever the block is: it is
/// what lets a provider's data be shown at all.
struct SceneCaption: View {
    let title: String?
    let attribution: String?

    var body: some View {
        if title?.isEmpty == false || attribution?.isEmpty == false {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                if let title, !title.isEmpty {
                    Text(verbatim: title)
                        .borealText(.subheadline)
                        .fontWeight(BorealTokens.Weight.semibold)
                        .foregroundStyle(BorealTokens.Colors.onSurface)
                        .accessibilityAddTraits(.isHeader)
                }
                if let attribution, !attribution.isEmpty {
                    Text(verbatim: attribution)
                        .borealText(.caption)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                }
            }
        }
    }
}

/// The drawing: every node of the scene, in order, scaled from scene units to the canvas.
struct SceneCanvas: View {
    /// The largest Dynamic Type size the labels inside the drawing follow.
    static let largestDrawnSize = DynamicTypeSize.xxxLarge
    /// The corner of a bar, in scene units.
    private static let barCorner: Double = 2

    let scene: ChartScene

    var body: some View {
        Canvas { context, size in
            let box = scene.viewBox
            guard box.width > 0, box.height > 0 else {
                return
            }
            let scale = size.width / box.width
            var texts = TextPlacement(canvas: CGRect(origin: .zero, size: size))
            for node in scene.nodes {
                Self.draw(node, scale: scale, texts: &texts, in: &context)
            }
        }
    }

    private static func draw(
        _ node: SceneNode, scale: Double, texts: inout TextPlacement, in context: inout GraphicsContext
    ) {
        let zoom = CGAffineTransform(scaleX: scale, y: scale)
        switch node {
        case .path(let path):
            if let outline = ScenePathData.path(path.data) {
                context.stroke(
                    outline.applying(zoom), with: .color(path.stroke.ink),
                    style: StrokeStyle(lineWidth: path.width * scale, lineCap: .round, lineJoin: .round))
            }
        case .region(let region):
            if let outline = ScenePathData.path(region.data) {
                context.fill(outline.applying(zoom), with: .color(region.fill.ink.opacity(region.opacity)))
            }
        case .rect(let rect):
            let frame = CGRect(x: rect.originX, y: rect.originY, width: rect.width, height: rect.height)
            context.fill(
                Path(roundedRect: frame, cornerRadius: barCorner).applying(zoom), with: .color(rect.fill.ink))
        case .line(let line):
            var stroke = Path()
            stroke.move(to: CGPoint(x: line.start.horizontal, y: line.start.vertical))
            stroke.addLine(to: CGPoint(x: line.end.horizontal, y: line.end.vertical))
            context.stroke(stroke.applying(zoom), with: .color(line.stroke.ink), lineWidth: line.width * scale)
        case .text(let text):
            drawText(text, scale: scale, texts: &texts, in: &context)
        case .unsupported:
            break
        }
    }

    /// Draws a text so that its anchor point sits where the scene put it.
    private static func drawText(
        _ text: SceneText, scale: Double, texts: inout TextPlacement, in context: inout GraphicsContext
    ) {
        let point = CGPoint(x: text.anchorPoint.horizontal * scale, y: text.anchorPoint.vertical * scale)
        let style: BorealTextStyle = text.role == .axisTitle ? .footnote : .caption
        let resolved = context.resolve(
            Text(verbatim: text.content).font(style.font).foregroundStyle(text.color.ink))
        let measured = resolved.measure(in: CGSize(width: CGFloat.infinity, height: CGFloat.infinity))
        let left =
            switch text.anchor {
            case .start: point.x
            case .middle: point.x - measured.width / 2
            case .end: point.x - measured.width
            }
        let top =
            switch text.baseline {
            case .alphabetic: point.y - resolved.firstBaseline(in: measured)
            case .middle: point.y - measured.height / 2
            case .hanging: point.y
            }
        let frame = CGRect(x: left, y: top, width: measured.width, height: measured.height)
        guard let placed = texts.place(frame) else {
            return
        }
        context.draw(resolved, at: placed.origin, anchor: .topLeading)
    }
}

/// Where the texts of a drawing have gone.
///
/// The scene is laid out in a 640 x 360 space with text sized for it, and a phone draws it about
/// 55 % as wide while the text keeps its readable size, so labels that cleared each other in the
/// scene can meet. A label is kept inside the drawing, and one that would sit on a label already
/// drawn is left out: a tick lost beside its neighbour reads better than two ticks on top of each
/// other, and the series, the legend and VoiceOver carry the values.
private struct TextPlacement {
    /// How much of a label's frame may overlap another's: a text's frame is taller and wider than
    /// its glyphs, so frames that merely touch at the corners do not make labels collide.
    private static let tolerance: CGFloat = 0.15

    let canvas: CGRect
    private var drawn: [CGRect] = []

    init(canvas: CGRect) {
        self.canvas = canvas
    }

    /// The frame `wanted` is drawn in, or `nil` when it has no room.
    mutating func place(_ wanted: CGRect) -> CGRect? {
        guard wanted.width <= canvas.width, wanted.height <= canvas.height else {
            return nil
        }
        let frame = wanted.offsetBy(
            dx: max(canvas.minX - wanted.minX, min(canvas.maxX - wanted.maxX, 0)),
            dy: max(canvas.minY - wanted.minY, min(canvas.maxY - wanted.maxY, 0)))
        let core = frame.insetBy(dx: frame.width * Self.tolerance, dy: frame.height * Self.tolerance)
        guard !drawn.contains(where: { $0.intersects(core) }) else {
            return nil
        }
        drawn.append(core)
        return frame
    }
}
