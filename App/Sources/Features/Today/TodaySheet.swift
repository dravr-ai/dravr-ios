// ABOUTME: Today, one thumb away: the strip above the composer, and the sheet it opens with Today and the week.
// ABOUTME: The strip and Today read one TodayStore (GET /api/me/today); the week reads the PlanStore's calendar.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// The strip above the composer: the day the server shows, which opens the Today sheet.
struct TodayStripButton: View {
    let store: TodayStore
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
            return TodayWords.stripLine(response, locale: locale)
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

    /// Whether the read failed, or a provider refresh did: the strip's dot says there is something to read.
    private var needsAttention: Bool {
        store.state.isFailure || store.response?.sync.failure != nil
    }

    /// What VoiceOver adds after the strip's sentence: the failed read, else the failed refresh.
    private var attention: String? {
        if store.state.isFailure, store.response != nil {
            return PlanWords.resolve(L10n.Companion.Today.loadFailed, locale: locale)
        }
        return store.response.flatMap { TodayWords.stripFailure($0, locale: locale) }
    }
}

/// The Today sheet: the day the server shows, and the week around it.
struct TodaySheet: View {
    /// The sheet's two views.
    enum Pane: Hashable {
        case today
        case week
    }

    let today: TodayStore
    let plan: PlanStore
    @State private var pane = Pane.today
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale

    var body: some View {
        SheetScaffold(
            title: PlanWords.resolve(title, locale: locale), onConfirm: { dismiss() },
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
                case .today: TodayContent(store: today)
                case .week: WeekContent(store: plan)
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

    var body: some View {
        if let response = store.response {
            if store.state.isFailure {
                StatusLine(String(localized: L10n.Companion.Today.loadFailed), tone: .warning)
            }
            TodayPane(response: response)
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

/// The Week view of the sheet. The week is read when the view opens and kept current while it is
/// on screen: at the athlete's midnight, and when the app returns to the foreground.
private struct WeekContent: View {
    let store: PlanStore

    var body: some View {
        Group {
            if let snapshot = store.snapshot {
                if store.state.isFailure {
                    StatusLine(String(localized: L10n.Companion.Today.loadFailed), tone: .warning)
                }
                WeekPane(snapshot: snapshot)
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
        .task { await store.refresh() }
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
