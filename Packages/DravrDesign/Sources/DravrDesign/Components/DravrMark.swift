// ABOUTME: The Dravr mark as a shape: three concentric arcs opening to the leading side and two short strokes.
// ABOUTME: It is the agent's face in an avatar; the geometry is the design canvas's 64-unit drawing.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// The Dravr mark. It is a brand drawing and has no SF Symbol, so it is the one icon drawn here.
///
/// The shape is stroked, never filled, and it never mirrors in a right-to-left layout.
///
/// ```swift
/// DravrMark().stroke(BorealTokens.Colors.primary, style: DravrMark.strokeStyle(side: 24))
/// ```
public struct DravrMark: Shape {
    /// Creates the mark.
    public init() {}

    /// The mark fitted in the largest square that `rect` holds, centred.
    public func path(in rect: CGRect) -> Path {
        var path = Path()
        for arc in Geometry.arcs {
            let centre = CGPoint(x: arc.centreX, y: Geometry.arcCentreY)
            let start = CGPoint(
                x: centre.x + arc.radius * cos(-arc.halfAngle), y: centre.y + arc.radius * sin(-arc.halfAngle))
            path.move(to: start)
            path.addArc(
                center: centre, radius: arc.radius, startAngle: .radians(-arc.halfAngle),
                endAngle: .radians(arc.halfAngle), clockwise: false)
        }
        for stroke in Geometry.strokes {
            path.move(to: stroke.start)
            path.addQuadCurve(to: stroke.end, control: stroke.control)
        }
        let side = min(rect.width, rect.height)
        let scale = side / Geometry.viewBox
        let fit = CGAffineTransform(translationX: rect.midX - side / 2, y: rect.midY - side / 2)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: Geometry.offsetX, y: 0)
        return path.applying(fit)
    }

    /// The round-capped stroke the mark is drawn with in a square of `side` points: heavier in
    /// proportion the smaller the mark, so it stays legible in a 24 pt avatar and beside a line of text.
    public static func strokeStyle(side: CGFloat) -> StrokeStyle {
        let units =
            if side < Geometry.tinySide {
                Geometry.tinyStrokeUnits
            } else if side < Geometry.smallSide {
                Geometry.smallStrokeUnits
            } else {
                Geometry.strokeUnits
            }
        return StrokeStyle(lineWidth: side * units / Geometry.viewBox, lineCap: .round, lineJoin: .round)
    }

    /// One of the three arcs, as the canvas gives it: the end points' x, half the chord and the radius.
    private struct Arc {
        let radius: CGFloat
        let halfChord: CGFloat
        let endX: CGFloat

        var halfAngle: CGFloat { asin(halfChord / radius) }
        var centreX: CGFloat { endX - (radius * radius - halfChord * halfChord).squareRoot() }
    }

    /// One of the two short strokes: a quadratic curve.
    private struct Stroke {
        let start: CGPoint
        let control: CGPoint
        let end: CGPoint
    }

    /// The canvas drawing, in the units of its 64 × 64 view box.
    private enum Geometry {
        static let viewBox: CGFloat = 64
        static let offsetX: CGFloat = 6
        static let arcCentreY: CGFloat = 32
        static let arcs = [
            Arc(radius: 22, halfChord: 21.7, endX: 25.8),
            Arc(radius: 14, halfChord: 13.8, endX: 24.4),
            Arc(radius: 6, halfChord: 5.9, endX: 23),
        ]
        static let strokes = [
            Stroke(start: CGPoint(x: 10, y: 33), control: CGPoint(x: 14, y: 31), end: CGPoint(x: 19, y: 32)),
            Stroke(start: CGPoint(x: 12, y: 42), control: CGPoint(x: 16, y: 40), end: CGPoint(x: 21, y: 41)),
        ]
        /// Below this side the mark takes the heaviest stroke: the canvas draws it 13 and 14 px wide
        /// with 7 units. The mark in a 24 pt avatar is 15.8 pt, so it keeps the 16 px stroke.
        static let tinySide: CGFloat = 15
        static let tinyStrokeUnits: CGFloat = 7
        /// Below this side the mark takes the heavier stroke: 6 units at 16 px on the canvas.
        static let smallSide: CGFloat = 24
        static let smallStrokeUnits: CGFloat = 6
        /// From 24 px up the canvas draws it with 5 units.
        static let strokeUnits: CGFloat = 5
    }
}

#if DEBUG
    #Preview("Mark, three sizes") {
        HStack(spacing: BorealTokens.Spacing.large) {
            ForEach([CGFloat](arrayLiteral: 16, 32, 96), id: \.self) { side in
                DravrMark()
                    .stroke(BorealTokens.Colors.primary, style: DravrMark.strokeStyle(side: side))
                    .frame(width: side, height: side)
                    .accessibilityHidden(true)
            }
        }
        .padding()
        .background(BorealTokens.Colors.surface)
    }
#endif
