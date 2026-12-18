// ABOUTME: Today, one thumb away: the strip above the composer, and the sheet it opens with Today and the week.
// ABOUTME: The strip and Today read one TodayStore (GET /api/me/today) and the check-in's state; the week reads the PlanStore's calendar.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// The strip above the composer: the day the server shows, which opens the Today sheet.
///
/// A check-in waiting for its answer is marked on the strip, which still opens Today: the strip
/// names the day's session, and Today puts the check-in on its first row, one tap from there.
struct TodayStripButton: View {
    let store: TodayStore
    /// The person's check-in, whose waiting the strip marks.
    let checkIn: CheckInStore
    let open: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        let line = self.line
        TodayStrip(
            overline: line.overline ?? PlanWords.resolve(L10n.Companion.Today.Strip.today, locale: locale),
            title: line.title, suffix: line.suffix, tone: needsAttention ? .warning : nil, bars: bars,
            accessibilityLabel: line.spoken, accessibilityValue: attention, action: open)
    }

    /// What the strip says: the day's line once it is held, else the one line of the read's state.
    private var line: PlanWords.StripLine {
        if let response = store.response {
            return TodayWords.stripLine(response, checkIn: checkIn.standing(on: response), locale: locale)
        }
        return TodayWords.statusLine(
            store.state.isFailure ? L10n.Companion.Today.loadFailed : L10n.Common.loading, locale: locale)
    }

    /// The structure of the day's one session, as the glyph at the strip's end.
    private var bars: [StructureChart.Bar] {
        guard let response = store.response, response.sessions.count == 1, let session = response.sessions.first else {
            return []
        }
        return SessionStructure.bars(session.steps).map { StructureChart.Bar(seconds: $0.seconds, isWork: $0.isWork) }
    }

    /// Whether the read failed, a provider refresh did, or the day's check-in waits for its answer:
    /// the strip's dot says there is something waiting on the athlete.
    private var needsAttention: Bool {
        guard let response = store.response else {
            return store.state.isFailure
        }
        return store.state.isFailure || response.sync.failure != nil
            || TodayWords.checkInWaits(response, checkIn: checkIn.standing(on: response))
    }

    /// What VoiceOver adds after the strip's sentence: the failed read, else the waiting check-in
    /// and the failed refresh.
    private var attention: String? {
        if store.state.isFailure, store.response != nil {
            return PlanWords.resolve(L10n.Companion.Today.loadFailed, locale: locale)
        }
        return store.response.flatMap {
            TodayWords.stripAttention($0, checkIn: checkIn.standing(on: $0), locale: locale)
        }
    }
}

/// The Today sheet: the day the server shows, and the week around it.
///
/// It only reads, so it closes with the system's close button, like every sheet that asks nothing.
struct TodaySheet: View {
    /// The sheet's two views.
    enum Pane: Hashable {
        case today
        case week
    }

    let today: TodayStore
    let plan: PlanStore
    /// The person's check-in, whose row heads the day.
    let checkIn: CheckInStore
    /// Opens the check-in in this sheet's place.
    let openCheckIn: () -> Void
    @State private var pane: Pane
    /// The Monday of the week the Week view shows; `nil` for the week holding today. Kept here, so
    /// a switch to Today and back finds the week the athlete paged to.
    @State private var week: CivilDate?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale

    /// Creates the sheet, open on `pane`, its Week view on the week starting on the Monday of
    /// `week`, or on the week holding today for `nil`.
    init(
        today: TodayStore, plan: PlanStore, checkIn: CheckInStore, openCheckIn: @escaping () -> Void,
        pane: Pane = .today, week: CivilDate? = nil
    ) {
        self.today = today
        self.plan = plan
        self.checkIn = checkIn
        self.openCheckIn = openCheckIn
        _pane = State(initialValue: pane)
        _week = State(initialValue: week?.mondayOfWeek)
    }

