// ABOUTME: The words of Today read from GET /api/me/today: the strip's line, the timeline rows, a session's facts, the sync line.
// ABOUTME: Plan words arrive as the server wrote them; every other sentence is the catalogue's, in the locale the view draws in.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrStrings
public import Foundation

/// How a timeline row is marked.
public enum TodayMarker: Equatable, Sendable {
    /// Something the athlete did.
    case done
    /// A session still to do.
    case upcoming
    /// Something that happened or is asked, which the server does not say is done.
    case noted
}

/// One row of the Today sheet's timeline.
public struct TodayRow: Equatable, Sendable, Identifiable {
    /// The row's place in the timeline, which is its identity: the server orders the day.
    public let id: Int
    /// What it says.
    public let text: String
    /// When, in the account's zone; `nil` for a row with no time of its own.
    public let time: String?
    /// How the row is marked.
    public let marker: TodayMarker
    /// The sentence VoiceOver reads, which says whether the row is done or to come.
    public let spoken: String
    /// Whether a tap opens the day's check-in: to answer it, or to change the answer.
    public let opensCheckIn: Bool
    /// The planned session a tap opens, for a session's row.
    public let session: TodaySession?
    /// What VoiceOver says a tap does, when the row's own sentence does not say it.
    public let hint: String?

    init(
        id: Int, text: String, time: String?, marker: TodayMarker, spoken: String, opensCheckIn: Bool = false,
        session: TodaySession? = nil, hint: String? = nil
    ) {
        self.id = id
        self.text = text
        self.time = time
        self.marker = marker
        self.spoken = spoken
        self.opensCheckIn = opensCheckIn
        self.session = session
        self.hint = hint
    }
}

/// How the sync line is read.
public enum SyncTone: Equatable, Sendable {
    /// Data is current as far as the server knows.
    case current
    /// A provider refresh failed.
    case failed
}

/// The line the sheet shows about whether the athlete's data is current.
public struct SyncLine: Equatable, Sendable {
    /// The sentence.
    public let text: String
    /// Whether it reports a failure.
    public let tone: SyncTone
}

/// Words for Today.
///
/// Each function reads the server's answer and resolves the catalogue's templates in `locale`,
/// the one the view draws in. A time is shown in the account's zone, the one the server filed the
/// day under, so the hour shown falls on the day shown.
///
/// ```swift
/// TodayWords.stripLine(response, checkIn: nil, locale: locale)  // overline "Today · on Garmin Connect"
/// TodayWords.rows(response, checkIn: .waiting, locale: locale)   // the day, as the server orders it
/// ```
public enum TodayWords {
    /// The strip's line for the day shown: when and where, the session with its length after it,
    /// the count of its sessions, or the note of a day with none; and the sentence VoiceOver reads.
    /// While the day's check-in waits for an answer (``checkInWaits(_:checkIn:)``), the overline
    /// says so in place of where the session lives, which the sheet still shows.
    public static func stripLine(
        _ response: TodayResponse, checkIn: TodayCheckIn?, locale: Locale
    ) -> PlanWords.StripLine {
        let when = whenWord(response, locale: locale)
        let waiting = checkInWaits(response, checkIn: checkIn)
        let sessions = response.sessions
        let title: String
        let suffix: String?
        let overline: String
        let spoken: String
        if case .sessions = response.plan, sessions.count == 1, let session = sessions.first {
            title = session.title
            suffix = PlanWords.length(seconds: session.durationSeconds, locale: locale)
            overline = waiting ? asking(when, locale: locale) : placed(when, session.placements, locale: locale)
            // The strip cuts the overline to two lines at accessibility sizes, so the spoken
            // sentence carries where the session lives as well.
            spoken = placed(
                PlanWords.joined(title, suffix, locale: locale), session.placements, locale: locale)
        } else if let note = PlanWords.note(for: response.plan) {
            title = PlanWords.resolve(note, locale: locale)
            suffix = nil
            spoken = title
            overline = waiting ? asking(when, locale: locale) : when
        } else {
            title = PlanWords.resolve(L10n.Companion.Today.sessions(count: sessions.count), locale: locale)
            suffix = nil
            spoken = title
            overline = waiting ? asking(when, locale: locale) : when
        }
        let sentence =
            response.showsTomorrow
            ? L10n.Companion.Today.Strip.a11yTomorrow(weekday: weekday(response, locale: locale), session: spoken)
            : L10n.Companion.Today.Strip.a11yToday(session: spoken)
        return PlanWords.StripLine(
            overline: overline, title: title, suffix: suffix, spoken: PlanWords.resolve(sentence, locale: locale))
    }

