// ABOUTME: A route block read from what photograveur resolves: the track, its extent, its series, its climbs, its figures.
// ABOUTME: A track that would draw a wrong map costs that block, never the reply; the figures read in the reader's locale.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import Foundation
import Testing

@testable import DravrChat

@Suite("A reply's route block")
struct RouteBlockTests {
    private static let french = Locale(identifier: "fr_CA")
    private static let american = Locale(identifier: "en_US")

    private func route(_ fixture: Fixture) throws -> RouteScene {
        guard case .route(let scene) = try fixture.decode(RenderBlock.self) else {
            throw Fixture.Missing(name: "\(fixture) is not a route")
        }
        return scene
    }

    /// The loop's JSON with `change` applied to its top-level object, as an array of one block.
    private func loop(changing change: (inout [String: Any]) -> Void) throws -> String {
        var object = try #require(JSONSerialization.jsonObject(with: try Fixture.routeLoop.data()) as? [String: Any])
        change(&object)
        let data = try JSONSerialization.data(withJSONObject: [object])
        return try #require(String(bytes: data, encoding: .utf8))
    }

    @Test("a recorded run keeps its track, its extent, its series and its climbs, as the block carries them")
    func recordedRun() throws {
        let scene = try route(.routeLoop)
        #expect(scene.coordinates.count == 195)
        #expect(scene.coordinates.first == RouteCoordinate(latitude: 45.51506, longitude: -73.58712))
        #expect(
            scene.bounds
                == RouteBounds(
                    minLatitude: 45.49878, maxLatitude: 45.51512, minLongitude: -73.5961, maxLongitude: -73.58306))
        #expect(scene.elevationMeters?.count == 195)
        #expect(scene.distancesMeters?.count == 195)
        #expect(scene.title == "Tour du Mont-Royal")
        #expect(scene.sourceTool == "get_activity_route")
        #expect(!scene.isProposed)
        #expect(scene.climbs.map(\.startIndex) == [0, 90])
        #expect(scene.climbs.map(\.endIndex) == [63, 137])
        #expect(scene.climbs.map(\.grade) == [.category("4"), nil])
        #expect(scene.climbs.map(\.averageGradient) == [7.0, 4.3])
    }

    @Test("a proposed route has no altitude and no climbs, and says it is the coach's")
    func proposedRoute() throws {
        let scene = try route(.routeProposed)
        #expect(scene.isProposed)
        #expect(scene.elevationMeters == nil)
        #expect(scene.elevationRange == nil)
        #expect(scene.climbs.isEmpty)
        #expect(scene.totalDistanceMeters == 6_555)
    }

    @Test("a route is read from a history row's scene blocks among the others")
    func amongBlocks() throws {
        let blocks = RenderBlock.blocks(in: try loop { _ in })
        #expect(blocks.count == 1)
        #expect(blocks[0].isDrawn)
    }

    @Test(
        "a track that would draw a wrong map is no route",
        arguments: [
            "a latitude past the pole", "a longitude past the antimeridian", "a fix of three numbers",
            "a one-fix track", "an extent inside out", "no tool",
        ])
    func refused(_ defect: String) throws {
        let json = try loop { object in
            var coordinates = object["coordinates"] as? [[Double]] ?? []
            switch defect {
            case "a latitude past the pole": coordinates[2] = [145.5041, -73.5872]
            case "a longitude past the antimeridian": coordinates[2] = [45.5041, -273.5872]
            case "a fix of three numbers": coordinates[2] = [45.5041, -73.5872, 12]
            case "a one-fix track": coordinates = [coordinates[0]]
            case "an extent inside out":
                object["bounds"] = [
                    "min_latitude": 46.0, "max_latitude": 45.0, "min_longitude": -74.0, "max_longitude": -73.0,
                ]
            default: object["source_tool"] = nil
            }
            object["coordinates"] = coordinates
        }
        #expect(RenderBlock.blocks(in: json) == [.unsupported(kind: "malformed")], "\(defect)")
    }

    @Test("a series one fix short is dropped, never padded; a climb past the track goes, a one-fix climb keeps its row")
    func misaligned() throws {
        let json = try loop { object in
            object["elevation_meters"] = [1.0, 2.0]
            let past: [String: Any] = ["start_index": 5, "end_index": 999, "avg_gradient": 4.0]
            let single: [String: Any] = ["start_index": 30, "end_index": 30, "avg_gradient": 1.0]
            object["climbs"] = (object["climbs"] as? [[String: Any]] ?? []) + [past, single]
        }
        guard case .route(let scene) = try #require(RenderBlock.blocks(in: json).first) else {
            Issue.record("the route did not decode")
            return
        }
        #expect(scene.elevationMeters == nil)
        #expect(scene.distancesMeters?.count == 195)
        #expect(scene.climbs.count == 3)
        #expect(scene.drawnClimbs.count == 2)
    }

    @Test("the figures read in the locale: kilometres and metres, or miles and feet")
    func figures() throws {
        let scene = try route(.routeLoop)
        let metric = RouteFigures(scene, locale: Self.french)
        let imperial = RouteFigures(scene, locale: Self.american)
        #expect(metric.distance?.hasSuffix("km") == true)
        #expect(imperial.distance?.hasSuffix("mi") == true)
        #expect(metric.elevationLow?.hasSuffix("m") == true)
        #expect(imperial.elevationLow?.hasSuffix("ft") == true)
        #expect(metric.elevationLow?.filter { !$0.isWhitespace } == "76m")
        #expect(metric.elevationHigh?.filter { !$0.isWhitespace } == "229m")
        #expect(metric.climbs.map(\.grade) == [.category("4"), nil])
        #expect(metric.climbs.map(\.gradient).first?.hasPrefix("7,0") == true)
        #expect(imperial.climbs.map(\.gradient).first?.hasPrefix("7.0") == true)
    }

    @Test("a route with no altitude and no distances has no figures to print")
    func bareFigures() throws {
        let bare = RouteFigures(
            RouteScene(
                coordinates: [
                    RouteCoordinate(latitude: 45, longitude: -73), RouteCoordinate(latitude: 45.1, longitude: -73.1),
                ], bounds: RouteBounds(minLatitude: 45, maxLatitude: 45.1, minLongitude: -73.1, maxLongitude: -73),
                elevationMeters: nil, distancesMeters: nil, climbs: [], title: nil, sourceTool: "get_activity_route"),
            locale: Self.french)
        #expect(bare.distance == nil)
        #expect(bare.elevationLow == nil)
        #expect(bare.elevationHigh == nil)
        #expect(bare.climbs.isEmpty)
    }
}