    var body: some View {
        SheetScaffold(
            title: PlanWords.resolve(title, locale: locale), onClose: { dismiss() },
            refresh: { [today, plan, pane] in
                switch pane {
                case .today: await today.refresh()
                case .week: await plan.refresh()
                }
            },
            principal: {
                // At the accessibility sizes the bar is too narrow for the switcher: it moves to the
                // top of the body, full width, as the large-type board draws it.
                if !dynamicTypeSize.isAccessibilitySize {
                    switcher
                }
            },
            content: {
                if dynamicTypeSize.isAccessibilitySize {
                    switcher
                }
                switch pane {
                case .today: TodayContent(store: today, checkIn: checkIn, openCheckIn: openCheckIn)
                case .week: WeekContent(store: plan, week: $week)
                }
            }
        )
    }

    private var title: LocalizedStringResource {
        switch pane {
        case .today: L10n.Companion.Today.tabToday
        case .week: L10n.Companion.Today.tabWeek
        }
    }

    private var switcher: some View {
        ViewSwitcher(
            String(localized: L10n.Companion.Today.viewPicker), selection: $pane,
            options: [
                .init(.today, String(localized: L10n.Companion.Today.tabToday)),
                .init(.week, String(localized: L10n.Companion.Today.tabWeek)),
            ])
    }
}

/// The Today view of the sheet: the held day, or the state of the read that has none.
private struct TodayContent: View {
    let store: TodayStore
    let checkIn: CheckInStore
    let openCheckIn: () -> Void

    var body: some View {
        if let response = store.response {
            if store.state.isFailure {
                StatusLine(String(localized: L10n.Companion.Today.loadFailed), tone: .warning)
            }
            // Drawn again when an answer's window to change it closes, so its row stops opening the
            // check-in then, with nothing to refresh.
            TimelineView(.explicit(Self.windowEnd(checkIn.standing(on: response)))) { _ in
                TodayPane(response: response, checkIn: checkIn.standing(on: response), openCheckIn: openCheckIn)
            }
        } else if store.state.isFailure {
            ContentState(
                .failure, symbol: "calendar.badge.exclamationmark",
                title: String(localized: L10n.Companion.Today.loadFailed)
            ) {
                Button(String(localized: L10n.Common.retry)) {
                    Task { await store.refresh() }
                }
            }
        } else {
            LoadingState(String(localized: L10n.Common.loading))
        }
    }

    /// When the window to change the check-in's answer closes, while it is open.
    private static func windowEnd(_ standing: TodayCheckIn?) -> [Date] {
        guard case .answered(_, let changeableUntil?) = standing else {
            return []
        }
        return [changeableUntil]
    }
}

/// The Week view of the sheet. The week asked for is read when the view opens and each time the
/// athlete pages, and kept current while it is on screen: at the athlete's midnight, and when the
/// app returns to the foreground.
private struct WeekContent: View {
    let store: PlanStore
    /// The Monday of the week shown; `nil` for the week holding today.
    @Binding var week: CivilDate?

    var body: some View {
        Group {
            if let snapshot = store.snapshot {
                WeekPane(
                    snapshot: snapshot, asked: week, isFailure: store.state.isFailure, page: { week = $0 },
                    retry: { Task { await store.refresh() } })
            } else if store.state.isFailure {
                ContentState(
                    .failure, symbol: "calendar.badge.exclamationmark",
                    title: String(localized: L10n.Companion.Today.loadFailed)
                ) {
                    Button(String(localized: L10n.Common.retry)) {
                        Task { await store.refresh() }
                    }
                }
            } else {
                LoadingState(String(localized: L10n.Common.loading))
            }
        }
        .task(id: week) { await store.show(week: week) }
        .task(id: store.timeZone) { await store.followMidnight() }
        .task { await store.follow([UIApplication.willEnterForegroundNotification]) }
    }
}

extension PlanLoadState {
    /// Whether the last read failed.
    fileprivate var isFailure: Bool {
        if case .failed = self {
            return true
        }
        return false
    }
}