    /// The strip's line while there is no answer to read a day from: `status` is the sentence
    /// (loading, or the read failed). VoiceOver reads it inside the strip's own sentence, which
    /// ends on its own, so the status loses its closing stop there.
    public static func statusLine(_ status: LocalizedStringResource, locale: Locale) -> PlanWords.StripLine {
        let text = PlanWords.resolve(status, locale: locale)
        var spoken = Substring(text)
        while let last = spoken.last, last == "." || last == "…" {
            spoken = spoken.dropLast()
        }
        return PlanWords.StripLine(
            title: text, suffix: nil,
            spoken: PlanWords.resolve(L10n.Companion.Today.Strip.a11yToday(session: String(spoken)), locale: locale))
    }

    /// What VoiceOver adds after the strip's sentence: that the day's check-in waits for an answer,
    /// and that a provider refresh failed; `nil` when neither is so.
    public static func stripAttention(_ response: TodayResponse, checkIn: TodayCheckIn?, locale: Locale) -> String? {
        var parts: [String] = []
        if checkInWaits(response, checkIn: checkIn) {
            parts.append(PlanWords.resolve(L10n.Companion.Today.Strip.a11yCheckIn, locale: locale))
        }
        if let failure = response.sync.failure {
            parts.append(
                PlanWords.resolve(L10n.Companion.Today.Sync.failedShort(provider: failure.providerName), locale: locale)
            )
        }
        return parts.isEmpty ? nil : parts.formatted(.list(type: .and).locale(locale))
    }

    /// Whether the day shown asks a check-in, and it waits for the athlete's answer: what the strip
    /// marks. A check-in the cadence does not ask on the day is not called for, whatever its state.
    public static func checkInWaits(_ response: TodayResponse, checkIn: TodayCheckIn?) -> Bool {
        guard checkIn == .waiting else {
            return false
        }
        return response.timeline.contains {
            if case .checkIn = $0 {
                return true
            }
            return false
        }
    }

    /// The heading of the sheet's day when it is not today: "Tomorrow · Tuesday"; `nil` for today.
    public static func dayHeading(_ response: TodayResponse, locale: Locale) -> String? {
        response.showsTomorrow
            ? PlanWords.resolve(
                L10n.Companion.Today.Strip.tomorrow(weekday: weekday(response, locale: locale)), locale: locale)
            : nil
    }

    /// The day's timeline rows, in the order the server lives the day in. An entry this build does
    /// not know, and a session the answer does not hold, leave no row. The check-in's row says
    /// where `checkIn` stands, the check-in's own state for the day shown; `nil` leaves it saying
    /// only that the check-in is asked, as for a day the check-in's state is not about.
    public static func rows(_ response: TodayResponse, checkIn: TodayCheckIn?, locale: Locale) -> [TodayRow] {
        var rows: [TodayRow] = []
        for entry in response.timeline {
            if let row = row(entry, in: response, checkIn: checkIn, id: rows.count, locale: locale) {
                rows.append(row)
            }
        }
        return rows
    }

