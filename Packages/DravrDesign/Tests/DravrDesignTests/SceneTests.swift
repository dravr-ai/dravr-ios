// ABOUTME: Reads SVG path data into paths and lays the chart and table cards out at a phone's width.
// ABOUTME: Path data is quoted from what the engine writes; a path it cannot read must come back nil, never half drawn.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

@Suite("SVG path data")
struct ScenePathDataTests {
    private func bounds(_ data: String) throws -> CGRect {
        try #require(ScenePathData.path(data)).boundingRect
    }

    @Test("a series is a move then lines, in scene units")
    func series() throws {
        let box = try bounds("M 56.00 308.00 L 120.50 100.25 L 620.00 200.00")
        #expect(box == CGRect(x: 56, y: 100.25, width: 564, height: 207.75))
    }

    @Test("an area closes back to its start, and a close lets a relative move start from the sub-path's start")
    func closedArea() throws {
        let path = try #require(ScenePathData.path("M 10 20 L 10 5 L 30 5 L 30 20 Z m 5 5 l 2 0"))
        #expect(path.boundingRect == CGRect(x: 10, y: 5, width: 20, height: 20))
        #expect(path.currentPoint == CGPoint(x: 17, y: 25))
    }

    @Test("a dot is two half-turn arcs: the circle the route scene draws")
    func dot() throws {
        let box = try bounds("M 98.00 50.00 a 4 4 0 1 0 8 0 a 4 4 0 1 0 -8 0 Z")
        #expect(abs(box.minX - 98) < 0.001 && abs(box.maxX - 106) < 0.001)
        #expect(abs(box.minY - 46) < 0.001 && abs(box.maxY - 54) < 0.001)
    }

    @Test("an arc whose radius is too small for its endpoints grows until it spans them")
    func growingRadius() throws {
        let box = try bounds("M 0 0 A 1 1 0 0 1 10 0")
        #expect(abs(box.width - 10) < 0.001)
        #expect(abs(box.height - 5) < 0.001)
    }

    @Test("a zero radius is a line, and equal endpoints draw nothing")
    func degenerateArcs() throws {
        #expect(try bounds("M 0 0 A 0 5 0 0 1 10 10") == CGRect(x: 0, y: 0, width: 10, height: 10))
        #expect(try bounds("M 3 3 A 5 5 0 0 1 3 3") == CGRect(x: 3, y: 3, width: 0, height: 0))
    }

    @Test("horizontal, vertical, cubic and quadratic commands move the pen as SVG says")
    func otherCommands() throws {
        let path = try #require(ScenePathData.path("M 0 0 H 10 v 5 C 10 10 5 10 0 5 q 0 -5 0 -5"))
        #expect(path.currentPoint == CGPoint(x: 0, y: 0))
        #expect(path.boundingRect.maxX == 10)
    }

    @Test("numbers may run together, repeat a command and carry an exponent; arc flags may touch the next number")
    func tokens() throws {
        #expect(try bounds("M0,0L1-2 3.5.5") == CGRect(x: 0, y: -2, width: 3.5, height: 2.5))
        #expect(try bounds("M 1e1 0 L 2E1 5") == CGRect(x: 10, y: 0, width: 10, height: 5))
        #expect(abs(try bounds("M 98 50 a4 4 0 1008 0").width - 8) < 0.001)
    }

    @Test(
        "data this reader cannot read is no path at all",
        arguments: ["M 1", "X 3 4", "M 1 2 L", "M 1 2 S 3 4 5 6", "L"])
    func unreadable(_ data: String) {
        #expect(ScenePathData.path(data) == nil)
    }

    @Test("empty data is the empty path")
    func empty() throws {
        #expect(try #require(ScenePathData.path("")).isEmpty)
    }
}

@MainActor
@Suite("Charts and tables, laid out")
struct SceneLayoutTests {
    private static let phoneWidth: CGFloat = 390

    init() throws {
        try BorealFonts.register()
    }

    @Test("a chart keeps the scene's aspect ratio inside its card and fits the phone's width")
    func chartFits() throws {
        let size = try measure(
            SceneChartView(ComponentSamples.loadTrendScene, spokenLabel: "Chart"), offering: Self.phoneWidth)
        #expect(size.width <= Self.phoneWidth)
        // The drawing is 640 : 360, so at the card's inner width it is that tall; the card adds a
        // caption, an attribution, a legend and its padding around it.
        let drawing = (Self.phoneWidth - 2 * BorealTokens.Spacing.smPlus) * 360 / 640
        #expect(size.height > drawing)
    }

    @Test("a chart with no caption, attribution or legend is the drawing and its padding")
    func bareChart() throws {
        let bare = ChartScene(
            viewBox: ChartScene.ViewBox(width: 640, height: 360), nodes: [], legend: [], title: nil, sourceTool: "t",
            attribution: nil)
        let size = try measure(SceneChartView(bare, spokenLabel: "Chart"), offering: Self.phoneWidth)
        let inner = Self.phoneWidth - 2 * BorealTokens.Spacing.smPlus
        #expect(abs(size.height - (inner * 360 / 640 + 2 * BorealTokens.Spacing.smPlus)) < 1)
    }

    @Test("a scene with an empty view box still draws a card")
    func emptyViewBox() throws {
        let flat = ChartScene(
            viewBox: ChartScene.ViewBox(width: 0, height: 0), nodes: [], legend: [], title: "Empty", sourceTool: "t",
            attribution: nil)
        let size = try measure(SceneChartView(flat, spokenLabel: "Chart"), offering: Self.phoneWidth)
        #expect(size.width <= Self.phoneWidth)
    }

    @Test("a table fits the phone's width: wider columns scroll inside the card instead of widening it")
    func tableFits() throws {
        let size = try measure(SceneTableView(ComponentSamples.sessionsTable), offering: Self.phoneWidth)
        #expect(size.width <= Self.phoneWidth)
    }

    @Test("a table's rows are as many as the server sent, its header aside")
    func tableRows() throws {
        let one = SceneTable(
            columns: ["A"], rows: [["1"]], alignments: [.right], title: nil, sourceTool: "t", attribution: nil)
        let three = SceneTable(
            columns: ["A"], rows: [["1"], ["2"], ["3"]], alignments: [.right], title: nil, sourceTool: "t",
            attribution: nil)
        let short = try measure(SceneTableView(one), width: Self.phoneWidth)
        let tall = try measure(SceneTableView(three), width: Self.phoneWidth)
        #expect(tall.height > short.height)
    }

    // The text styles keep one size on the Mac whatever the Dynamic Type size, so the layouts that
    // switch on it are measured on the simulator.
    #if os(iOS)
        private static let largest = DynamicTypeSize.accessibility5

        @Test("a table restacks each row at the accessibility sizes, taller than its grid and still in the width")
        func tableRestacks() throws {
            let grid = try measure(SceneTableView(ComponentSamples.sessionsTable), width: Self.phoneWidth)
            let stacked = try measure(
                SceneTableView(ComponentSamples.sessionsTable).environment(\.dynamicTypeSize, Self.largest),
                offering: Self.phoneWidth)
            #expect(stacked.height > grid.height)
            #expect(stacked.width <= Self.phoneWidth)
        }

        @Test("a chart's caption and legend wrap at the accessibility sizes, inside the width")
        func chartWraps() throws {
            let size = try measure(
                SceneChartView(ComponentSamples.loadTrendScene, spokenLabel: "Chart")
                    .environment(\.dynamicTypeSize, Self.largest), offering: Self.phoneWidth)
            #expect(size.width <= Self.phoneWidth)
        }
    #endif
}
