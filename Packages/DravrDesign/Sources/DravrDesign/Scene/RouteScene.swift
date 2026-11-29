// ABOUTME: A recorded or proposed route as the server carries it: a track in degrees, its extent, its climbs and series.
// ABOUTME: Mirrors photograveur's RouteView; reading re-checks what the engine guarantees, since a wrong map draws fine.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// One fix of a track, in degrees.
public struct RouteCoordinate: Equatable, Sendable {
    /// Degrees north of the equator.
    public let latitude: Double
    /// Degrees east of Greenwich.
    public let longitude: Double

    /// Creates a coordinate.
    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// The extent of a track, in degrees. The server folds it once so every client frames the same ride.
public struct RouteBounds: Decodable, Equatable, Sendable {
    /// Southernmost latitude on the track.
    public let minLatitude: Double
    /// Northernmost latitude on the track.
    public let maxLatitude: Double
    /// Westernmost longitude on the track.
    public let minLongitude: Double
    /// Easternmost longitude on the track.
    public let maxLongitude: Double

    /// Creates an extent.
    public init(minLatitude: Double, maxLatitude: Double, minLongitude: Double, maxLongitude: Double) {
        self.minLatitude = minLatitude
        self.maxLatitude = maxLatitude
        self.minLongitude = minLongitude
        self.maxLongitude = maxLongitude
    }

    private enum CodingKeys: String, CodingKey {
        case minLatitude = "min_latitude"
        case maxLatitude = "max_latitude"
        case minLongitude = "min_longitude"
        case maxLongitude = "max_longitude"
    }
}

/// The grade a climb earned, as the platform spells it.
public enum RouteGrade: Equatable, Sendable {
    /// Hors catégorie: a name, not a number, written `HC` in every language.
    case horsCategorie
    /// A numbered category, `1` to `4`, as the server wrote it.
    case category(String)
}

/// One climb along a track, addressed by index into its coordinates.
public struct RouteClimb: Decodable, Equatable, Sendable {
    /// Index where the climb begins.
    public let startIndex: Int
    /// Index where the climb ends, inclusive.
    public let endIndex: Int
    /// Mean gradient over the climb, in percent.
    public let averageGradient: Double
    /// The category the climb earned; absent for an ascent below the threshold, which is drawn as a
    /// climb and never captioned with a grade it does not have.
    public let category: String?

    /// Creates a climb.
    public init(startIndex: Int, endIndex: Int, averageGradient: Double, category: String?) {
        self.startIndex = startIndex
        self.endIndex = endIndex
        self.averageGradient = averageGradient
        self.category = category
    }

    private enum CodingKeys: String, CodingKey {
        case startIndex = "start_index"
        case endIndex = "end_index"
        case averageGradient = "avg_gradient"
        case category
    }

    /// The grade to caption the climb with, or `nil` when it earned none.
    public var grade: RouteGrade? {
        guard let category, !category.isEmpty else {
            return nil
        }
        return category == Self.horsCategorie ? .horsCategorie : .category(category)
    }

    private static let horsCategorie = "HC"
}

/// A route the server resolved: the line to draw over a basemap, and what runs along it.
///
/// The geometry is the athlete's own GPS trace, or the open-map line of a route the agent
/// proposed. It arrives in degrees, never projected: the basemap owns the projection, the zoom and
/// the pan. Reading refuses what would draw a wrong map without failing: a fix outside the degree
/// domain, an extent that is not one, a track of fewer than two fixes. A series that is not
/// index-aligned with the track is dropped rather than padded, and so is a climb that addresses
/// fixes the track does not have. A climb of a single fix is kept for its row and is drawn nowhere,
/// since one fix is not a line.
public struct RouteScene: Decodable, Equatable, Sendable {
    /// The track, in recorded order.
    public let coordinates: [RouteCoordinate]
    /// The track's extent.
    public let bounds: RouteBounds
    /// Altitude in metres, one value per coordinate, when the line carried it.
    public let elevationMeters: [Double]?
    /// Cumulative distance in metres, one value per coordinate, when the line carried it.
    public let distancesMeters: [Double]?
    /// The climbs to pick out along the track.
    public let climbs: [RouteClimb]
    /// The caption the block carried.
    public let title: String?
    /// The tool the track came from.
    public let sourceTool: String

    /// Creates a route as it is, without the checks reading applies.
    public init(
        coordinates: [RouteCoordinate], bounds: RouteBounds, elevationMeters: [Double]?, distancesMeters: [Double]?,
        climbs: [RouteClimb], title: String?, sourceTool: String
    ) {
        self.coordinates = coordinates
        self.bounds = bounds
        self.elevationMeters = elevationMeters
        self.distancesMeters = distancesMeters
        self.climbs = climbs
        self.title = title
        self.sourceTool = sourceTool
    }

