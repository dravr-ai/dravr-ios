// ABOUTME: Sample charts and tables for the Xcode previews and for the tests that draw them.
// ABOUTME: DEBUG-only; the geometry is a small scene in the engine's own vocabulary, the words are a captured reply's.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

#if DEBUG
    import SwiftUI

    extension ComponentSamples {
        /// A line chart of two series on a time axis: a grid line, a tick, two series and a title,
        /// laid out in the 640 x 360 scene units the engine uses.
        static let loadTrendScene = ChartScene(
            viewBox: ChartScene.ViewBox(width: 640, height: 360),
            nodes: [
                .line(
                    SceneLine(
                        start: SceneCoordinate(horizontal: 56, vertical: 308),
                        end: SceneCoordinate(horizontal: 620, vertical: 308), stroke: .grid, width: 1)),
                .line(
                    SceneLine(
                        start: SceneCoordinate(horizontal: 56, vertical: 20),
                        end: SceneCoordinate(horizontal: 56, vertical: 308), stroke: .axis, width: 1)),
                .path(
                    ScenePath(
                        data: "M 56.00 250.00 L 169.00 230.00 L 282.00 190.00 L 395.00 160.00 L 508.00 120.00",
                        stroke: .activity, width: 2.5)),
                .path(
                    ScenePath(
                        data: "M 56.00 190.00 L 169.00 140.00 L 282.00 230.00 L 395.00 90.00 L 508.00 150.00",
                        stroke: .recovery, width: 2.5)),
                .region(
                    SceneRegion(
                        data: "M 56.00 308.00 L 56.00 250.00 L 169.00 230.00 L 169.00 308.00 Z", fill: .activity,
                        opacity: 0.15)),
                .rect(SceneRect(originX: 300, originY: 270, width: 20, height: 38, fill: .nutrition)),
                .text(
                    SceneText(
                        anchorPoint: SceneCoordinate(horizontal: 56, vertical: 324), content: "1 juin",
                        anchor: .middle, baseline: .hanging, role: .axisTick, color: .label)),
                .text(
                    SceneText(
                        anchorPoint: SceneCoordinate(horizontal: 52, vertical: 308), content: "0", anchor: .end,
                        baseline: .middle, role: .axisTick, color: .label)),
                .text(
                    SceneText(
                        anchorPoint: SceneCoordinate(horizontal: 338, vertical: 350), content: "Date",
                        anchor: .middle, baseline: .alphabetic, role: .axisTitle, color: .label)),
            ],
            legend: [
                SceneLegendEntry(label: "CTL", color: .activity), SceneLegendEntry(label: "ATL", color: .recovery),
            ],
            title: "Charge sur six semaines", sourceTool: "analyze_training_load",
            attribution: "Insights derived in part from Garmin device-sourced data")

        /// The captured session table.
        static let sessionsTable = SceneTable(
            columns: ["Séance", "Distance", "D+", "Allure"],
            rows: [
                ["Sortie longue", "24.5", "620", "5:12"], ["Fractionné", "12", "80", "4:05"],
                ["Récupération", "8", "—", "6:30"],
            ],
            alignments: [.left, .right, .right, .left], title: "Dernières séances", sourceTool: "get_activities",
            attribution: nil)

        static var scenes: some View {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.mdMinus) {
                SceneChartView(loadTrendScene, spokenLabel: "Chart: Charge sur six semaines")
                SceneTableView(sessionsTable)
                #if os(iOS)
                    routeCard
                #endif
            }
        }
    }

    #Preview("Scenes") {
        ScrollView { ComponentSamples.scenes.padding() }.background(BorealTokens.Colors.surface)
    }
#endif
