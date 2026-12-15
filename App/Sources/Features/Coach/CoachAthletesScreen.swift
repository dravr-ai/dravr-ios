// ABOUTME: The coach's Athlètes: the roster in the server's order, each athlete opening their room, a page at a time.
// ABOUTME: An athlete who stopped sharing is listed and says so, and opens nothing: the coaching gates would refuse it.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The roster.
struct CoachAthletesScreen: View {
    let roster: CoachRosterModel
    /// Opens an athlete's room.
    let open: (RosterAthlete) -> Void

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(BorealTokens.Colors.surface)
            .navigationTitle(Text(L10n.Companion.Coach.tabAthletes))
            .navigationBarTitleDisplayMode(.large)
    }

    @ViewBuilder private var content: some View {
        if let athletes = roster.roster.value?.athletes {
            if athletes.isEmpty {
                ContentState(
                    .empty, symbol: "person.2", title: String(localized: L10n.Companion.Coach.Athletes.empty))
            } else {
                List {
                    ForEach(athletes) { athlete in
                        row(athlete)
                    }
                    if roster.roster.value?.nextOffset != nil {
                        more
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .refreshable { await roster.load() }
            }
        } else if roster.roster.error != nil {
            ContentState(
                .failure, symbol: "exclamationmark.bubble",
                title: String(localized: L10n.Companion.Coach.Athletes.loadFailed)
            ) {
                Button(String(localized: L10n.Common.retry)) {
                    Task { await roster.load() }
                }
                .buttonStyle(BorealPillButtonStyle(.filled))
            }
        } else {
            LoadingState(String(localized: L10n.Common.loading))
        }
    }

    @ViewBuilder private func row(_ athlete: RosterAthlete) -> some View {
        let label = RoomRow(
            name: athlete.name, avatar: .initials(Initial.of(athlete.name)), preview: preview(athlete),
            showsWholePreview: !athlete.status.sharesWithCoach)
        Group {
            if athlete.status.sharesWithCoach {
                Button {
                    open(athlete)
                } label: {
                    label
                }
                .buttonStyle(.plain)
            } else {
                label
            }
        }
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(BorealTokens.Colors.ghostBorderFaint)
    }

    /// The line under the name: the athlete's groups, that they have not agreed to the Terms, or
    /// that they do not share with the coach.
    private func preview(_ athlete: RosterAthlete) -> String {
        if athlete.status == .termsPending {
            return String(localized: L10n.CoachHome.Roster.noShareTermsPending)
        }
        guard athlete.status.sharesWithCoach else {
            return String(localized: L10n.Companion.Coach.Athletes.notSharing)
        }
        return athlete.groups.map(\.name).formatted(.list(type: .and))
    }

    /// The next page: read when it scrolls into view, or on a tap after a failed read, which says
    /// why it failed above the pill that reads it again.
    @ViewBuilder private var more: some View {
        VStack(spacing: BorealTokens.Spacing.small) {
            if let failure = roster.moreError, !roster.isLoadingMore {
                StatusLine(
                    String(localized: failure.apiError?.failureMessage ?? L10n.Companion.Coach.Athletes.loadFailed),
                    tone: .error)
            }
            HStack {
                Spacer()
                if roster.isLoadingMore {
                    ProgressView()
                } else {
                    Button(String(localized: L10n.Companion.Coach.Athletes.loadMore)) {
                        Task { await roster.loadMore() }
                    }
                    .buttonStyle(BorealPillButtonStyle(.neutral))
                }
                Spacer()
            }
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .task(id: roster.roster.value?.athletes.count) {
            guard roster.moreError == nil else {
                return
            }
            await roster.loadMore()
        }
    }
}
