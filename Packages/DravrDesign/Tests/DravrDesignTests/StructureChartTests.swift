// ABOUTME: Tests where the structure chart puts its bars, how tall it draws at each text size, and how a noted timeline row stands.
// ABOUTME: The bars are plain values, so the geometry is checked without drawing anything.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

@MainActor
@Suite("Structure chart")
struct StructureChartTests {
    private static let size = CGSize(width: 350, height: 56)
    private static let gap: CGFloat = 3

    private static let intervals = ComponentSamples.structureBars

    init() throws {
        try BorealFonts.register()
    }

    @Test("bars share the width the gaps leave, each as wide as it lasts, and end at the edge")
    func widths() throws {
        let frames = StructureChart.frames(of: Self.intervals, in: Self.size, gap: Self.gap)
        #expect(frames.count == Self.intervals.count)
        let room = Self.size.width - Self.gap * CGFloat(Self.intervals.count - 1)
        let total = CGFloat(Self.intervals.reduce(0) { $0 + $1.seconds })
        for (frame, bar) in zip(frames, Self.intervals) {
            #expect(abs(frame.rect.width - room * CGFloat(bar.seconds) / total) < 0.0001)
        }
        let last = try #require(frames.last)
        #expect(abs(last.rect.maxX - Self.size.width) < 0.0001)
        #expect(frames.first?.rect.minX == 0)
    }

    @Test("work fills the height and ease sits low on the same baseline")
    func heights() throws {
        let frames = StructureChart.frames(of: Self.intervals, in: Self.size, gap: Self.gap)
        for frame in frames {
            #expect(frame.rect.maxY == Self.size.height)
            #expect(
                frame.rect.height
                    == (frame.isWork ? Self.size.height : Self.size.height * ComponentMetrics.structureEaseShare))
        }
        #expect(frames.filter(\.isWork).count == 3)
    }

    @Test("a bar with no length and a chart with none draw nothing")
    func empty() {
        #expect(StructureChart.frames(of: [], in: Self.size, gap: Self.gap).isEmpty)
        #expect(StructureChart.frames(of: [.init(seconds: 0, isWork: true)], in: Self.size, gap: Self.gap).isEmpty)
        let mixed = StructureChart.frames(
            of: [.init(seconds: 0, isWork: true), .init(seconds: 60, isWork: true)], in: Self.size, gap: Self.gap)
        #expect(mixed.count == 1)
        #expect(mixed.first?.rect.width == Self.size.width)
    }

    @Test("the chart is as tall as its metric at the default size")
    func chartHeight() throws {
        let chart = StructureChart(bars: Self.intervals, accessibilityLabel: "Structure")
        #expect(try measure(chart, width: 390).height == ComponentMetrics.structureChartHeight)
    }

    @Test("a noted timeline row is a touch target high")
    func notedRow() throws {
        let row = TimelineRow("Check-in", time: "08:00", state: .noted, accessibilityLabel: "Check-in")
        #expect(try measure(row, width: 390).height >= ComponentMetrics.minimumHitTarget)
    }

    // The text styles keep one size on the Mac whatever the Dynamic Type size, so what grows with
    // them is measured on the simulator.
    #if os(iOS)
        @Test("the chart grows with the text, and a noted row puts its time under its text")
        func accessibilitySizes() throws {
            let chart = StructureChart(bars: Self.intervals, accessibilityLabel: "Structure")
            let normal = try measure(chart, width: 390)
            let large = try measure(chart.environment(\.dynamicTypeSize, .accessibility3), width: 390)
            #expect(large.height > normal.height)

            let row = TimelineRow("Check-in", time: "08:00", state: .noted, accessibilityLabel: "Check-in")
            let flat = try measure(row, width: 390)
            let stacked = try measure(row.environment(\.dynamicTypeSize, .accessibility3), width: 390)
            #expect(stacked.height > flat.height)
        }
    #endif
}
