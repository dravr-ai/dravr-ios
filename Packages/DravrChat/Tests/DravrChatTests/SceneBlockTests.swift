// ABOUTME: The scene blocks of a reply read from what photograveur resolves: charts, a table, and the plan card among them.
// ABOUTME: A block that does not parse costs that block only; the array keeps its positions, which the prose points at.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrPlan
import Foundation
import Testing

@testable import DravrChat

@Suite("A reply's scene blocks")
struct SceneBlockTests {
    @Test("a line chart keeps its view box, its two series, and every node the engine drew")
    func lineChart() throws {
        guard case .chart(let scene) = try Fixture.loadTrend.decode(RenderBlock.self) else {
            Issue.record("the load trend is not a chart")
            return
        }
        #expect(scene.viewBox == ChartScene.ViewBox(width: 640, height: 360))
        #expect(scene.title == "Charge sur six semaines")
        #expect(scene.sourceTool == "analyze_training_load")
        #expect(scene.attribution == nil)
        #expect(
            scene.legend == [
                SceneLegendEntry(label: "CTL", color: .activity), SceneLegendEntry(label: "ATL", color: .recovery),
            ])
        #expect(scene.summary == "Charge sur six semaines")
        let kinds = Set(scene.nodes.map(Self.kind))
        #expect(kinds == ["line", "text", "path"])
    }

    @Test("every captured chart reads whole: no node is unsupported and every path parses")
    func everyChartReads() throws {
        let fixtures: [Fixture] = [.loadTrend, .weeklyVolume, .gapAndRecovery, .fourSeries, .longLabels]
        for fixture in fixtures {
            guard case .chart(let scene) = try fixture.decode(RenderBlock.self) else {
                Issue.record("\(fixture) is not a chart")
                continue
            }
            #expect(!scene.nodes.isEmpty, "\(fixture)")
            for node in scene.nodes {
                switch node {
                case .unsupported:
                    Issue.record("\(fixture) holds a node this build does not draw")
                case .path(let path):
                    #expect(ScenePathData.path(path.data) != nil, "\(fixture): \(path.data)")
                case .region(let region):
                    #expect(ScenePathData.path(region.data) != nil, "\(fixture): \(region.data)")
                default:
                    break
                }
            }
        }
    }

    @Test("a bar chart is drawn with rectangles; an area chart with regions that close")
    func barsAndAreas() throws {
        guard case .chart(let bars) = try Fixture.weeklyVolume.decode(RenderBlock.self),
            case .chart(let area) = try Fixture.gapAndRecovery.decode(RenderBlock.self)
        else {
            Issue.record("the captures are not charts")
            return
        }
        #expect(bars.nodes.contains { if case .rect = $0 { true } else { false } })
        #expect(area.nodes.contains { if case .region = $0 { true } else { false } })
        #expect(area.legend == [SceneLegendEntry(label: "Sommeil", color: .recovery)])
    }

    @Test("a table keeps its formatted cells, its alignments and the dash of a missing one")
    func table() throws {
        guard case .table(let table) = try Fixture.sessionTable.decode(RenderBlock.self) else {
            Issue.record("the session table is not a table")
            return
        }
        #expect(table.columns == ["Séance", "Distance", "D+", "Allure"])
        #expect(table.rows.count == 3)
        #expect(table.rows[2] == ["Récupération", "8", "—", "6:30"])
        #expect(table.alignments == [.left, .right, .right, .left])
        #expect(table.title == "Dernières séances")
        #expect(table.spokenRow(0) == "Séance Sortie longue, Distance 24.5, D+ 620, Allure 5:12")
        #expect(table.spokenRow(9).isEmpty)
    }

    @Test("a history row's scene blocks keep their order, and the plan card is read from among them")
    func historyRow() throws {
        let row = try Fixture.sceneMessage.decode(ChatMessage.self)
        let blocks = RenderBlock.blocks(in: row.sceneBlocks)
        #expect(blocks.count == 3)
        guard case .chart = blocks[0], case .table = blocks[1], case .workoutPlan(let plan) = blocks[2] else {
            Issue.record("the row's blocks are not a chart, a table and a plan")
            return
        }
        #expect(plan.goalRace.name == "Parkrun PB")
        #expect(row.content.contains("⟦viz:1⟧"))
    }

    @Test("the plan card keeps its season, its phases, its sessions' steps and the marks on them")
    func planCard() throws {
        guard case .workoutPlan(let plan, let subject, let draft) = try Fixture.planCardBlock.decode(ReplyBlock.self)
        else {
            Issue.record("the capture is not a workout plan block")
            return
        }
        #expect(subject == nil)
        #expect(draft == nil)
        #expect(plan.phases.map(\.kind) == [.build, .taper])
        #expect(plan.currentPhase?.hardSessionsMax == 2)
        #expect(plan.weeksDeferred == 4)
        let threshold = try #require(plan.weeks.first?.days.first)
        #expect(threshold.steps.count == 4)
        #expect(threshold.evidence?.kind == .transposed)
        #expect(plan.weeks.first?.days[3].isOutsideEvidence == true)
        #expect(plan.weeks.first?.days[4].fuelingWithheld != nil)
    }

    @Test("a streamed scene block and plan block decode as the history row's do")
    func streamedBlocks() async throws {
        let blocks = try await capturedEvents(.sceneStream).compactMap { event -> ReplyBlock? in
            if case .block(let block) = event { block } else { nil }
        }
        #expect(blocks.count == 3)
        guard case .scene(let scenes) = blocks[1], case .workoutPlan(let plan, _, _) = blocks[2] else {
            Issue.record("the stream does not carry a scene block then a plan block")
            return
        }
        let row = try Fixture.sceneMessage.decode(ChatMessage.self)
        #expect(scenes == Array(RenderBlock.blocks(in: row.sceneBlocks).prefix(2)))
        #expect(RenderBlock.blocks(in: row.sceneBlocks).last == .workoutPlan(plan))
    }

    @Test("a block that does not parse costs that block, and its siblings keep their positions")
    func lenient() {
        let json = """
            [{"kind":"table","columns":["A"],"rows":[["1"]],"alignments":["right"],"title":null,"source_tool":"t"},
             {"kind":"chart","view_box":{"width":"wide"}},
             {"kind":"route","source_tool":"compose_route"},
             {"kind":"workout_plan","plan":{"goal_race":null}},
             {"nokind":true}]
            """
        let blocks = RenderBlock.blocks(in: json)
        #expect(blocks.count == 5)
        #expect(blocks[0].isDrawn)
        #expect(blocks[1] == .unsupported(kind: "malformed"))
        #expect(blocks[2] == .unsupported(kind: "malformed"))
        #expect(blocks[3] == .unsupported(kind: "malformed"))
        #expect(blocks[4] == .unsupported(kind: "malformed"))
    }

    @Test("text that is not an array of blocks is no blocks", arguments: [nil, "", "not json", "{}", "[1, 2]"])
    func notBlocks(_ text: String?) {
        #expect(RenderBlock.blocks(in: text).allSatisfy { !$0.isDrawn })
    }

    @Test("a primitive, a colour or an anchor this build does not know degrades instead of failing")
    func unknownVocabulary() throws {
        let json = """
            {"kind":"chart","view_box":{"width":10,"height":10},"legend":[{"label":"X","color":"ultraviolet"}],
             "nodes":[{"node":"spiral"},
                      {"node":"text","x":1,"y":2,"content":"t","anchor":"top","baseline":"ideographic",
                       "role":"headline","color":"ultraviolet"}],
             "title":null,"source_tool":"t"}
            """
        guard case .chart(let scene) = RenderBlock.blocks(in: "[\(json)]").first else {
            Issue.record("the chart did not decode")
            return
        }
        #expect(scene.legend == [SceneLegendEntry(label: "X", color: .label)])
        #expect(
            scene.nodes == [
                .unsupported(node: "spiral"),
                .text(
                    SceneText(
                        anchorPoint: SceneCoordinate(horizontal: 1, vertical: 2), content: "t", anchor: .start,
                        baseline: .alphabetic, role: .axisTick, color: .label)),
            ])
    }

    private static func kind(_ node: SceneNode) -> String {
        switch node {
        case .path: "path"
        case .region: "region"
        case .rect: "rect"
        case .line: "line"
        case .text: "text"
        case .unsupported: "unsupported"
        }
    }
}
