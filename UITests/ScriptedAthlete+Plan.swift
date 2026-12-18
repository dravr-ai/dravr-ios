// ABOUTME: The scripted athlete's plan reads: none, a broken body, or the recorded week dated around the account's own today.
// ABOUTME: The account's today is the real date in the account's zone, so a device set to another zone reads another day.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

extension ScriptedAthlete {
    /// How the plan reads behind the Today strip answer.
    enum PlanAnswer: Sendable {
        /// The recorded athlete with no plan.
        case none
        /// The recorded plan week, dated around the account's today in `zone`, today being
        /// `dayOffset` days after the real date there.
        case zoned(TimeZone)
        /// The same plan on a day it keeps free: Today answers a rest day.
        case rest(TimeZone)
        /// A broken answer, never "no plan": the training-plan body has no `plan` key and Today's
        /// has no `sync`.
        case broken
    }

    /// The recorded plan week's sessions, by the day they fall on around the real date in the
    /// account's zone: the day before, that day, and the day after. Only the dates are the script's.
    static let sessionYesterday = "Steady run, 50 min"
    static let sessionToday = "Long run, 90 min"
    static let sessionTomorrow = "Easy run, 40 min"

    /// The plan behind the Today strip.
    func plan(_ request: ServedRequest, answer given: PlanAnswer, dayOffset: Int) -> ServedResponse? {
        // The plan reads behind a rest day are the same week; only Today says the day is kept free.
        let answer: PlanAnswer = if case .rest(let zone) = given { .zoned(zone) } else { given }
        switch (request.method, request.path, answer) {
        case ("GET", "/api/me/training-plan", .none):
            return .json(200, Recorded.data("training-plan"))
        case ("GET", "/api/me/calendar", .none):
            return .json(200, Recorded.data("calendar"))
        case ("GET", "/api/me/training-plan", .broken):
            var body = Recorded.object("training-plan")
            body["plan"] = nil
            return .json(200, Recorded.encode(body))
        case ("GET", "/api/me/calendar", .broken):
            return .json(200, Recorded.data("calendar"))
        case ("GET", "/api/me/training-plan", .zoned(let zone)):
            let week = ZonedWeek(zone: zone, dayOffset: dayOffset)
            var body = Recorded.object("planathlete.training-plan")
            var plan = body["plan"] as? [String: Any] ?? [:]
            plan["weeks"] = week.weeks(
                from: week.monday(of: week.today), through: week.monday(of: week.today).adding(6))
            body["plan"] = plan
            body["today"] = week.today.text
            return .json(200, Recorded.encode(body))
        case ("GET", "/api/me/calendar", .zoned(let zone)):
            let week = ZonedWeek(zone: zone, dayOffset: dayOffset)
            let from = request.query["from"].flatMap(Day.init) ?? week.monday(of: week.today)
            let last = request.query["to"].flatMap(Day.init) ?? from.adding(6)
            var body = Recorded.object("planathlete.calendar-this-week")
            body["today"] = week.today.text
            body["time_zone"] = zone.identifier
            body["from"] = from.text
            body["to"] = last.text
            body["history_start"] = week.today.adding(-90).text
            body["plan_weeks"] = week.weeks(from: from, through: last)
            return .json(200, Recorded.encode(body))
        default:
            return nil
        }
    }
}

/// A civil date, as the plan routes write one.
struct Day: Equatable, Comparable {
    let date: Date
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()

    init(_ date: Date) {
        self.date = Self.calendar.startOfDay(for: date)
    }

    init?(_ text: String) {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
            let date = Self.calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        else {
            return nil
        }
        self.date = date
    }

    /// The day `days` later.
    func adding(_ days: Int) -> Self {
        Self(Self.calendar.date(byAdding: .day, value: days, to: date) ?? date)
    }

    /// `YYYY-MM-DD`.
    var text: String {
        date.formatted(.iso8601.year().month().day())
    }

    /// 1 for Monday through 7 for Sunday.
    var isoWeekday: Int {
        (Self.calendar.component(.weekday, from: date) + 5) % 7 + 1
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.date < rhs.date
    }
}

/// The recorded plan week laid around the real date in the account's zone.
struct ZonedWeek {
    /// The real date in the account's zone, which the sessions are laid around.
    let base: Day
    /// The account's today: ``base``, `dayOffset` days on.
    let today: Day

    init(zone: TimeZone, dayOffset: Int, now: Date = .now) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        base = Day("\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)") ?? Day(now)
        today = base.adding(dayOffset)
    }

    /// The Monday of the week holding `day`.
    func monday(of day: Day) -> Day {
        day.adding(1 - day.isoWeekday)
    }

    /// The recorded week objects for every week from `from` through `last`, each holding the recorded
    /// sessions that fall in it, re-dated to the day before ``base``, ``base`` and the day after.
    func weeks(from: Day, through last: Day) -> [[String: Any]] {
        let recorded =
            (Recorded.object("planathlete.calendar-this-week")["plan_weeks"] as? [[String: Any]])?.first ?? [:]
        let sessions = recorded["days"] as? [[String: Any]] ?? []
        let byName = Dictionary(
            sessions.map { ($0["workout"] as? String ?? "", $0) }, uniquingKeysWith: { first, _ in first })
        let placed: [(Day, String)] = [
            (base.adding(-1), ScriptedAthlete.sessionYesterday), (base, ScriptedAthlete.sessionToday),
            (base.adding(1), ScriptedAthlete.sessionTomorrow),
        ]
        var weeks: [[String: Any]] = []
        var monday = monday(of: from)
        while monday <= last {
            let sunday = monday.adding(6)
            var week = recorded
            week["week_start"] = monday.text
            week["current"] = monday == self.monday(of: today)
            week["days"] = placed.filter { $0.0 >= monday && $0.0 <= sunday }.compactMap { day, name in
                byName[name].map { session in
                    var dated = session
                    dated["date"] = day.text
                    return dated
                }
            }
            weeks.append(week)
            monday = monday.adding(7)
        }
        return weeks
    }
}
