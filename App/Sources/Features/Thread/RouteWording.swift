// ABOUTME: Words a route card shows and speaks: what the map is, its distance, altitude and climbs, and who draws it.
// ABOUTME: Every sentence comes from the generated catalogue; the figures are DravrChat's, formatted for the reader's locale.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrDesign
import DravrStrings
import Foundation

/// Fills the catalogue's route sentences from a route and its figures.
enum RouteWording {
    /// The separator between the spoken parts; the grade and the gradient of a climb are set
    /// apart by `ComponentMetrics.inlineSeparator`.
    private static let spokenSeparator = ". "

    /// The words of `route`'s card, with its figures formatted for `locale`.
    static func words(for route: RouteScene, locale: Locale) -> RouteCardWords {
        let figures = RouteFigures(route, locale: locale)
        return RouteCardWords(
            spokenLabel: spoken(route, figures),
            openHint: String(localized: L10n.Companion.Thread.Route.open),
            privacy: String(localized: L10n.Companion.Thread.Route.privacy),
            about: String(localized: L10n.Companion.Thread.Route.about),
            loading: String(localized: L10n.Home.Activities.mapLoading),
            failed: String(localized: L10n.Home.Activities.routeFailed),
            climbsHeading: String(localized: L10n.Chat.routeClimbs),
            profile: String(localized: L10n.Companion.Thread.Route.profile),
            elevationLow: figures.elevationLow, elevationHigh: figures.elevationHigh,
            climbs: figures.climbs.enumerated().map { climb(number: $0.offset + 1, $0.element) })
    }

    /// What VoiceOver calls the map: the route, then what it covers.
    private static func spoken(_ route: RouteScene, _ figures: RouteFigures) -> String {
        var parts = [name(of: route)]
        if let distance = figures.distance {
            parts.append(String(localized: L10n.Companion.Thread.Route.distance(distance: distance)))
        }
        if let low = figures.elevationLow, let high = figures.elevationHigh {
            parts.append(String(localized: L10n.Companion.Thread.Route.elevation(low: low, high: high)))
        }
        if !route.climbs.isEmpty {
            parts.append(String(localized: L10n.Companion.Thread.Route.climbs(count: route.climbs.count)))
        }
        return parts.joined(separator: spokenSeparator)
    }

    /// "Map of the recorded route", or of the proposed one, with the block's caption when it has one.
    private static func name(of route: RouteScene) -> String {
        let caption = route.title.flatMap { $0.isEmpty ? nil : $0 }
        let resource: LocalizedStringResource =
            switch (route.isProposed, caption) {
            case (true, let title?): L10n.Chat.routeProposedAltTitled(title: title)
            case (true, nil): L10n.Chat.routeProposedAlt
            case (false, let title?): L10n.Chat.routeAltTitled(title: title)
            case (false, nil): L10n.Chat.routeAlt
            }
        return String(localized: resource)
    }

    private static func climb(number: Int, _ figures: RouteFigures.Climb) -> RouteCardWords.Climb {
        let name = String(localized: L10n.Companion.Thread.Route.climb(number: String(number)))
        let grade = grade(figures)
        let detail = [grade, figures.gradient].compactMap { $0 }.joined(separator: ComponentMetrics.inlineSeparator)
        let gradient = String(localized: L10n.Companion.Thread.Route.climbGradient(gradient: figures.gradient))
        return RouteCardWords.Climb(
            name: name, detail: detail, spoken: [name, grade, gradient].compactMap { $0 }.joined(separator: ", "))
    }

    /// The caption of a grade: hors catégorie as the server writes it, a number through the `Cat N`
    /// template, none for a climb that earned none.
    private static func grade(_ climb: RouteFigures.Climb) -> String? {
        switch climb.grade {
        case .horsCategorie: climb.category
        case .category(let category): String(localized: L10n.Chat.routeClimbCategory(category: category))
        case nil: nil
        }
    }
}
