// ABOUTME: The route card and its map rectangle on iOS: the card fits a phone in both appearances and at the largest text.
// ABOUTME: The basemap itself is Apple's and never fetched here; a flat-ground snapshotter stands in for it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

#if os(iOS)
    import MapKit
    import SwiftUI
    import Testing

    @testable import DravrDesign

    @MainActor
    @Suite("The route card, laid out")
    struct RouteCardTests {
        private static let phoneWidth: CGFloat = 390

        init() throws {
            try BorealFonts.register()
        }

        private var card: some View {
            RouteCardView(route: ComponentSamples.routeScene, words: ComponentSamples.routeWords)
                .environment(\.routeSnapshotter, FlatGroundSnapshotter())
        }

        @Test("the card fits a phone's width in both appearances", arguments: [ColorScheme.light, .dark])
        func fitsTheWidth(scheme: ColorScheme) throws {
            let size = try measure(card.environment(\.colorScheme, scheme), offering: Self.phoneWidth)
            #expect(size.width <= Self.phoneWidth)
        }

        @Test("at the accessibility sizes the card still fits and grows taller")
        func accessibilitySizes() throws {
            let ordinary = try measure(card, offering: Self.phoneWidth)
            for size in [DynamicTypeSize.accessibility1, .accessibility3, .accessibility5] {
                let large = try measure(card.dynamicTypeSize(size), offering: Self.phoneWidth)
                #expect(large.width <= Self.phoneWidth, "\(size)")
                #expect(large.height > ordinary.height, "\(size)")
            }
        }

        @Test(
            "the map's info button is a full touch target at every size",
            arguments: [DynamicTypeSize.large, .accessibility5])
        func aboutButtonTarget(size: DynamicTypeSize) throws {
            let button = try measure(RouteMapAbout(words: ComponentSamples.routeWords).dynamicTypeSize(size))
            #expect(button.width >= ComponentMetrics.minimumHitTarget)
            #expect(button.height >= ComponentMetrics.minimumHitTarget)
        }

        @Test("the elevation figures sit beside the drawing below the accessibility sizes and above it at them")
        func elevationFiguresPlacement() {
            for size in [DynamicTypeSize.xSmall, .large, .xxxLarge] {
                #expect(!RouteProfileView.stacksFigures(at: size), "\(size)")
            }
            for size in [DynamicTypeSize.accessibility1, .accessibility3, .accessibility5] {
                #expect(RouteProfileView.stacksFigures(at: size), "\(size)")
            }
        }

        @Test("the stacked figures read the highest first, and only what is known")
        func elevationFiguresLine() {
            #expect(RouteProfileView.figuresLine(high: "228 m", low: "76 m") == "228 m · 76 m")
            #expect(RouteProfileView.figuresLine(high: "228 m", low: nil) == "228 m")
            #expect(RouteProfileView.figuresLine(high: nil, low: "76 m") == "76 m")
            #expect(RouteProfileView.figuresLine(high: nil, low: nil) == nil)
        }

        @Test("at the accessibility sizes the elevation figures grow with the text and the profile still fits")
        func elevationFiguresScale() throws {
            let profile = try #require(RouteProfile(ComponentSamples.routeScene))
            let view = RouteProfileView(profile: profile, words: ComponentSamples.routeWords)
            let ordinary = try measure(view.dynamicTypeSize(.xxxLarge), offering: Self.phoneWidth)
            let largest = try measure(view.dynamicTypeSize(.accessibility5), offering: Self.phoneWidth)
            #expect(largest.width <= Self.phoneWidth)
            #expect(largest.height > ordinary.height)
        }

        @Test("the map rectangle of a picture holds the whole extent, clear of the edges, in the picture's shape")
        func pictureRect() {
            let bounds = ComponentSamples.routeScene.frame
            let rect = RouteMapFrame.rect(of: bounds, aspect: 4 / 3)
            #expect(abs(rect.size.width / rect.size.height - 4 / 3) < 1e-9)
            for corner in [
                CLLocationCoordinate2D(latitude: bounds.minLatitude, longitude: bounds.minLongitude),
                CLLocationCoordinate2D(latitude: bounds.maxLatitude, longitude: bounds.maxLongitude),
            ] {
                let point = MKMapPoint(corner)
                #expect(rect.contains(point))
                #expect(rect.insetBy(dx: rect.size.width * 0.05, dy: rect.size.height * 0.05).contains(point))
            }
        }

        @Test("a tall extent is framed by its height, so the picture's shape never crops it")
        func tallExtent() {
            let tall = RouteBounds(minLatitude: 45, maxLatitude: 45.2, minLongitude: -73.001, maxLongitude: -73)
            let rect = RouteMapFrame.rect(of: tall, aspect: 4 / 3)
            let south = MKMapPoint(CLLocationCoordinate2D(latitude: 45, longitude: -73))
            let north = MKMapPoint(CLLocationCoordinate2D(latitude: 45.2, longitude: -73))
            #expect(rect.contains(south) && rect.contains(north))
        }

        @Test("a map of any shape opens on the extent with a margin on every side")
        func openRect() {
            let bounds = ComponentSamples.routeScene.frame
            let rect = RouteMapFrame.rect(of: bounds)
            let box = RouteMapFrame.rect(of: bounds, aspect: rect.size.width / rect.size.height)
            #expect(rect.size.width > 0 && rect.size.height > 0)
            #expect(abs(box.size.width - rect.size.width) / rect.size.width < 1e-6)
        }
    }
#endif
