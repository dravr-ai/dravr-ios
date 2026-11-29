// ABOUTME: The rows the settings screens share: the profile row, the coach row, a failure line (DravrDesign labels the rest).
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
            SymbolRowLabel(
                String(localized: L10n.Companion.Sources.settingsRow), symbol: "arrow.triangle.2.circlepath",
                detail: String(localized: L10n.Shell.connectBannerTitle))
            SymbolRowLabel(
                String(localized: L10n.Settings.checkIn), symbol: "sun.max",
                value: String(localized: L10n.Settings.checkInDaily))
            FailureLine(text: L10n.Settings.changesFailed)
        }
        .settingsForm()
    }
#endif
