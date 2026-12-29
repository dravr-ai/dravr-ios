// ABOUTME: The athletes under the coach's card: those who are fine, with form and last session side by side, then those whose training is not shown.
// ABOUTME: A row of the first opens the athlete's room; one who does not share says so and opens nothing.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// Everyone with nothing waiting on the coach, one line each, so the team is read down two columns.
struct CoachCalmList: View {
    let athletes: [RosterAthlete]
    let unread: CoachUnreadModel
    let open: (RosterAthlete) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var formWidth = Self.formColumn
    @ScaledMetric(relativeTo: .footnote) private var lastWidth = Self.lastColumn

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            SectionHeader(
                String(localized: L10n.Companion.Coach.Today.doingFine), trailing: athletes.count.formatted())
            if !dynamicTypeSize.isAccessibilitySize {
                columns
            }
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(athletes) { athlete in
                    Button {
                        open(athlete)
                    } label: {
                        row(athlete)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: spoken(athlete)))
                    .accessibilityAddTraits(.isButton)
                    Divider().overlay(BorealTokens.Colors.ghostBorderFaint)
                }
            }
        }
    }

    /// The two columns' names, which each row says itself to VoiceOver.
    private var columns: some View {
        HStack(spacing: BorealTokens.Spacing.small) {
            Spacer()
            Text(L10n.CoachHome.Detail.form).frame(width: formWidth, alignment: .leading)
            Text(L10n.CoachHome.Roster.Col.last).frame(width: lastWidth, alignment: .leading)
        }
        .borealText(.caption)
        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
        .accessibilityHidden(true)
    }

    private func row(_ athlete: RosterAthlete) -> some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout =
            isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall))
            : AnyLayout(HStackLayout(spacing: BorealTokens.Spacing.small))
        return layout {
            HStack(spacing: BorealTokens.Spacing.smMd) {
                if !isStacked {
                    BorealAvatar(.initials(Initial.of(athlete.name)), size: .list)
                }
                Text(verbatim: athlete.name)
                    .borealText(.callout)
                    .fontWeight(BorealTokens.Weight.semibold)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                if unread.groupID(of: athlete.userID) != nil {
                    Circle().fill(BorealTokens.Colors.primary)
                        .frame(width: BorealTokens.Spacing.small, height: BorealTokens.Spacing.small)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            figure(CoachReasonWording.form(athlete.training), width: isStacked ? nil : formWidth)
            figure(CoachReasonWording.lastActivity(athlete.training), width: isStacked ? nil : lastWidth)
        }
        .padding(.vertical, BorealTokens.Spacing.small)
        .frame(minHeight: Self.rowHeight)
        .contentShape(Rectangle())
    }

    private func figure(_ text: String?, width: CGFloat?) -> some View {
        Text(verbatim: text ?? "–")
            .borealText(.footnote)
            .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            .frame(width: width, alignment: .leading)
    }

    private func spoken(_ athlete: RosterAthlete) -> String {
        let form = CoachReasonWording.form(athlete.training).map {
            "\(String(localized: L10n.CoachHome.Detail.form)): \($0)"
        }
        let last = CoachReasonWording.lastActivity(athlete.training)
            .map { "\(String(localized: L10n.CoachHome.Roster.Col.last)): \($0)" }
        let words =
            unread.groupID(of: athlete.userID) == nil
            ? nil : String(localized: L10n.Companion.Coach.Athletes.unreadRow)
        return [athlete.name, form, last, words].compactMap(\.self).joined(separator: ", ")
    }

    private static let formColumn: CGFloat = 92
    private static let lastColumn: CGFloat = 88
    private static let rowHeight: CGFloat = 52
}

/// The athletes whose training the coach cannot see, each with why.
struct CoachUnseenList: View {
    let athletes: [RosterAthlete]
    let open: (RosterAthlete) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            SectionHeader(String(localized: L10n.Companion.Coach.Today.noReading))
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(athletes) { athlete in
                    let row = RoomRow(
                        name: athlete.name, avatar: .initials(Initial.of(athlete.name)), preview: why(athlete),
                        showsWholePreview: true
                    )
                    .padding(.horizontal, BorealTokens.Spacing.extraSmall)
                    if athlete.status.sharesWithCoach {
                        Button {
                            open(athlete)
                        } label: {
                            row
                        }
                        .buttonStyle(.plain)
                    } else {
                        row
                    }
                    Divider().overlay(BorealTokens.Colors.ghostBorderFaint)
                }
            }
        }
    }

    private func why(_ athlete: RosterAthlete) -> String {
        switch athlete.status {
        case .termsPending: String(localized: L10n.CoachHome.Roster.noShareTermsPending)
        case .noSource: String(localized: L10n.CoachHome.Roster.noShareNoSource)
        default: String(localized: L10n.Companion.Coach.Athletes.notSharing)
        }
    }
}