    /// A session's facts under its title: its length and its intensity, each when the plan gives it.
    public static func facts(_ session: TodaySession, locale: Locale) -> String? {
        let length = PlanWords.length(seconds: session.durationSeconds, locale: locale)
        let intensity = session.intensity.isEmpty ? nil : session.intensity
        guard let first = length ?? intensity else {
            return nil
        }
        return PlanWords.joined(first, length == nil ? nil : intensity, locale: locale)
    }

    /// Where a session lives: one line per calendar holding it, and since when; the one line that
    /// says it is on none when it is on none.
    public static func placements(_ session: TodaySession, in response: TodayResponse, locale: Locale) -> [String] {
        guard !session.placements.isEmpty else {
            return [PlanWords.resolve(L10n.Companion.Today.Placement.none, locale: locale)]
        }
        return session.placements.map {
            PlanWords.resolve(
                L10n.Companion.Today.Placement.onSince(
                    provider: $0.providerName, time: moment($0.since, in: response, locale: locale)),
                locale: locale)
        }
    }

    /// The sentence VoiceOver reads for a session's structure chart: its steps in order.
    public static func structure(_ session: TodaySession, locale: Locale) -> String {
        let steps = SessionStructure.blocks(session.steps).flatMap { block -> [String] in
            switch block {
            case .single(let step):
                return [PlanWords.stepLine(step, locale: locale)]
            case .set(let repeats, let steps):
                guard let first = steps.first else {
                    return []
                }
                let head = L10n.Companion.Today.stepRepeat(
                    count: repeats, step: PlanWords.stepLine(first, locale: locale))
                return [PlanWords.resolve(head, locale: locale)]
                    + steps.dropFirst().map {
                        PlanWords.stepLine($0, locale: locale)
                    }
            }
        }
        return PlanWords.resolve(
            L10n.Companion.Today.structureA11y(steps: steps.formatted(.list(type: .and).locale(locale))),
            locale: locale)
    }

    /// The line about whether the athlete's data is current: the failed refresh when there is one,
    /// else when a provider last synced; `nil` when nothing ever synced and nothing failed.
    public static func syncLine(_ response: TodayResponse, locale: Locale) -> SyncLine? {
        if let failure = response.sync.failure {
            let text =
                failure.lastSyncedAt.map {
                    L10n.Companion.Today.Sync.failed(
                        provider: failure.providerName, when: moment($0, in: response, locale: locale))
                } ?? L10n.Companion.Today.Sync.failedNever(provider: failure.providerName)
            return SyncLine(text: PlanWords.resolve(text, locale: locale), tone: .failed)
        }
        return response.sync.asOf.map {
            SyncLine(
                text: PlanWords.resolve(
                    L10n.Companion.Today.Sync.asOf(when: moment($0, in: response, locale: locale)), locale: locale),
                tone: .current)
        }
    }

    // MARK: - Pieces

    private static func row(
        _ entry: TodayEntry, in response: TodayResponse, checkIn: TodayCheckIn?, id: Int, locale: Locale
    ) -> TodayRow? {
        switch entry {
        case .checkIn(let when):
            return checkInRow(due: when, state: checkIn, in: response, id: id, locale: locale)
        case .planPublished(let when, let coach):
            let text = PlanWords.resolve(
                coach.map { L10n.Companion.Today.Timeline.planUpdated(coach: $0) }
                    ?? L10n.Companion.Today.Timeline.planUpdatedUnnamed,
                locale: locale)
            return TodayRow(
                id: id, text: text, time: time(when, in: response, locale: locale), marker: .noted, spoken: text)
        case .session(let position):
            guard let session = response.session(at: position) else {
                return nil
            }
            let line = PlanWords.joined(
                session.title, PlanWords.length(seconds: session.durationSeconds, locale: locale), locale: locale)
            return TodayRow(
                id: id, text: session.title, time: nil, marker: .upcoming,
                spoken: PlanWords.resolve(L10n.Companion.Today.a11yUpcoming(title: line), locale: locale),
                session: session)
        case .activity(let activity):
            return TodayRow(
                id: id, text: PlanWords.activityLine(activity, locale: locale),
                time: PlanWords.startTime(activity, locale: locale, timeZone: response.timeZone), marker: .done,
                spoken: PlanWords.doneSentence(activity, locale: locale))
        case .unrecognised:
            return nil
        }
    }

