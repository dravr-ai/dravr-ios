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
        /// The strip's title: the session, or the one line a day without a single session gets.
        public let title: String
        /// The session's length, set after the title; `nil` for any other line.
        public let suffix: String?
        /// The line as VoiceOver reads it.
        public let spoken: String

        /// Creates a line; a line with no suffix is spoken as its title.
        public init(title: String, suffix: String?, spoken: String) {
            self.title = title
            self.suffix = suffix
            self.spoken = spoken
        }
    }

    /// The strip's line for a day: its one session with its length after it, the count of its
    /// sessions, or the note of a day with none.
    public static func stripLine(_ plan: DayPlan, locale: Locale) -> StripLine {
        if let note = note(for: plan) {
            let text = resolve(note, locale: locale)
            return StripLine(title: text, suffix: nil, spoken: text)
        }
        let sessions = plan.sessions
        guard sessions.count == 1, let session = sessions.first else {
            let text = resolve(L10n.Companion.Today.sessions(count: sessions.count), locale: locale)
            return StripLine(title: text, suffix: nil, spoken: text)
        }
        return StripLine(
            title: session.workout, suffix: length(session, locale: locale),
            spoken: sessionLine(session, locale: locale))
    }

    /// The strip's line while there is no answer to read a day from: `status` is the sentence
    /// (loading, or the read failed). The spoken line drops the sentence's closing stop, since
    /// VoiceOver reads it inside the strip's own sentence, which ends on its own.
    public static func stripLine(status: LocalizedStringResource, locale: Locale) -> StripLine {
        let text = resolve(status, locale: locale)
        var spoken = Substring(text)
        while let last = spoken.last, last == "." || last == "…" {
            spoken = spoken.dropLast()
        }
        return StripLine(title: text, suffix: nil, spoken: String(spoken))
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
    public static func activityLine(_ activity: HomeActivity, locale: Locale) -> String {
        joined(activity.name, PlanFormat.duration(seconds: activity.durationSeconds, locale: locale), locale: locale)
    }

    /// When a recorded workout started, as a time of day in `timeZone`: the account's
    /// (``PlanSnapshot/timeZone``), the zone the server filed the workout under a day in, so the
    /// hour shown always falls on that day.
    public static func startTime(_ activity: HomeActivity, locale: Locale, timeZone: TimeZone) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        style.timeZone = timeZone
        return activity.startDate.formatted(style)
    }

    /// The sentence VoiceOver reads for a recorded workout in the day's timeline.
    public static func doneSentence(_ activity: HomeActivity, locale: Locale) -> String {
        resolve(L10n.Companion.Today.a11yDone(title: activityLine(activity, locale: locale)), locale: locale)
    }

    /// The sentence VoiceOver reads for a planned session in the day's timeline.
    public static func upcomingSentence(_ day: PlanDay, locale: Locale) -> String {
        resolve(L10n.Companion.Today.a11yUpcoming(title: sessionLine(day, locale: locale)), locale: locale)
    }

    /// The line the strip and the sheet show for a day with no session, or `nil` for a day with sessions.
    public static func note(for plan: DayPlan) -> LocalizedStringResource? {
        switch plan {
        case .noPlan: L10n.Companion.Today.noPlan
        case .uncovered: L10n.Companion.Today.nothingPlanned
        case .rest: L10n.Companion.Today.rest
        case .sessions: nil
        }
    }

    /// The line the week shows under its title when it holds nothing to list, or `nil` for a week
    /// the plan covers.
    public static func note(for week: WeekPlan) -> LocalizedStringResource? {
        switch week {
        case .noPlan: L10n.Companion.Today.noPlan
        case .silent: L10n.Companion.Today.Week.empty
        case .covered: nil
        }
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

    /// What a week row says for a day before the first one the server keeps workouts for: such a
    /// day is unknown, not empty; `nil` for any other day.
    public static func historyNote(_ day: CalendarDay) -> LocalizedStringResource? {
        day.isBeforeHistory ? L10n.Home.Calendar.notKept : nil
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
