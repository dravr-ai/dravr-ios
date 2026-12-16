// ABOUTME: Test helper that draws a view once into pixels a test can read, in bytes it owns.
// ABOUTME: Shared by the suites that check what is drawn and where, beside the sizes RenderMeasure gives.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import CoreGraphics
import SwiftUI
import Testing

@testable import DravrDesign

#if !os(watchOS)
    /// A view drawn once, at one pixel a point, into 8-bit sRGB bytes this value owns.
    @MainActor
    struct Drawing {
        private static let bytesPerPixel = 4
        private static let opaque: UInt8 = 255

        let width: Int
        let height: Int
        private let bytes: [UInt8]

        /// The rows holding any ink, from the first to the last; nil for a blank drawing.
        var inkedRows: ClosedRange<Int>? {
            let inked = (0..<height).filter { row in
                (0..<width).contains { bytes[(row * width + $0) * Self.bytesPerPixel + 3] != 0 }
            }
            guard let first = inked.first, let last = inked.last else { return nil }
            return first...last
        }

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
