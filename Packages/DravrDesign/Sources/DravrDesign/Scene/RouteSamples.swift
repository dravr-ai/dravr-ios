// ABOUTME: A sample route and a snapshotter that draws no map, for the Xcode previews and for the tests that lay the card out.
// ABOUTME: DEBUG-only; the track is a small loop in the engine's own vocabulary, the words are the catalogue's English.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

#if DEBUG
    import Foundation

    extension ComponentSamples {
        /// A run around Mont-Royal on Chemin Olmsted and the summit loop: every eighth fix of the
        /// UI tests' route (OpenStreetMap paths, © OpenStreetMap contributors, ODbL; terrain
        /// elevation), with its graded climb to the summit.
        static let routeScene = RouteScene(
            coordinates: [
                (45.51506, -73.58712), (45.5138, -73.58543), (45.51191, -73.58473), (45.50962, -73.58398),
                (45.50763, -73.58375), (45.50597, -73.58357), (45.50461, -73.58519), (45.50368, -73.58724),
                (45.50358, -73.59015), (45.50214, -73.59234), (45.50097, -73.59463), (45.49919, -73.5961),
                (45.49998, -73.5957), (45.50152, -73.59344), (45.50274, -73.59146), (45.50431, -73.58907),
                (45.50589, -73.58711), (45.50777, -73.58761), (45.50913, -73.58807), (45.50971, -73.59052),
                (45.51092, -73.59355), (45.51172, -73.5924), (45.51317, -73.59086), (45.5139, -73.5895),
                (45.51512, -73.58788), (45.51506, -73.58712),
            ].map { RouteCoordinate(latitude: $0.0, longitude: $0.1) },
            bounds: RouteBounds(
                minLatitude: 45.49919, maxLatitude: 45.51512, minLongitude: -73.5961, maxLongitude: -73.58357),
            elevationMeters: [
                87, 92, 111, 114, 133, 144, 183, 206, 218, 191, 181, 177, 186, 182, 208, 218, 221, 228, 219, 202, 176,
                160, 128, 107, 76, 76,
            ],
            distancesMeters: [
                0, 238, 466, 772, 1_005, 1_224, 1_445, 1_654, 1_902, 2_138, 2_385, 2_621, 2_809, 3_080, 3_292, 3_549,
                3_789, 4_007, 4_245, 4_471, 4_753, 4_949, 5_231, 5_464, 5_688, 5_749,
            ],
            climbs: [RouteClimb(startIndex: 0, endIndex: 8, averageGradient: 6.9, category: "4")],
            title: "Tour du Mont-Royal", sourceTool: "get_activity_route")

        /// The card's words in English, as the catalogue writes them.
        static let routeWords = RouteCardWords(
            spokenLabel: "Map of the recorded route: Tour du Mont-Royal. Distance: 5.7 km. 1 climb",
            openHint: "Opens the route on a full-screen map",
            privacy: "Apple Maps draws this map and receives the area shown. Dravr never asks for your location.",
            about: "About this map",
            loading: "Loading the map…", failed: "The map couldn't be loaded.", climbsHeading: "Climbs",
            profile: "Elevation profile", elevationLow: "76 m", elevationHigh: "228 m",
            climbs: [
                RouteCardWords.Climb(
                    name: "Climb 1", detail: "Cat 4 · 6.9%",
                    spoken: "Climb 1: Cat 4, average gradient: 6.9%")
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
