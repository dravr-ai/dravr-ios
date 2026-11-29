// ABOUTME: The numbers of a route card as the person reads them: its distance, its altitude range and each climb's gradient.
// ABOUTME: Pure formatting in the reader's locale; the sentences around them are the app's words, filled from these.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrDesign
import DravrPlan
public import Foundation

/// A route's figures, already formatted for `locale`.
///
/// Distances follow the road unit the locale uses (kilometres or miles), altitudes the locale's
/// measurement system (metres or feet), gradients the locale's percent notation. Nothing is
/// derived from the track: each figure is a value the server carried, formatted.
public struct RouteFigures: Equatable, Sendable {
    /// One climb's figures.
    public struct Climb: Equatable, Sendable {
        /// The grade it earned, when it earned one.
        public let grade: RouteGrade?
        /// The category as the server wrote it, which is how hors catégorie is printed.
        public let category: String?
        /// Its average gradient, as `6.4%` (`6,4 %` in French).
        public let gradient: String
    }

    /// The distance the track covers, when the route carried a distance series.
    public let distance: String?
    /// The lowest altitude, when the route carried altitude.
    public let elevationLow: String?
    /// The highest altitude, when the route carried altitude.
    public let elevationHigh: String?
    /// The climbs, in the route's order.
    public let climbs: [Climb]

    /// Formats the figures of `route` for `locale`.
    public init(_ route: RouteScene, locale: Locale) {
        distance = route.totalDistanceMeters.map { PlanFormat.distance(meters: $0, locale: locale) }
        elevationLow = route.elevationRange.map { Self.elevation($0.lowerBound, locale: locale) }
        elevationHigh = route.elevationRange.map { Self.elevation($0.upperBound, locale: locale) }
        climbs = route.climbs.map {
            Climb(grade: $0.grade, category: $0.category, gradient: Self.gradient($0.averageGradient, locale: locale))
        }
    }

    /// An altitude in metres, or in feet where the locale does not use the metric system.
    static func elevation(_ meters: Double, locale: Locale) -> String {
        let altitude = Measurement(value: meters, unit: UnitLength.meters)
        let shown = locale.measurementSystem == .metric ? altitude : altitude.converted(to: .feet)
        return shown.formatted(
            .measurement(
                width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))
            )
            .locale(locale))
    }

    /// A gradient given in percent, to one decimal.
    static func gradient(_ percent: Double, locale: Locale) -> String {
        (percent / 100).formatted(.percent.precision(.fractionLength(1)).locale(locale))
    }
}
