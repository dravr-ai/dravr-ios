// ABOUTME: The route's frame, its elevation line and, on iOS, the map rectangle and the card laid out in both appearances.
// ABOUTME: The geometry is checked on hand-built routes; the wire reading is DravrChat's, against the engine's own output.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import CoreGraphics
import Testing

@testable import DravrDesign

@Suite("A route's frame and elevation line")
struct RouteSceneTests {
    private static func route(
        points: Int = 5, elevation: [Double]? = nil, distances: [Double]? = nil, climbs: [RouteClimb] = [],
        latitudeSpan: Double = 0.1, longitudeSpan: Double = 0.1
    ) -> RouteScene {
        let coordinates = (0..<points).map {
            RouteCoordinate(
                latitude: 45 + latitudeSpan * Double($0) / Double(points - 1),
                longitude: -73 + longitudeSpan * Double($0) / Double(points - 1))
        }
        return RouteScene(
            coordinates: coordinates,
            bounds: RouteBounds(
                minLatitude: 45, maxLatitude: 45 + latitudeSpan, minLongitude: -73, maxLongitude: -73 + longitudeSpan),
            elevationMeters: elevation, distancesMeters: distances, climbs: climbs, title: nil,
            sourceTool: "get_activity_route")
    }

    @Test("a ride's frame is the extent the server carried, untouched")
    func carriedFrame() {
        let scene = Self.route()
        #expect(scene.frame == scene.bounds)
    }

    @Test("an axis narrower than the floor is widened to it about its midpoint, the other left alone")
    func widenedFrame() {
        let frame = Self.route(longitudeSpan: 0.001).frame
        #expect(frame.minLatitude == 45 && frame.maxLatitude == 45.1)
        #expect(abs((frame.maxLongitude - frame.minLongitude) - RouteScene.narrowestSpanDegrees) < 1e-9)
        #expect(abs((frame.maxLongitude + frame.minLongitude) / 2 - (-73 + 0.0005)) < 1e-9)
    }

    @Test("a track that is a point is framed at the floor on both axes")
    func pointFrame() {
        let frame = Self.route(points: 2, latitudeSpan: 0, longitudeSpan: 0).frame
        #expect(abs((frame.maxLatitude - frame.minLatitude) - RouteScene.narrowestSpanDegrees) < 1e-9)
        #expect(abs((frame.maxLongitude - frame.minLongitude) - RouteScene.narrowestSpanDegrees) < 1e-9)
    }

    @Test("the profile runs from 0 to 1 along the distance and from the lowest to the highest altitude")
    func profileByDistance() throws {
        let scene = Self.route(
            elevation: [10, 50, 30, 90, 10], distances: [0, 100, 150, 400, 1_000],
            climbs: [RouteClimb(startIndex: 2, endIndex: 3, averageGradient: 5, category: nil)])
        let profile = try #require(RouteProfile(scene))
        #expect(profile.points.map(\.x) == [0, 0.1, 0.15, 0.4, 1])
        #expect(profile.points.map(\.y) == [0, 0.5, 0.25, 1, 0])
        #expect(profile.climbs == [2...3])
        #expect(profile.low == 10 && profile.high == 90)
    }

    @Test("with no distances the profile is spaced by fix, and a flat route sits on the middle line")
    func profileByFix() throws {
        let profile = try #require(RouteProfile(Self.route(elevation: [40, 40.2, 40, 40, 40])))
        #expect(profile.points.map(\.x) == [0, 0.25, 0.5, 0.75, 1])
        #expect(profile.points.allSatisfy { $0.y == 0.5 })
    }

    @Test("a route with no altitude has no profile")
    func noProfile() {
        #expect(RouteProfile(Self.route()) == nil)
    }
}