    /// The check-in's row: the hour it is due from while it waits or when its state is not known,
    /// the hour it was answered once it was. A row the athlete can act on opens the check-in.
    private static func checkInRow(
        due: Date?, state: TodayCheckIn?, in response: TodayResponse, id: Int, locale: Locale
    ) -> TodayRow {
        let dueTime = due.map { time($0, in: response, locale: locale) }
        let edit = PlanWords.resolve(L10n.Companion.CheckIn.editLabel, locale: locale)
        let text: String
        switch state {
        case nil:
            text = PlanWords.resolve(L10n.Companion.Today.Timeline.checkIn, locale: locale)
            return TodayRow(id: id, text: text, time: dueTime, marker: .noted, spoken: text)
        case .waiting:
            text = PlanWords.resolve(L10n.Companion.Today.Timeline.checkInWaiting, locale: locale)
            return TodayRow(id: id, text: text, time: dueTime, marker: .upcoming, spoken: text, opensCheckIn: true)
        case .unsent(let given):
            // Given, and not on the server yet: neither a check nor a task to do.
            text = PlanWords.resolve(L10n.Companion.Today.Timeline.checkInUnsent, locale: locale)
            return TodayRow(
                id: id, text: text, time: time(given, in: response, locale: locale), marker: .noted, spoken: text,
                opensCheckIn: true, hint: edit)
        case .answered(let given, let changeableUntil):
            text = PlanWords.resolve(L10n.Companion.Today.Timeline.checkInAnswered, locale: locale)
            let opens = changeableUntil != nil
            return TodayRow(
                id: id, text: text, time: time(given, in: response, locale: locale), marker: .done, spoken: text,
                opensCheckIn: opens, hint: opens ? edit : nil)
        }
    }

    /// The strip's overline while the day's check-in waits: `when`, then that it waits.
    private static func asking(_ when: String, locale: Locale) -> String {
        PlanWords.resolve(L10n.Companion.Today.Strip.checkIn(when: when), locale: locale)
    }

    private static func whenWord(_ response: TodayResponse, locale: Locale) -> String {
        PlanWords.resolve(
            response.showsTomorrow
                ? L10n.Companion.Today.Strip.tomorrow(weekday: weekday(response, locale: locale))
                : L10n.Companion.Today.Strip.today,
            locale: locale)
    }

    private static func weekday(_ response: TodayResponse, locale: Locale) -> String {
        PlanFormat.date(response.day.date, .dateTime.weekday(.wide), locale: locale)
    }

    /// `lead`, then the calendars the session lives on; just `lead` when it lives on none.
    private static func placed(_ lead: String, _ placements: [TodayPlacement], locale: Locale) -> String {
        guard !placements.isEmpty else {
            return lead
        }
        let names = placements.map(\.providerName).formatted(.list(type: .and).locale(locale))
        return PlanWords.resolve(L10n.Companion.Today.Strip.placed(when: lead, places: names), locale: locale)
    }

    private static func time(_ instant: Date, in response: TodayResponse, locale: Locale) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        style.timeZone = response.timeZone
        return instant.formatted(style)
    }

    /// An instant in the account's zone: its time alone when it falls on the athlete's today,
    /// else its weekday and time.
    private static func moment(_ instant: Date, in response: TodayResponse, locale: Locale) -> String {
        guard CivilDate(instant, in: response.timeZone) != response.today else {
            return time(instant, in: response, locale: locale)
        }
        var style = Date.FormatStyle(locale: locale).weekday(.abbreviated).hour().minute()
        style.timeZone = response.timeZone
        return instant.formatted(style)
    }
}
