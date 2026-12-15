// ABOUTME: Draws a pinned foot and reads its pixels: the room around its button is the opaque Boreal surface.
// ABOUTME: A foot that lost its background would let the body's text show through there, and fails here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import CoreGraphics
import SwiftUI
import Testing

@testable import DravrDesign

#if !os(watchOS)
    @MainActor
    @Suite("Pinned foot")
    struct PinnedFootTests {
        private static let phoneWidth: CGFloat = 390
        /// What the body is drawn in behind the foot: no Boreal surface is near it.
        private static let bodyInk = Color.red
        /// How far a channel may move through the renderer's colour space.
        private static let tolerance = 2

        @Test(
            "nothing behind the foot shows around a button narrower than it",
            arguments: PinnedFootMargins.allCases, [ColorScheme.light, .dark])
        func opaqueAroundTheButton(margins: PinnedFootMargins, scheme: ColorScheme) throws {
            let foot = PinnedFoot(margins: margins) {
                Button("OK") {}.buttonStyle(BorealPillButtonStyle(.filled))
            }
            let renderer = ImageRenderer(
                content: foot.frame(width: Self.phoneWidth).background(Self.bodyInk).environment(\.colorScheme, scheme))
            let drawing = try Drawing(of: renderer)
            let surface = try #require(ResolvedColor.named("surface", dark: scheme == .dark))

            for column in [1, drawing.width - 2] {
                for row in [1, drawing.height / 2, drawing.height - 2] {
                    // Recorded, not required: the other points tell a blank drawing from one blank pixel.
                    guard let pixel = drawing.pixel(column: column, row: row) else {
                        Issue.record("nothing was drawn at (\(column), \(row))")
                        continue
                    }
                    #expect(
                        abs(pixel.red - surface.red) <= Self.tolerance
                            && abs(pixel.green - surface.green) <= Self.tolerance
                            && abs(pixel.blue - surface.blue) <= Self.tolerance,
                        "(\(column), \(row)) is \(pixel), not the surface \(surface)")
                }
            }
        }
    }

    /// A view drawn once, at one pixel a point, into 8-bit sRGB bytes this value owns.
    @MainActor
    private struct Drawing {
        private static let bytesPerPixel = 4
        private static let opaque: UInt8 = 255

        let width: Int
        let height: Int
        private let bytes: [UInt8]

        /// The colour at a pixel, or nil where no opaque ink was drawn.
        func pixel(column: Int, row: Int) -> ResolvedColor? {
            let start = (row * width + column) * Self.bytesPerPixel
            guard bytes[start + 3] == Self.opaque else { return nil }
            return ResolvedColor(
                red: Int(bytes[start]), green: Int(bytes[start + 1]), blue: Int(bytes[start + 2]),
                alphaThousandths: 1000)
        }
    }

    extension Drawing {
        init(of renderer: ImageRenderer<some View>) throws {
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            var drawn: Self?
            renderer.render { size, draw in
                let width = Int(size.width)
                let height = Int(size.height)
                var bytes = [UInt8](repeating: 0, count: width * height * Self.bytesPerPixel)
                let isDrawn = bytes.withUnsafeMutableBytes { buffer in
                    guard
                        let context = CGContext(
                            data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                            bytesPerRow: width * Self.bytesPerPixel, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                    else { return false }
                    draw(context)
                    context.flush()
                    return true
                }
                if isDrawn {
                    drawn = Self(width: width, height: height, bytes: bytes)
                }
            }
            self = try #require(drawn)
        }
    }
#endif
