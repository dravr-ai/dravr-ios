// ABOUTME: Reads the SVG path data of a scene node into a SwiftUI Path in scene units.
// ABOUTME: Supports the commands the engine writes (M L H V Z, arcs) and curves; a path it cannot read comes back nil.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// SVG path data as a `Path`.
///
/// The scene engine writes `M`, `L`, `Z` and, for the dots on a route, relative arcs (`a`). The
/// reader covers every command of the SVG grammar that has a SwiftUI counterpart (move, line,
/// horizontal, vertical, cubic, quadratic, arc and close, absolute and relative), so a chart the
/// engine learns to draw with curves needs no change here. Data that does not parse as one of
/// those, or that is cut short, is not drawn at all: half a series would read as a different one.
///
/// ```swift
/// let path = ScenePathData.path("M 56.00 308.00 L 620.00 308.00")
/// ```
public enum ScenePathData {
    /// The path `data` describes, or `nil` when it is not path data this reader understands.
    public static func path(_ data: String) -> Path? {
        var reader = Reader(Array(data.unicodeScalars))
        var builder = Builder()
        while let command = reader.nextCommand() {
            guard builder.apply(command, reader: &reader) else {
                return nil
            }
        }
        return reader.isAtEnd ? builder.path : nil
    }

    /// The scanner over the data's characters.
    fileprivate struct Reader {
        private let scalars: [Unicode.Scalar]
        private var index = 0

        init(_ scalars: [Unicode.Scalar]) {
            self.scalars = scalars
        }

        var isAtEnd: Bool {
            var probe = self
            probe.skipSeparators()
            return probe.index >= scalars.count
        }

        mutating func skipSeparators() {
            while index < scalars.count, Self.isSeparator(scalars[index]) {
                index += 1
            }
        }

        /// The next command letter, or `nil` at the end or at something that is not one.
        mutating func nextCommand() -> Character? {
            skipSeparators()
            guard index < scalars.count, scalars[index].properties.isAlphabetic else {
                return nil
            }
            defer { index += 1 }
            return Character(scalars[index])
        }

        /// Whether a number comes next, so an implicit repetition of the command can run.
        mutating func hasNumber() -> Bool {
            skipSeparators()
            guard index < scalars.count else {
                return false
            }
            let scalar = scalars[index]
            return Self.isDigit(scalar) || scalar == "-" || scalar == "+" || scalar == "."
        }

        mutating func number() -> Double? {
            skipSeparators()
            let start = index
            if index < scalars.count, scalars[index] == "-" || scalars[index] == "+" {
                index += 1
            }
            var sawDigit = false
            while index < scalars.count, Self.isDigit(scalars[index]) {
                index += 1
                sawDigit = true
            }
            if index < scalars.count, scalars[index] == "." {
                index += 1
                while index < scalars.count, Self.isDigit(scalars[index]) {
                    index += 1
                    sawDigit = true
                }
            }
            guard sawDigit else {
                index = start
                return nil
            }
            if index < scalars.count, scalars[index] == "e" || scalars[index] == "E" {
                let exponent = index
                index += 1
                if index < scalars.count, scalars[index] == "-" || scalars[index] == "+" {
                    index += 1
                }
                guard index < scalars.count, Self.isDigit(scalars[index]) else {
                    index = exponent
                    return Double(String(String.UnicodeScalarView(scalars[start..<index])))
                }
                while index < scalars.count, Self.isDigit(scalars[index]) {
                    index += 1
                }
            }
            return Double(String(String.UnicodeScalarView(scalars[start..<index])))
        }

        /// An arc flag: one `0` or `1`, which the grammar lets run into the next number.
        mutating func flag() -> Bool? {
            skipSeparators()
            guard index < scalars.count, scalars[index] == "0" || scalars[index] == "1" else {
                return nil
            }
            defer { index += 1 }
            return scalars[index] == "1"
        }

        mutating func point() -> CGPoint? {
            guard let across = number(), let down = number() else {
                return nil
            }
            return CGPoint(x: across, y: down)
        }

        private static func isSeparator(_ scalar: Unicode.Scalar) -> Bool {
            scalar == "," || scalar.properties.isWhitespace
        }

        private static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
            scalar.value >= 0x30 && scalar.value <= 0x39
        }
    }

    /// The pen: the path so far, the current point and the start of the current sub-path.
    fileprivate struct Builder {
        var path = Path()
        private var current = CGPoint.zero
        private var start = CGPoint.zero

        /// Draws the command and every implicit repetition of it; `false` when its numbers are missing.
        mutating func apply(_ command: Character, reader: inout Reader) -> Bool {
            let isRelative = command.isLowercase
            switch command.lowercased() {
            case "z":
                path.closeSubpath()
                current = start
                return true
            case "m", "l", "h", "v", "c", "q", "a":
                return repeating(command.lowercased(), isRelative: isRelative, reader: &reader)
            default:
                return false
            }
        }

        private mutating func repeating(_ command: String, isRelative: Bool, reader: inout Reader) -> Bool {
            var kind = command
            repeat {
                guard drawOne(kind, isRelative: isRelative, reader: &reader) else {
                    return false
                }
                // Further pairs after a move are lines, as the grammar says.
                if kind == "m" {
                    kind = "l"
                }
            } while reader.hasNumber()
            return true
        }

        private mutating func drawOne(_ command: String, isRelative: Bool, reader: inout Reader) -> Bool {
            let origin = isRelative ? current : .zero
            switch command {
            case "m", "l":
                return drawMoveOrLine(isMove: command == "m", origin: origin, reader: &reader)
            case "h", "v":
                return drawAxisLine(isHorizontal: command == "h", origin: origin, reader: &reader)
            case "c", "q":
                return drawCurve(isCubic: command == "c", origin: origin, reader: &reader)
            default:
                return drawArc(isRelative: isRelative, reader: &reader)
            }
        }

        private mutating func drawMoveOrLine(isMove: Bool, origin: CGPoint, reader: inout Reader) -> Bool {
            guard let point = reader.point() else {
                return false
            }
            let target = origin.offset(by: point)
            if isMove {
                path.move(to: target)
                start = target
            } else {
                path.addLine(to: target)
            }
            current = target
            return true
        }

        private mutating func drawAxisLine(isHorizontal: Bool, origin: CGPoint, reader: inout Reader) -> Bool {
            guard let distance = reader.number() else {
                return false
            }
            current =
                isHorizontal
                ? CGPoint(x: origin.x + distance, y: current.y) : CGPoint(x: current.x, y: origin.y + distance)
            path.addLine(to: current)
            return true
        }

        private mutating func drawCurve(isCubic: Bool, origin: CGPoint, reader: inout Reader) -> Bool {
            guard let first = reader.point(), let second = reader.point() else {
                return false
            }
            if isCubic {
                guard let end = reader.point() else {
                    return false
                }
                path.addCurve(
                    to: origin.offset(by: end), control1: origin.offset(by: first), control2: origin.offset(by: second))
                current = origin.offset(by: end)
            } else {
                path.addQuadCurve(to: origin.offset(by: second), control: origin.offset(by: first))
                current = origin.offset(by: second)
            }
            return true
        }

        private mutating func drawArc(isRelative: Bool, reader: inout Reader) -> Bool {
            guard let radiusX = reader.number(), let radiusY = reader.number(), let rotation = reader.number(),
                let isLarge = reader.flag(), let isSweep = reader.flag(), let end = reader.point()
            else {
                return false
            }
            let origin = isRelative ? current : .zero
            let target = origin.offset(by: end)
            path.addArc(
                from: current, to: target,
                arc: SVGArc(radiusX: radiusX, radiusY: radiusY, rotation: rotation, isLarge: isLarge, isSweep: isSweep))
            current = target
            return true
        }
    }
}

extension CGPoint {
    fileprivate func offset(by delta: CGPoint) -> CGPoint {
        CGPoint(x: x + delta.x, y: y + delta.y)
    }
}
