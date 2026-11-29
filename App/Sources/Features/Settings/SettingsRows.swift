// ABOUTME: The rows the settings screens share: the profile row, a labelled row with its symbol, the coach row, a failure line.
// ABOUTME: Plain views over Boreal tokens; the form they sit in keeps the system's grouped list on the Boreal surface.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import DravrStrings
import SwiftUI

extension View {
    /// A settings form: the system's grouped list on the Boreal surface, rows on the card fill.
    func settingsForm() -> some View {
        scrollContentBackground(.hidden)
            .background(BorealTokens.Colors.surface)
            .listRowBackground(Rectangle().fill(.borealCard))
            .textCase(nil)
    }

    /// Sets a settings row's background to the card fill.
    func settingsRow() -> some View {
        listRowBackground(Rectangle().fill(.borealCard))
    }
}

/// An avatar beside its text, or above it at the accessibility text sizes, where every point
/// of the row's width must carry text.
struct AvatarRow<Avatar: View, Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let avatar: Avatar
    let content: Content

    init(@ViewBuilder avatar: () -> Avatar, @ViewBuilder content: () -> Content) {
        self.avatar = avatar()
        self.content = content()
    }

    var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: BorealTokens.Spacing.small))
            : AnyLayout(HStackLayout(alignment: .center, spacing: BorealTokens.Spacing.smMd))
        layout {
            avatar
            content
        }
    }
}

/// The first letter of a name, for an avatar beside it.
enum Initial {
    /// The first letter of `name`, uppercased; empty for an empty name.
    static func of(_ name: String) -> String {
        name.first.map { String($0).uppercased() } ?? ""
    }
}

/// Who is signed in: the name, else the email, with the address under it.
struct ProfileRow: View {
    let name: String?
    let email: String

    private var title: String {
        guard let name, !name.isEmpty else {
            return email
        }
        return name
    }

    var body: some View {
        AvatarRow {
            BorealAvatar(.initials(Initial.of(title)), size: .title)
        } content: {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                Text(verbatim: title)
                    .borealText(.headline)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                // Resolved to a plain string first: as a resource, Text reads it as Markdown and
                // turns the address into a mail link.
                Text(verbatim: String(localized: L10n.Companion.Settings.signedInAs(email: email)))
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
        .padding(.vertical, BorealTokens.Spacing.extraSmall)
        .accessibilityElement(children: .combine)
    }
}

/// A row that pushes a screen: a symbol, a title, and a value or a line under the title. At the
/// accessibility text sizes the symbol sits above the title, so the title keeps the row's width.
/// A value too long to sit at the trailing edge goes under the title, in the title's column.
struct SettingsRowLabel: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The symbol column, one width for every row so the titles line up.
    @ScaledMetric(relativeTo: .body) private var symbolWidth = BorealTokens.Spacing.large
    let title: LocalizedStringResource
    let symbol: String
    let value: LocalizedStringResource?
    let detail: LocalizedStringResource?

    init(
        _ title: LocalizedStringResource, symbol: String, value: LocalizedStringResource? = nil,
        detail: LocalizedStringResource? = nil
    ) {
        self.title = title
        self.symbol = symbol
        self.value = value
        self.detail = detail
    }

    var body: some View {
        label
            .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var label: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
                icon
                text
            }
        } else {
            HStack(spacing: BorealTokens.Spacing.smMd) {
                icon
                    .frame(width: symbolWidth)
                text
            }
        }
    }

    /// The titles and the value. The value moves under the title when it does not fit beside
    /// it, and stays in the title's column there, never under the symbol.
    private var text: some View {
        TrailingOrBelow(spacing: BorealTokens.Spacing.small, lineSpacing: BorealTokens.Spacing.extraSmall) {
            titles
            valueText
        }
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            Text(title)
                .borealText(.body)
                .foregroundStyle(BorealTokens.Colors.onSurface)
            if let detail {
                Text(detail)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
    }

    private var icon: some View {
        Image(systemName: symbol)
            .foregroundStyle(BorealTokens.Colors.primary)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var valueText: some View {
        if let value {
            Text(value)
                .borealText(.subheadline)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
        }
    }
}

/// Two views: the second at the trailing edge when both fit on one line at their natural
/// widths, otherwise under the first, leading, so a long value never squeezes the title.
private struct TrailingOrBelow: Layout {
    let spacing: CGFloat
    let lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        guard let first = subviews.first else {
            return .zero
        }
        let width = proposal.width ?? .infinity
        let firstIdeal = first.sizeThatFits(.unspecified)
        guard subviews.count > 1 else {
            return first.sizeThatFits(proposal)
        }
        let second = subviews[1]
        let secondIdeal = second.sizeThatFits(.unspecified)
        if firstIdeal.width + spacing + secondIdeal.width <= width {
            return CGSize(
                width: proposal.width ?? firstIdeal.width + spacing + secondIdeal.width,
                height: max(firstIdeal.height, secondIdeal.height))
        }
        let along = ProposedViewSize(width: proposal.width, height: nil)
        let top = first.sizeThatFits(along)
        let bottom = second.sizeThatFits(along)
        let gap = bottom.height > 0 ? lineSpacing : 0
        return CGSize(width: proposal.width ?? max(top.width, bottom.width), height: top.height + gap + bottom.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        guard let first = subviews.first else {
            return
        }
        guard subviews.count > 1 else {
            first.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
            return
        }
        let second = subviews[1]
        let firstIdeal = first.sizeThatFits(.unspecified)
        let secondIdeal = second.sizeThatFits(.unspecified)
        if firstIdeal.width + spacing + secondIdeal.width <= bounds.width {
            first.place(
                at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(firstIdeal))
            second.place(
                at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: ProposedViewSize(secondIdeal))
            return
        }
        let along = ProposedViewSize(width: bounds.width, height: nil)
        let top = first.sizeThatFits(along)
        first.place(at: bounds.origin, proposal: along)
        let gap = second.sizeThatFits(along).height > 0 ? lineSpacing : 0
        second.place(at: CGPoint(x: bounds.minX, y: bounds.minY + top.height + gap), proposal: along)
    }
}

/// The row of a group's human coach: "Marc · your coach", the group under it.
struct CoachRowLabel: View {
    let coach: String
    let group: String?

    var body: some View {
        AvatarRow {
            BorealAvatar(.initials(Initial.of(coach)), size: .list)
        } content: {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                Text(L10n.HumanCoach.InviteJourney.yourCoach(name: coach))
                    .borealText(.body)
                    .fontWeight(BorealTokens.Weight.semibold)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                if let group, !group.isEmpty {
                    Text(verbatim: group)
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A sentence that says a write or a read did not go through.
struct FailureLine: View {
    let text: LocalizedStringResource

    var body: some View {
        Label {
            Text(text)
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurface)
        } icon: {
            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(BorealTokens.Colors.error)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
    #Preview("Rows") {
        Form {
            SettingsRowLabel(
                L10n.Companion.Sources.settingsRow, symbol: "arrow.triangle.2.circlepath",
                detail: L10n.Shell.connectBannerTitle)
            SettingsRowLabel(L10n.Settings.checkIn, symbol: "sun.max", value: L10n.Settings.checkInDaily)
            FailureLine(text: L10n.Settings.changesFailed)
        }
        .settingsForm()
    }
#endif
