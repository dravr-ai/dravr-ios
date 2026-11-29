// ABOUTME: Adds an SVG elliptical arc to a Path, by converting the endpoint form to a centre form and cubic curves.
// ABOUTME: The conversion is the one in the SVG implementation notes (F.6.5), including the radius scale-up.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI

/// The parameters of an SVG arc command besides its endpoints.
struct SVGArc {
    /// The ellipse's radius along its own x axis.
    let radiusX: Double
    /// The ellipse's radius along its own y axis.
    let radiusY: Double
    /// The ellipse's rotation, in degrees.
    let rotation: Double
    /// Whether the arc takes the larger of the two ways round.
    let isLarge: Bool
    /// Whether the arc is drawn in the positive-angle direction.
    let isSweep: Bool
}

/// An arc in centre form: the ellipse it runs on and the angles it runs between.
private struct SVGEllipse {
    let centre: CGPoint
    let radiusX: Double
    let radiusY: Double
    let cosine: Double
    let sine: Double
    let firstAngle: Double
    let sweep: Double

    /// Converts the endpoint form. The radii are positive and the endpoints differ.
    init(from start: CGPoint, to end: CGPoint, arc: SVGArc) {
        let angle = arc.rotation * .pi / 180
        cosine = cos(angle)
        sine = sin(angle)
        let halfX = (start.x - end.x) / 2
        let halfY = (start.y - end.y) / 2
        let turnedX = cosine * halfX + sine * halfY
        let turnedY = -sine * halfX + cosine * halfY

        // A radius too small to span the endpoints grows until it does.
        let ratio =
            (turnedX * turnedX) / (arc.radiusX * arc.radiusX) + (turnedY * turnedY) / (arc.radiusY * arc.radiusY)
        let grow = ratio > 1 ? ratio.squareRoot() : 1
        radiusX = abs(arc.radiusX) * grow
        radiusY = abs(arc.radiusY) * grow

        let squaredX = radiusX * radiusX
        let squaredY = radiusY * radiusY
        let numerator = squaredX * squaredY - squaredX * turnedY * turnedY - squaredY * turnedX * turnedX
        let denominator = squaredX * turnedY * turnedY + squaredY * turnedX * turnedX
        let sign: Double = arc.isLarge == arc.isSweep ? -1 : 1
        let factor = sign * max(0, numerator / denominator).squareRoot()
        let turnedCentreX = factor * radiusX * turnedY / radiusY
        let turnedCentreY = -factor * radiusY * turnedX / radiusX
        centre = CGPoint(
            x: cosine * turnedCentreX - sine * turnedCentreY + (start.x + end.x) / 2,
            y: sine * turnedCentreX + cosine * turnedCentreY + (start.y + end.y) / 2)

        firstAngle = atan2((turnedY - turnedCentreY) / radiusY, (turnedX - turnedCentreX) / radiusX)
        let lastAngle = atan2((-turnedY - turnedCentreY) / radiusY, (-turnedX - turnedCentreX) / radiusX)
        var turn = lastAngle - firstAngle
        if !arc.isSweep, turn > 0 {
            turn -= 2 * .pi
        } else if arc.isSweep, turn < 0 {
            turn += 2 * .pi
        }
        sweep = turn
    }

    /// The point at `angle` on the ellipse, moved along its tangent by `tangent` radians' worth:
    /// zero for the point itself, the bezier handle length for a control point.
    func point(at angle: Double, tangent: Double) -> CGPoint {
        let unitX = cos(angle) - tangent * sin(angle)
        let unitY = sin(angle) + tangent * cos(angle)
        return CGPoint(
            x: cosine * radiusX * unitX - sine * radiusY * unitY + centre.x,
            y: sine * radiusX * unitX + cosine * radiusY * unitY + centre.y)
    }
}

extension Path {
    /// The largest turn one cubic curve approximates, a quarter circle.
    private static let quarterTurn = Double.pi / 2

    /// Draws the arc from `start` to `end`.
    ///
    /// A zero radius is a straight line and a pair of equal endpoints draws nothing, as the SVG
    /// specification says; a radius too small to span the endpoints grows until it does.
    mutating func addArc(from start: CGPoint, to end: CGPoint, arc: SVGArc) {
        guard start != end else {
            return
        }
        guard arc.radiusX != 0, arc.radiusY != 0 else {
            addLine(to: end)
            return
        }
        let ellipse = SVGEllipse(from: start, to: end, arc: arc)
        let segments = max(1, Int((abs(ellipse.sweep) / Self.quarterTurn).rounded(.up)))
        let step = ellipse.sweep / Double(segments)
        let handle = 4.0 / 3.0 * tan(step / 4)
        for segment in 0..<segments {
            let begin = ellipse.firstAngle + step * Double(segment)
            let finish = begin + step
            addCurve(
                to: segment == segments - 1 ? end : ellipse.point(at: finish, tangent: 0),
                control1: ellipse.point(at: begin, tangent: handle),
                control2: ellipse.point(at: finish, tangent: -handle))
        }
    }
}
