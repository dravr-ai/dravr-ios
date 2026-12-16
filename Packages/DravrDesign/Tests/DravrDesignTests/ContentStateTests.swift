// ABOUTME: Tests that a screen's empty or failure state keeps to the room it is given however long its message.
// ABOUTME: Content taller than the screen scrolls, so its button is never past the bottom edge with no way to reach it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

@MainActor
@Suite("Content state")
struct ContentStateTests {
    /// The room a sheet leaves its content on a phone.
    private static let room = CGSize(width: 390, height: 700)
    private static let short = "Check your connection and try again."
    /// Taller than the room by its length alone: the Mac draws every text size as the ordinary one.
    private static let long = String(repeating: "Sign in again with the box ticked. ", count: 80)

    /// How far the ink may sit off the middle: a glyph does not fill its line to the point.
    private static let centring = 6

    init() throws {
        try BorealFonts.register()
    }

    private func state(_ message: String) -> some View {
        ContentState(.failure, symbol: "wifi.slash", title: "Sign-in failed", message: message) {
            Button {
            } label: {
                Text(verbatim: "Retry")
            }
        }
    }

    @Test("a state fills the room it is given and no more, with a message that fits and one that does not")
    func keepsToItsRoom() throws {
        // The long message has to overflow the room, or the case below tests nothing.
        try #require(try measure(state(Self.long), offering: Self.room.width).height > Self.room.height)
        for message in [Self.short, Self.long] {
            let drawn = try measure(state(message), offering: Self.room.width, height: Self.room.height)
            #expect(drawn == Self.room)
        }
    }

    #if !os(watchOS)
        @Test("a state that fits is drawn in the middle of its room")
        func centredWhileItFits() throws {
            let renderer = ImageRenderer(content: state(Self.short))
            renderer.proposedSize = ProposedViewSize(Self.room)
            let drawing = try Drawing(of: renderer)
            let ink = try #require(drawing.inkedRows)
            let below = drawing.height - 1 - ink.upperBound
            #expect(abs(ink.lowerBound - below) <= Self.centring, "\(ink.lowerBound) above, \(below) below")
        }
    #endif
}
