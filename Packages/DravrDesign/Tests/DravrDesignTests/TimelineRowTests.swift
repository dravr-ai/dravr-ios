// ABOUTME: Tests a timeline item the person can act on, and a day's headline under its symbol, as the Today sheet draws them.
// ABOUTME: Each keeps a touch target's height, fits a phone's width, and keeps its symbol beside its title at every text size.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

@MainActor
@Suite("Timeline items and day headlines")
struct TimelineRowTests {
    private static let phoneWidth: CGFloat = 390
    private static let restSymbol = "sofa.fill"

    init() throws {
        try BorealFonts.register()
    }

    @Test("an item with an action is a touch target high and holds a phone's width")
    func actionableRow() throws {
        let item = try measure(
            TimelineRow(
                "Answer today's check-in", time: "08:00", state: .upcoming,
                accessibilityLabel: "Answer today's check-in"
            ) {}, offering: Self.phoneWidth)
        #expect(item.height >= ComponentMetrics.minimumHitTarget)
        #expect(item.width <= Self.phoneWidth)
    }

    @Test("an item with an action is as tall as the same item without one")
    func actionKeepsHeight() throws {
        let still = try measure(
            TimelineRow("Check-in answered", time: "08:12", accessibilityLabel: "Check-in answered"),
            width: Self.phoneWidth)
        let tappable = try measure(
            TimelineRow(
                "Check-in answered", time: "08:12", accessibilityLabel: "Check-in answered",
                accessibilityHint: "Edit your check-in answer"
            ) {}, width: Self.phoneWidth)
        #expect(tappable.height == still.height)
    }

    @Test("a headline's symbol sits beside its title, not above it")
    func headlineSymbolBeside() throws {
        let bare = try measure(SessionSection(title: "Rest", showsLeadingRule: false), width: Self.phoneWidth)
        let headline = try measure(
            SessionSection(title: "Rest", symbol: Self.restSymbol, showsLeadingRule: false), width: Self.phoneWidth)
        let title = try measure(Text(verbatim: "Rest").borealText(.title2))
        #expect(headline.height < bare.height + title.height)
    }

    // The text styles keep one size on the Mac whatever the Dynamic Type size, so the layouts that
    // switch on it are measured on the simulator.
    #if os(iOS)
        private static let largest = DynamicTypeSize.accessibility5

        @Test("at the largest text size an item with an action still holds a phone's width")
        func actionableRowLargest() throws {
            let item = try measure(
                TimelineRow(
                    "Answer today's check-in", time: "08:00", state: .upcoming,
                    accessibilityLabel: "Answer today's check-in"
                ) {}
                .environment(\.dynamicTypeSize, Self.largest), offering: Self.phoneWidth)
            #expect(item.width <= Self.phoneWidth)
        }

        @Test("at the largest text size a headline's symbol still sits beside its title")
        func headlineLargest() throws {
            let bare = try measure(
                SessionSection(title: "Rest", showsLeadingRule: false).environment(\.dynamicTypeSize, Self.largest),
                width: Self.phoneWidth)
            let headline = try measure(
                SessionSection(title: "Rest", symbol: Self.restSymbol, showsLeadingRule: false)
                    .environment(\.dynamicTypeSize, Self.largest), width: Self.phoneWidth)
            let title = try measure(
                Text(verbatim: "Rest").borealText(.title2).environment(\.dynamicTypeSize, Self.largest))
            #expect(headline.height < bare.height + title.height)
        }
    #endif
}
