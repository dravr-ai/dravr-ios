// ABOUTME: The Today view of the sheet: the day's timeline as the server orders it, then each planned session, or rest, as its headline.
// ABOUTME: Recorded and planned sit side by side; the check-in's row says where it stands and opens it while it can be answered.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// The athlete's Today, as the last read of `GET /api/me/today` holds it.
struct TodayPane: View {
    /// The symbol a rest day's headline stands under.
    private static let restSymbol = "sofa.fill"

    let response: TodayResponse
    /// Where the day's check-in stands, from the check-in's own read; `nil` when the day shown is
    /// not the one it is for.
    let checkIn: TodayCheckIn?
    /// Opens the check-in, to answer it or change the answer: what its row does while it can.
    let openCheckIn: () -> Void
    /// Opens a planned session, where the athlete changes it.
    let openSession: (TodaySession) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        let rows = TodayWords.rows(response, checkIn: checkIn, locale: locale)
        let sync = TodayWords.syncLine(response, locale: locale)
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.medium) {
            // A failed refresh heads the day, where it is seen; a current sync is a footnote.
            if let sync, sync.tone == .failed {
                StatusLine(sync.text, tone: .warning)
            }
            if let heading = TodayWords.dayHeading(response, locale: locale) {
                SectionHeader(heading)
            }
            if !rows.isEmpty {
                timeline(rows)
            }
            // Rest is the day's own plan, so it heads the day where a session would; no plan, or a
            // day the plan says nothing about, is a note.
            if case .rest = response.plan {
                SessionSection(
                    title: PlanWords.resolve(L10n.Companion.Today.rest, locale: locale), symbol: Self.restSymbol,
                    detail: PlanWords.resolve(L10n.Companion.Today.restDetail, locale: locale),
                    showsLeadingRule: !rows.isEmpty)
            } else if let note = PlanWords.note(for: response.plan) {
                StatusLine(PlanWords.resolve(note, locale: locale), tone: .neutral)
            }
            ForEach(response.sessions) { session in
                SessionSection(
                    title: session.title, detail: TodayWords.facts(session, locale: locale),
                    notes: TodayWords.placements(session, in: response, locale: locale),
                    showsLeadingRule: !rows.isEmpty,
                    open: { openSession(session) },
                    lead: { structure(of: session) },
                    rows: {
                        ForEach(Array(SessionStructure.blocks(session.steps).enumerated()), id: \.offset) { _, block in
                            SessionBlockRow(block: block)
                        }
                    })
            }
            if let sync, sync.tone == .current {
                StatusLine(sync.text, tone: .neutral)
            }
        }
    }

    /// The day as the server lives it: each row under its marker, with its time in the account's
    /// zone. A session has no time of its own, so its time column is empty.
    private func timeline(_ rows: [TodayRow]) -> some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.smMd) {
            ForEach(rows) { row in
                TimelineRow(
                    row.text, time: row.time, state: row.marker.state, accessibilityLabel: row.spoken,
                    accessibilityHint: row.hint, action: action(of: row))
            }
        }
    }

    /// What a tap on the row does: the check-in's opens it while the athlete can answer it or change
    /// the answer, and a session's opens the session. The other rows only say what happened.
    private func action(of row: TodayRow) -> (() -> Void)? {
        if let session = row.session {
            return { openSession(session) }
        }
        return row.opensCheckIn ? openCheckIn : nil
    }

    /// The session's structure as bars; nothing for a session whose steps carry no length.
    @ViewBuilder private func structure(of session: TodaySession) -> some View {
        let bars = SessionStructure.bars(session.steps).map {
            StructureChart.Bar(seconds: $0.seconds, isWork: $0.isWork)
        }
        if !bars.isEmpty {
            StructureChart(bars: bars, accessibilityLabel: TodayWords.structure(session, locale: locale))
                .padding(.vertical, BorealTokens.Spacing.smMd)
        }
    }
}

extension TodayMarker {
    /// The marker the timeline draws for it.
    fileprivate var state: TimelineRow.State {
        switch self {
        case .done: .done
        case .upcoming: .upcoming
        case .noted: .noted
        }
    }
}
