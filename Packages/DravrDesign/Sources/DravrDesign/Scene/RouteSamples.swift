// ABOUTME: A sample route and a snapshotter that draws no map, for the Xcode previews and for the tests that lay the card out.
// ABOUTME: DEBUG-only; the track is a small loop in the engine's own vocabulary, the words are the catalogue's English.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

#if DEBUG
    import Foundation

    extension ComponentSamples {
        /// A loop of eight fixes with altitude, distances and one graded climb, framed on its extent.
        static let routeScene = RouteScene(
            coordinates: [
                (45.505, -73.571), (45.510, -73.575), (45.514, -73.585), (45.510, -73.596), (45.505, -73.601),
                (45.500, -73.596), (45.496, -73.585), (45.500, -73.575),
            ].map { RouteCoordinate(latitude: $0.0, longitude: $0.1) },
            bounds: RouteBounds(minLatitude: 45.496, maxLatitude: 45.514, minLongitude: -73.601, maxLongitude: -73.571),
            elevationMeters: [30, 80, 140, 200, 150, 90, 60, 40],
            distancesMeters: [0, 900, 1_800, 2_700, 3_600, 4_500, 5_400, 6_300],
            climbs: [RouteClimb(startIndex: 0, endIndex: 3, averageGradient: 6.4, category: "4")],
            title: "Tour du Mont-Royal", sourceTool: "get_activity_route")

        /// The card's words in English, as the catalogue writes them.
        static let routeWords = RouteCardWords(
            spokenLabel: "Map of the recorded route: Tour du Mont-Royal. Distance: 6.3 km. 1 climb",
            openHint: "Opens the route on a full-screen map",
            privacy: "Apple Maps draws this map and receives the area shown. Dravr never asks for your location.",
            loading: "Loading the map…", failed: "The map couldn't be loaded.", climbsHeading: "Climbs",
            profile: "Elevation profile", elevationLow: "30 m", elevationHigh: "200 m",
            climbs: [
                RouteCardWords.Climb(
                    name: "Climb 1", detail: "Cat 4 · 6.4%",
                    spoken: "Climb 1: Cat 4, average gradient: 6.4%")
            ])
    }

    #if os(iOS)
        import SwiftUI
        import UIKit

        /// A snapshotter that paints a flat ground and places the track by plain proportion, so a card
        /// can be laid out and previewed without Apple Maps.
        struct FlatGroundSnapshotter: RouteSnapshotting {
            func snapshot(of route: RouteScene, size: CGSize, scale: CGFloat, isDark: Bool)
                async throws(RouteSnapshotError)
                -> RouteSnapshot
            {
                let image = UIGraphicsImageRenderer(size: size).image { context in
                    (isDark ? UIColor.darkGray : UIColor.lightGray).setFill()
                    context.fill(CGRect(origin: .zero, size: size))
                }
                let frame = route.frame
                let track = route.coordinates.map {
                    CGPoint(
                        x: size.width * ($0.longitude - frame.minLongitude) / (frame.maxLongitude - frame.minLongitude),
                        y: size.height * (frame.maxLatitude - $0.latitude) / (frame.maxLatitude - frame.minLatitude))
                }
                return RouteSnapshot(image: image, track: track)
            }
        }

        extension ComponentSamples {
            static var routeCard: some View {
                RouteCardView(route: routeScene, words: routeWords)
                    .environment(\.routeSnapshotter, FlatGroundSnapshotter())
            }
        }

        #Preview("Route card") {
            ScrollView { ComponentSamples.routeCard.padding() }.background(BorealTokens.Colors.surface)
        }
    #endif
#endif
