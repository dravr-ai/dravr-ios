// ABOUTME: The two athlete plan reads as requests: the season, and the days of a calendar span.
// ABOUTME: Paths and limits follow dravr-platform `crates/pierre-server/src/routes/athlete_home.rs` and `calendar.rs`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// The athlete's plan reads.
public enum PlanEndpoints {
    /// `GET /api/me/training-plan`.
    static let trainingPlanPath = "/api/me/training-plan"
    /// `GET /api/me/calendar`.
    static let calendarPath = "/api/me/calendar"
    /// `GET /api/me/today`.
    static let todayPath = "/api/me/today"

    private static let localeField = "locale"
    private static let fromField = "from"
    private static let toField = "to"

    /// The request for the athlete's active season and the weeks worth showing today.
    ///
    /// - Parameter locale: the language the plan's labels are worded in. `nil`, or a language the
    ///   server does not speak, leaves it to the locale stored on the account.
    /// - Returns: `GET /api/me/training-plan`, answered by ``TrainingPlanResponse``.
    public static func trainingPlan(locale: String?) -> APIRequest {
        APIRequest(.get, trainingPlanPath, query: localeQuery(locale))
    }

    /// The request for the athlete's days in `span`: the plan's entries and the recorded workouts.
    ///
    /// - Parameters:
    ///   - span: the days to read.
    ///   - locale: as for ``trainingPlan(locale:)``.
    /// - Returns: `GET /api/me/calendar`, answered by ``CalendarResponse``.
    public static func calendar(_ span: CalendarSpan, locale: String?) -> APIRequest {
        let days = [
            FormField(fromField, span.first.description),
            FormField(toField, span.last.description),
        ]
        return APIRequest(.get, calendarPath, query: days + localeQuery(locale))
    }

    /// The request for the athlete's Today: the day the server says to show, its sessions and
    /// timeline, and whether the data is current.
    ///
    /// - Parameters:
    ///   - locale: as for ``trainingPlan(locale:)``.
    ///   - ifNoneMatch: the `ETag` of the answer held, so the server answers `304 Not Modified`
    ///     while it is current; `nil` asks for the whole answer.
    /// - Returns: `GET /api/me/today`, answered by ``TodayResponse``.
    public static func today(locale: String?, ifNoneMatch: String?) -> APIRequest {
        APIRequest(.get, todayPath, query: localeQuery(locale), ifNoneMatch: ifNoneMatch)
    }

    private static func localeQuery(_ locale: String?) -> [FormField] {
        locale.map { [FormField(localeField, $0)] } ?? []
    }
}
