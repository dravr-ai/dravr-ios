// ABOUTME: The elevation line of a route as plain unit-square geometry: distance along x, altitude up y.
// ABOUTME: Read straight off elevation_meters and distances_meters; nothing is smoothed, gained or graded here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import CoreGraphics

/// The profile of a route's altitude along its track, in a unit square: `x` runs from the start to
/// the finish and `y` from the lowest altitude (0) to the highest (1).
///
/// `x` is the share of the track's cumulative distance when the route carries one, else the share
/// of its fixes, so a stop does not stretch the line. A route whose altitude never changes sits on
/// the middle line instead of being scaled up into a mountain.
public struct RouteProfile: Equatable, Sendable {
    /// One fix of the line, in the unit square (`y` grows upward).
    public let points: [CGPoint]
    /// The index ranges of ``points`` that are climbs, ends included.
    public let climbs: [ClosedRange<Int>]
    /// The lowest altitude, in metres.
    public let low: Double
    /// The highest altitude, in metres.
    public let high: Double

    /// The altitude change below which a route reads as flat, in metres.
    private static let flatBelowMeters = 1.0

    /// The profile of `route`, or `nil` when it carries no altitude.
    public init?(_ route: RouteScene) {
        guard let elevation = route.elevationMeters, let range = route.elevationRange, elevation.count >= 2 else {
            return nil
        }
        let across = Self.horizontal(of: route, fixes: elevation.count)
        let rise = range.upperBound - range.lowerBound
        self.points = elevation.indices.map { index in
            let share = rise < Self.flatBelowMeters ? 0.5 : (elevation[index] - range.lowerBound) / rise
            return CGPoint(x: across[index], y: share)
        }
        self.climbs = route.climbs.map { $0.startIndex...$0.endIndex }
        self.low = range.lowerBound
        self.high = range.upperBound
    }

    /// Each fix's place along the track, `0` to `1`.
    private static func horizontal(of route: RouteScene, fixes: Int) -> [Double] {
        if let distances = route.distancesMeters, let first = distances.first, let last = distances.last,
            last > first
        {
            return distances.map { ($0 - first) / (last - first) }
        }
        return (0..<fixes).map { Double($0) / Double(fixes - 1) }
    }
}
