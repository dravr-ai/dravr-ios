// ABOUTME: The catalogue's words for what the Today strip and sheet show: a session line, a step's figure, a workout.
// ABOUTME: Joins the plan's own words with the catalogue's templates, resolved in the reader's locale.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrStrings
public import Foundation

/// Words for the Today surfaces.
///
/// The plan's words (a workout, a step's label, a zone, an intensity) are the server's and are
/// shown as they arrive. Two facts set on one line are joined with the catalogue's
/// `{{title}} · {{duration}}` template, so the separator is the catalogue's in every language.
/// Every catalogue string is resolved in the `locale` given, the one the view draws in.
///
/// ```swift
/// PlanWords.sessionLine(day, locale: locale)    // "Threshold · 1h 1m"
/// PlanWords.figure(step, locale: locale)        // "8m · Threshold"
/// ```
public enum PlanWords {
    /// What the Today strip says about the athlete's today: the title, what is set after it in the
    /// lighter ink, and the whole line VoiceOver reads.
    public struct StripLine: Equatable, Sendable {
        /// When and where, above the title ("Today · on Garmin Connect"); `nil` where the strip
        /// has only its own label to give.
        public let overline: String?
        /// The strip's title: the session, or the one line a day without a single session gets.
        public let title: String
        /// The session's length, set after the title; `nil` for any other line.
        public let suffix: String?
        /// The line as VoiceOver reads it.
        public let spoken: String

        /// Creates a line; a line with no suffix is spoken as its title.
        public init(overline: String? = nil, title: String, suffix: String?, spoken: String) {
            self.overline = overline
            self.title = title
            self.suffix = suffix
            self.spoken = spoken
        }
    }

    /// A session's planned length, when the day gives one.
    public static func length(_ day: PlanDay, locale: Locale) -> String? {
        day.plannedSeconds.map { PlanFormat.duration(seconds: $0, locale: locale) }
    }

    /// One planned session in one line: its title and, when the day gives one, its length.
    public static func sessionLine(_ day: PlanDay, locale: Locale) -> String {
        joined(day.workout, length(day, locale: locale), locale: locale)
    }

    /// The facts under a session's title: its length and its intensity, each when the day gives it.
    public static func detail(_ day: PlanDay, locale: Locale) -> String? {
        let length = length(day, locale: locale)
        let intensity = day.intensity.isEmpty ? nil : day.intensity
        guard let first = length ?? intensity else {
            return nil
        }
        return joined(first, length == nil ? nil : intensity, locale: locale)
    }

    /// A session's planned length, from the seconds the server computed from its steps.
    public static func length(seconds: Int?, locale: Locale) -> String? {
        seconds.map { PlanFormat.duration(seconds: $0, locale: locale) }
    }

    /// A step's figure: its length, or its distance when it is set by distance, then its zone; `nil`
    /// when the step gives none of the three.
    public static func figure(_ step: PlanStep, locale: Locale) -> String? {
        let amount: String? =
            if step.durationSeconds > 0 {
                PlanFormat.duration(seconds: step.durationSeconds, locale: locale)
            } else {
                step.distanceMeters.map { PlanFormat.distance(meters: $0, locale: locale) }
            }
        let zone = step.targetZone.isEmpty ? nil : step.targetZone
        guard let first = amount ?? zone else {
            return nil
        }
        return joined(first, amount == nil ? nil : zone, locale: locale)
    }

    /// A step on one line, label first: how the other steps of a set read under its first one.
    public static func stepLine(_ step: PlanStep, locale: Locale) -> String {
        joined(step.label, figure(step, locale: locale), locale: locale)
    }

    /// A recorded workout in one line: its name and how long it took.
    public static func activityLine(_ activity: some RecordedWorkout, locale: Locale) -> String {
        joined(activity.name, PlanFormat.duration(seconds: activity.durationSeconds, locale: locale), locale: locale)
    }

