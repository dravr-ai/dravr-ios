// ABOUTME: Draws a pinned foot and reads its pixels: the room around its button is the opaque Boreal surface.
// ABOUTME: A foot that lost its background would let the body's text show through there, and fails here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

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
#endif
