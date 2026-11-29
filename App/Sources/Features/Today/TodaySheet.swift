// ABOUTME: Today, one thumb away: the strip above the composer, and the sheet it opens with Today and the week.
// ABOUTME: Both read the athlete's plan from one PlanStore; the words come from DravrPlan's PlanWords.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// The strip above the composer: today's session, which opens the Today sheet.
struct TodayStripButton: View {
    let store: PlanStore
    let open: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        let line = self.line
        TodayStrip(
            overline: PlanWords.resolve(L10n.Companion.Today.Strip.today, locale: locale),
            title: line.title,
            suffix: line.suffix,
            tone: store.state.isFailure ? .warning : nil,
            accessibilityLabel: PlanWords.resolve(
                L10n.Companion.Today.Strip.a11yToday(session: line.spoken), locale: locale),
            action: open)
    }

    /// What the strip says: the day's line once a plan is held, else the one line of the read's state.
    private var line: PlanWords.StripLine {
        if let snapshot = store.snapshot {
            return PlanWords.stripLine(DayPlan(snapshot.todayDay), locale: locale)
        }
        let note = PlanWords.resolve(
            store.state.isFailure ? L10n.Companion.Today.loadFailed : L10n.Common.loading, locale: locale)
        return PlanWords.StripLine(title: note, suffix: nil, spoken: note)
    }
}

/// The Today sheet: the day's recorded workouts and planned sessions, and the week around it.
struct TodaySheet: View {
    /// The sheet's two views.
    enum Pane: Hashable {
        case today
        case week
    }

    let store: PlanStore
    @State private var pane = Pane.today
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale

    var body: some View {
        SheetScaffold(
            title: PlanWords.resolve(title, locale: locale), onConfirm: { dismiss() },
            refresh: { [store] in await store.refresh() },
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
                content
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

    @ViewBuilder private var content: some View {
        if let snapshot = store.snapshot {
            if store.state.isFailure {
                StatusLine(String(localized: L10n.Companion.Today.loadFailed), tone: .warning)
            }
            switch pane {
            case .today: TodayPane(snapshot: snapshot)
            case .week: WeekPane(snapshot: snapshot)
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