    /// When a recorded workout started, as a time of day in `timeZone`: the account's
    /// (``PlanSnapshot/timeZone``), the zone the server filed the workout under a day in, so the
    /// hour shown always falls on that day.
    public static func startTime(_ activity: some RecordedWorkout, locale: Locale, timeZone: TimeZone) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        style.timeZone = timeZone
        return activity.startDate.formatted(style)
    }

    /// The sentence VoiceOver reads for a recorded workout in the day's timeline.
    public static func doneSentence(_ activity: some RecordedWorkout, locale: Locale) -> String {
        resolve(L10n.Companion.Today.a11yDone(title: activityLine(activity, locale: locale)), locale: locale)
    }

    /// The line the strip and the sheet show for a day with no session, or `nil` for a day with sessions.
    public static func note(for plan: TodayPlan) -> LocalizedStringResource? {
        switch plan {
        case .noPlan: L10n.Companion.Today.noPlan
        case .nothingPlanned: L10n.Companion.Today.nothingPlanned
        case .rest: L10n.Companion.Today.rest
        case .sessions: nil
        }
    }

    /// What a week the plan does not cover says, once, in place of its seven rows: a title and
    /// the sentence under it.
    public struct EmptyWeek: Equatable, Sendable {
        /// What the week is: no plan, or nothing planned.
        public let title: LocalizedStringResource
        /// What it means, or what to do about it.
        public let message: LocalizedStringResource
    }

    /// The empty state of a week the plan does not cover, or `nil` for a week it covers: an
    /// athlete with no plan is told where to ask for one; a plan that says nothing about the
    /// week says so.
    public static func emptyWeek(_ week: WeekPlan) -> EmptyWeek? {
        switch week {
        case .noPlan: EmptyWeek(title: L10n.Companion.Today.noPlan, message: L10n.Companion.Today.Week.noPlanHint)
        case .silent:
            EmptyWeek(title: L10n.Companion.Today.nothingPlanned, message: L10n.Companion.Today.Week.empty)
        case .covered: nil
        }
    }

    /// The muted line a listed day of an uncovered week shows when nothing was recorded on it:
    /// only today is listed so.
    public static var nothingRecorded: LocalizedStringResource {
        L10n.Companion.Today.Week.nothingRecorded
    }

    /// The heading of the week starting on `span`'s Monday, named by where it sits from the week
    /// holding `today`: "This week · Nov 23 – 29", "Next week · …", "Last week · …", and the
    /// days alone for any other week.
    public static func weekTitle(_ span: CalendarSpan, today: CivilDate, locale: Locale) -> String {
        let range = PlanFormat.span(span, locale: locale)
        let weeks = today.mondayOfWeek.days(until: span.first.mondayOfWeek) / WeekPaging.daysPerWeek
        let title: LocalizedStringResource? =
            switch weeks {
            case 0: L10n.Companion.Today.Week.title(range: range)
            case 1: L10n.Companion.Today.Week.nextTitle(range: range)
            case -1: L10n.Companion.Today.Week.lastTitle(range: range)
            default: nil
            }
        return title.map { resolve($0, locale: locale) } ?? range
    }

    /// The muted line a week row shows for a day the plan keeps free or says nothing about, or
    /// `nil` when the row should show none: a day with sessions lists them instead, and in a week
    /// the plan does not cover the one line the week states above already says why.
    public static func dayNote(_ plan: DayPlan, in week: WeekPlan) -> LocalizedStringResource? {
        switch (plan, week) {
        case (.sessions, _), (_, .noPlan), (_, .silent): nil
        case (.rest, .covered): L10n.Companion.Today.rest
        case (.uncovered, .covered), (.noPlan, .covered): L10n.Companion.Today.nothingPlanned
        }
    }

    /// What the week says once when it reaches before the first day the server keeps workouts
    /// for, naming that day: the days before it are unknown, not days without training. `nil`
    /// for a week wholly inside the history.
    public static func historyLine(_ snapshot: PlanSnapshot, locale: Locale) -> String? {
        guard snapshot.reachesBeforeHistory else {
            return nil
        }
        let date = PlanFormat.date(snapshot.calendar.historyStart, .dateTime.month(.wide).day(), locale: locale)
        return resolve(L10n.Home.Calendar.historyStart(date: date), locale: locale)
    }

    /// `resource` resolved in `locale`.
    public static func resolve(_ resource: LocalizedStringResource, locale: Locale) -> String {
        var localized = resource
        localized.locale = locale
        return String(localized: localized)
    }

    static func joined(_ first: String, _ second: String?, locale: Locale) -> String {
        guard let second, !second.isEmpty else {
            return first
        }
        guard !first.isEmpty else {
            return second
        }
        return resolve(L10n.Companion.Today.sessionLine(title: first, duration: second), locale: locale)
    }
}
