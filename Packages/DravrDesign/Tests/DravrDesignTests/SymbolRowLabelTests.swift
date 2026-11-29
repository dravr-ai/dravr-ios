// ABOUTME: Lays out a settings row's label: a value beside the title when it fits, under it in its column when not.
// ABOUTME: Pins the placement rule itself and the rows it produces at a phone's width.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

@MainActor
@Suite("Symbol row label")
struct SymbolRowLabelTests {
    private static let phoneWidth: CGFloat = 390
    private static let layout = TrailingOrBelow(spacing: 8, lineSpacing: 4)

    init() throws {
        try BorealFonts.register()
    }

    @Test("a value that fits sits at the trailing edge, on the title's line")
    func valueBeside() {
        let placement = Self.layout.placement(
            in: 300, firstIdeal: CGSize(width: 100, height: 22), secondIdeal: CGSize(width: 60, height: 20),
            firstIn: { _ in CGSize(width: 100, height: 22) }, secondIn: { _ in CGSize(width: 60, height: 20) })
        #expect(placement.second.maxX == 300)
        #expect(placement.second.midY == placement.first.midY)
        #expect(placement.size == CGSize(width: 300, height: 22))
    }

    @Test("a value too long for the line goes under the title, starting where the title starts")
    func valueBelow() {
        let placement = Self.layout.placement(
            in: 200, firstIdeal: CGSize(width: 120, height: 22), secondIdeal: CGSize(width: 150, height: 20),
            firstIn: { _ in CGSize(width: 120, height: 22) }, secondIn: { _ in CGSize(width: 150, height: 40) })
        #expect(placement.second.minX == placement.first.minX)
        #expect(placement.second.minY == placement.first.maxY + 4)
        #expect(placement.size == CGSize(width: 200, height: 22 + 4 + 40))
    }

    @Test("a row whose value cannot sit beside its title grows a line and still fits the phone")
    func rowWraps() throws {
        let short = try measure(SymbolRowLabel("Check-in", symbol: "sun.max", value: "Daily"), width: Self.phoneWidth)
        let long = try measure(
            SymbolRowLabel(
                "Morning brief", symbol: "sunrise",
                value: "Paused until your coach turns it back on for the season"),
            offering: Self.phoneWidth)
        #expect(long.height > short.height)
        #expect(long.width <= Self.phoneWidth)
    }

    @Test("an empty value or detail draws no line")
    func emptyParts() throws {
        let bare = try measure(SymbolRowLabel("Notifications", symbol: "bell"), width: Self.phoneWidth)
        let empty = try measure(
            SymbolRowLabel("Notifications", symbol: "bell", value: "", detail: ""), width: Self.phoneWidth)
        #expect(empty.height == bare.height)
    }
}
