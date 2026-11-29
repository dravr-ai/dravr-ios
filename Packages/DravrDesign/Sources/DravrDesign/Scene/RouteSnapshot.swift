// ABOUTME: The boundary to Apple Maps for the route card: a static snapshot of the framed area and the track's points on it.
// ABOUTME: The live conformance asks MKMapSnapshotter, which sends Apple the area shown and never uses the device's location.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

#if os(iOS)
    public import MapKit
    public import SwiftUI

    /// A basemap picture of the area a route is framed on, with where each fix of the track falls on it.
    public struct RouteSnapshot: Sendable {
        /// The basemap, drawn at the size and appearance it was asked for.
        public let image: UIImage
        /// Each fix of the track in the image's points, in the track's order.
        public let track: [CGPoint]

        /// Creates a snapshot.
        public init(image: UIImage, track: [CGPoint]) {
            self.image = image
            self.track = track
        }
    }

    /// Why a snapshot did not come back.
    public enum RouteSnapshotError: Error, Equatable, Sendable {
        /// The request was cancelled before the map arrived.
        case cancelled
        /// Apple Maps did not answer: offline, throttled or unavailable.
        case unavailable
    }

    /// Something that draws the basemap under a route.
    public protocol RouteSnapshotting: Sendable {
        /// The basemap of the area `route` is framed on.
        ///
        /// - Parameters:
        ///   - route: The route to frame.
        ///   - size: The picture's size in points.
        ///   - scale: The display scale, so the picture is sharp.
        ///   - isDark: Whether to draw the dark basemap.
        /// - Returns: The picture and where each fix of the track falls on it.
        /// - Throws: ``RouteSnapshotError`` when the request was cancelled or Apple Maps did not answer.
        func snapshot(of route: RouteScene, size: CGSize, scale: CGFloat, isDark: Bool) async throws(RouteSnapshotError)
            -> RouteSnapshot
    }

    /// Apple Maps' snapshotter. The request carries the area shown and nothing else: no location
    /// permission is asked, since the track comes from the server.
    public struct MapKitRouteSnapshotter: RouteSnapshotting {
        /// Creates the live snapshotter.
        public init() {}

        /// The basemap of the area `route` is framed on, drawn without points of interest or
        /// buildings so the line is what the eye reads.
        public func snapshot(
            of route: RouteScene, size: CGSize, scale: CGFloat, isDark: Bool
        ) async throws(RouteSnapshotError) -> RouteSnapshot {
            let options = MKMapSnapshotter.Options()
            options.mapRect = RouteMapFrame.rect(of: route.frame, aspect: size.width / size.height)
            options.size = size
            options.traitCollection = UITraitCollection { traits in
                traits.displayScale = scale
                traits.userInterfaceStyle = isDark ? .dark : .light
            }
            options.pointOfInterestFilter = .excludingAll
            options.showsBuildings = false
            do {
                let snapshot = try await MKMapSnapshotter(options: options).start()
                let track = route.coordinates.map {
                    snapshot.point(for: CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude))
                }
                return RouteSnapshot(image: snapshot.image, track: track)
            } catch {
                throw Task.isCancelled ? .cancelled : .unavailable
            }
        }
    }

    /// Where a route sits on a map.
    public enum RouteMapFrame {
        /// The share of the framed area left empty on each side of the track.
        public static let margin = 0.12

        /// The map rectangle that frames `bounds`, in the shape of a picture of `aspect` (width over
        /// height), with the track clear of the edges.
        public static func rect(of bounds: RouteBounds, aspect: CGFloat) -> MKMapRect {
            let box = box(of: bounds)
            let width = max(box.size.width, box.size.height * Double(aspect)) * (1 + 2 * margin)
            let height = width / Double(aspect)
            return MKMapRect(
                x: box.midX - width / 2, y: box.midY - height / 2, width: width, height: height)
        }

        /// The map rectangle a map of any shape opens on: the track with its margin on every side.
        public static func rect(of bounds: RouteBounds) -> MKMapRect {
            let box = box(of: bounds)
            return box.insetBy(dx: -box.size.width * margin, dy: -box.size.height * margin)
        }

        /// The rectangle of the extent itself, in map points.
        private static func box(of bounds: RouteBounds) -> MKMapRect {
            let southWest = MKMapPoint(
                CLLocationCoordinate2D(latitude: bounds.minLatitude, longitude: bounds.minLongitude))
            let northEast = MKMapPoint(
                CLLocationCoordinate2D(latitude: bounds.maxLatitude, longitude: bounds.maxLongitude))
            return MKMapRect(
                x: min(southWest.x, northEast.x), y: min(southWest.y, northEast.y),
                width: abs(northEast.x - southWest.x), height: abs(southWest.y - northEast.y))
        }
    }

    extension EnvironmentValues {
        /// What draws the basemap of a route card: Apple Maps unless a test or a preview says otherwise.
        @Entry public var routeSnapshotter: any RouteSnapshotting = MapKitRouteSnapshotter()
    }
#endif
