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
            let image = try #require(renderer.cgImage)
            let surface = try #require(ResolvedColor.named("surface", dark: scheme == .dark))

            let columns = [1, image.width - 2]
            let rows = [1, image.height / 2, image.height - 2]
            for point in columns.flatMap({ column in rows.map { CGPoint(x: column, y: $0) } }) {
                let pixel = try Self.pixel(of: image, at: point)
                #expect(
                    abs(pixel.red - surface.red) <= Self.tolerance
                        && abs(pixel.green - surface.green) <= Self.tolerance
                        && abs(pixel.blue - surface.blue) <= Self.tolerance,
                    "\(point) is \(pixel), not the surface \(surface)")
            }
        }

        /// The colour of the pixel of `image` at `point`, in 8-bit sRGB. The foot is drawn over an
        /// opaque ink, so every pixel is opaque.
        private static func pixel(of image: CGImage, at point: CGPoint) throws -> ResolvedColor {
            let area = CGRect(origin: .zero, size: CGSize(width: 1, height: 1))
            let cropped = try #require(image.cropping(to: area.offsetBy(dx: point.x, dy: point.y)))
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            let context = try #require(
                CGContext(
                    data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            context.draw(cropped, in: area)
            let bytes = try #require(context.data).bindMemory(to: UInt8.self, capacity: 4)
            return ResolvedColor(
                red: Int(bytes[0]), green: Int(bytes[1]), blue: Int(bytes[2]), alphaThousandths: 1000)
        }
    }
#endif
