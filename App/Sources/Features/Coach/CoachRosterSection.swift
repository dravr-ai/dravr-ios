// ABOUTME: « Tous tes athlètes », under the coach's day: every athlete who shares, each opening their room, the next page as it nears.
// ABOUTME: A dot marks an athlete whose room words the coach has not read; one who stopped sharing says so and opens nothing.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The roster, for a screen that scrolls it: the rows are made as they come into view, and the
/// shell around it shows this only to an account whose roster has answered.
struct CoachRosterSection: View {
    let roster: CoachRosterModel
    let unread: CoachUnreadModel
    /// Opens an athlete's room.
    let open: (RosterAthlete) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            SectionHeader(String(localized: L10n.Companion.Coach.Athletes.all))
            if let athletes = roster.roster.value?.athletes, !athletes.isEmpty {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(athletes) { athlete in
                        row(athlete)
                        Divider().overlay(BorealTokens.Colors.ghostBorderFaint)
                    }
                    if roster.roster.value?.nextOffset != nil {
                        more
                    }
                }
            } else {
                Text(L10n.Companion.Coach.Athletes.empty)
                    .borealText(.callout)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .padding(.horizontal, BorealTokens.Spacing.extraSmall)
            }
        }
    }

    @ViewBuilder private func row(_ athlete: RosterAthlete) -> some View {
        let label = RoomRow(
            name: athlete.name, avatar: .initials(Initial.of(athlete.name)), preview: preview(athlete),
            showsWholePreview: !athlete.status.sharesWithCoach, hasUnread: unread.groupID(of: athlete.userID) != nil,
            unreadLabel: String(localized: L10n.Companion.Coach.Athletes.unreadRow)
        )
        .padding(.horizontal, BorealTokens.Spacing.extraSmall)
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
    private var more: some View {
        VStack(spacing: BorealTokens.Spacing.small) {
            if let failure = roster.moreError, !roster.isLoadingMore {
                StatusLine(
                    String(localized: failure.apiError?.failureMessage ?? L10n.Companion.Coach.Athletes.loadFailed),
                    tone: .error)
            }
            if roster.isLoadingMore {
                ProgressView()
            } else {
                Button(String(localized: L10n.Companion.Coach.Athletes.loadMore)) {
                    Task { await roster.loadMore() }
                }
                .buttonStyle(BorealPillButtonStyle(.neutral))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, BorealTokens.Spacing.medium)
        .task(id: roster.roster.value?.athletes.count) {
            guard roster.moreError == nil else {
                return
            }
            await roster.loadMore()
        }
    }
}