    private enum CodingKeys: String, CodingKey {
        case coordinates
        case bounds
        case elevationMeters = "elevation_meters"
        case distancesMeters = "distances_meters"
        case climbs
        case title
        case sourceTool = "source_tool"
    }

    /// Reads the route, throwing for a track that cannot be drawn truthfully.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let pairs = try container.decode([[Double]].self, forKey: .coordinates)
        let coordinates = try pairs.map { pair in
            guard pair.count == 2, (-Self.maxLatitude...Self.maxLatitude).contains(pair[0]),
                (-Self.maxLongitude...Self.maxLongitude).contains(pair[1])
            else {
                throw DecodingError.dataCorruptedError(
                    forKey: CodingKeys.coordinates, in: container, debugDescription: "a fix is not a degree pair")
            }
            return RouteCoordinate(latitude: pair[0], longitude: pair[1])
        }
        guard coordinates.count >= Self.fewestFixes else {
            throw DecodingError.dataCorruptedError(
                forKey: .coordinates, in: container, debugDescription: "a track needs two fixes to be a line")
        }
        let bounds = try container.decode(RouteBounds.self, forKey: .bounds)
        guard bounds.minLatitude <= bounds.maxLatitude, bounds.minLongitude <= bounds.maxLongitude else {
            throw DecodingError.dataCorruptedError(
                forKey: .bounds, in: container, debugDescription: "the extent is inside out")
        }
        let aligned = { (series: [Double]?) in series?.count == coordinates.count ? series : nil }
        self.init(
            coordinates: coordinates, bounds: bounds,
            elevationMeters: aligned(try container.decodeIfPresent([Double].self, forKey: .elevationMeters)),
            distancesMeters: aligned(try container.decodeIfPresent([Double].self, forKey: .distancesMeters)),
            climbs: try container.decodeIfPresent([RouteClimb].self, forKey: .climbs)?.filter {
                $0.startIndex >= 0 && $0.startIndex <= $0.endIndex && $0.endIndex < coordinates.count
            } ?? [],
            title: try container.decodeIfPresent(String.self, forKey: .title),
            sourceTool: try container.decode(String.self, forKey: .sourceTool))
    }

    private static let maxLatitude = 90.0
    private static let maxLongitude = 180.0
    private static let fewestFixes = 2

    /// The tools that store the line of a route the coach proposes. A route citing one of them is a
    /// suggestion, never a track the athlete recorded.
    private static let proposedTools: Set<String> = ["discover_routes", "compose_route"]

    /// Whether the route is one the coach proposes rather than one the athlete recorded.
    public var isProposed: Bool {
        Self.proposedTools.contains(sourceTool)
    }

    /// The narrowest box a map frames, in degrees, on either axis: a track whose extent is a point
    /// would otherwise fit at the maximum zoom, which is a map of one tree.
    public static let narrowestSpanDegrees = 0.004

    /// The box a map is framed on: the carried extent, each axis narrower than
    /// ``narrowestSpanDegrees`` widened symmetrically to exactly that span.
    public var frame: RouteBounds {
        let (south, north) = Self.widened(bounds.minLatitude, bounds.maxLatitude)
        let (west, east) = Self.widened(bounds.minLongitude, bounds.maxLongitude)
        return RouteBounds(minLatitude: south, maxLatitude: north, minLongitude: west, maxLongitude: east)
    }

    private static func widened(_ low: Double, _ high: Double) -> (Double, Double) {
        let span = high - low
        guard span < narrowestSpanDegrees else {
            return (low, high)
        }
        let grow = (narrowestSpanDegrees - span) / 2
        return (low - grow, high + grow)
    }

    /// The distance the track covers, in metres: the last of its cumulative series.
    public var totalDistanceMeters: Double? {
        distancesMeters?.last
    }

    /// The lowest and highest altitude on the track.
    public var elevationRange: ClosedRange<Double>? {
        guard let elevation = elevationMeters, let low = elevation.min(), let high = elevation.max() else {
            return nil
        }
        return low...high
    }

    /// The climbs that span at least two fixes, which are the ones a line can be drawn along.
    public var drawnClimbs: [RouteClimb] {
        climbs.filter { $0.startIndex < $0.endIndex }
    }

    /// The fixes of one climb, ends included.
    public func fixes(of climb: RouteClimb) -> ArraySlice<RouteCoordinate> {
        coordinates[climb.startIndex...climb.endIndex]
    }
}
