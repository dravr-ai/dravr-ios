// ABOUTME: The route on an interactive full-screen Apple Maps map: the track, its climbs, its start and its finish.
// ABOUTME: It never asks for the device's location, and it says who draws the map and what they receive.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

#if os(iOS)
    import MapKit
    public import SwiftUI

    /// The route on a map the person can pan and zoom, opened from the card.
    ///
    /// The camera opens on the route's frame. The track is the athlete's line (or the coach's
    /// proposal) with a casing under it; each climb is drawn over it in its colour and named at its
    /// foot. The map shows no position of the device, so no location permission is involved, and
    /// no points of interest, whose names are drawn into the tiles where VoiceOver cannot read them.
    public struct RouteFullScreenView: View {
        @Environment(\.dismiss) private var dismiss
        private let route: RouteScene
        private let words: RouteCardWords

        /// Creates the map for `route`.
        public init(route: RouteScene, words: RouteCardWords) {
            self.route = route
            self.words = words
        }

        /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
        public var body: some View {
            NavigationStack {
                Map(initialPosition: .rect(RouteMapFrame.rect(of: route.frame))) {
                    MapPolyline(coordinates: coordinates(route.coordinates[...]))
                        .stroke(BorealTokens.Colors.surface, lineWidth: Self.casingWidth)
                    MapPolyline(coordinates: coordinates(route.coordinates[...]))
                        .stroke(BorealTokens.Colors.activity, lineWidth: Self.trackWidth)
                    ForEach(Array(route.climbs.enumerated()), id: \.offset) { offset, climb in
                        if climb.startIndex < climb.endIndex {
                            MapPolyline(coordinates: coordinates(route.fixes(of: climb)))
                                .stroke(BorealTokens.Colors.recovery, lineWidth: Self.climbWidth)
                        }
                        if words.climbs.indices.contains(offset) {
                            Annotation(
                                words.climbs[offset].name, coordinate: location(route.coordinates[climb.startIndex]),
                                anchor: .center
                            ) {
                                marker(fill: BorealTokens.Colors.recovery)
                            }
                        }
                    }
                    if let start = route.coordinates.first, let finish = route.coordinates.last {
                        Annotation("", coordinate: location(finish), anchor: .center) {
                            marker(fill: BorealTokens.Colors.onSurface)
                        }
                        Annotation("", coordinate: location(start), anchor: .center) {
                            marker(fill: BorealTokens.Colors.activity)
                        }
                    }
                }
                .mapStyle(.standard(pointsOfInterest: .excludingAll))
                .mapControls {
                    MapCompass()
                    MapScaleView()
                }
                // The map's own street and place names are tile drawings no reader can reach, so
                // the map is one container that says what it shows, with the route's marks inside.
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: words.spokenLabel))
                // Apple's logo and legal link sit at the map's foot; this keeps a touch target of
                // clear map between them and the caption under it.
                .safeAreaPadding(.bottom, ComponentMetrics.minimumHitTarget)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Text(verbatim: words.privacy)
                        .borealText(.caption)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                        .padding(BorealTokens.Spacing.smMd)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(BorealTokens.Colors.surface)
                }
                .navigationTitle(Text(verbatim: route.title ?? ""))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .close) {
                            dismiss()
                        }
                    }
                }
            }
        }

        private static let casingWidth: CGFloat = 7
        private static let trackWidth: CGFloat = 4
        private static let climbWidth: CGFloat = 5
        private static let markerSide: CGFloat = 12

        private func marker(fill: Color) -> some View {
            Circle()
                .fill(fill)
                .overlay(Circle().stroke(BorealTokens.Colors.surface, lineWidth: 2))
                .frame(width: Self.markerSide, height: Self.markerSide)
        }

        private func location(_ fix: RouteCoordinate) -> CLLocationCoordinate2D {
            CLLocationCoordinate2D(latitude: fix.latitude, longitude: fix.longitude)
        }

        private func coordinates(_ fixes: ArraySlice<RouteCoordinate>) -> [CLLocationCoordinate2D] {
            fixes.map(location)
        }
    }
#endif
