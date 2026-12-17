// ABOUTME: The rows the settings screens share: profile, coach, a failure line, a footer, a control stacked under its words.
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
                    .fixedSize(horizontal: false, vertical: true)
                // Resolved to a plain string first: as a resource, Text reads it as Markdown and
                // turns the address into a mail link.
                Text(verbatim: String(localized: L10n.Companion.Settings.signedInAs(email: email)))
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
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
                    .fixedSize(horizontal: false, vertical: true)
                if let group, !group.isEmpty {
                    Text(verbatim: group)
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                        .fixedSize(horizontal: false, vertical: true)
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
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(BorealTokens.Colors.error)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

extension Text {
    /// A field's prompt in the Boreal outline ink, which reads on a form's card fill and on a sheet
    /// where the system's placeholder grey does not.
    static func fieldPrompt(_ words: LocalizedStringResource) -> Text {
        Text(words).foregroundStyle(BorealTokens.Colors.outline)
    }
}

/// A settings section's footnote: the Boreal muted ink, never the system's footer grey, and its
/// whole height at every text size, since a form does not measure its footers again when the
/// size changes.
struct SettingsFooter: View {
    private let text: Text

    /// A footer in the catalogue's words.
    init(_ text: LocalizedStringResource) {
        self.text = Text(text)
    }

    /// A footer already resolved to a plain string, which Text then never reads as Markdown (an
    /// address in it stays text, not a mail link).
    init(verbatim text: String) {
        self.text = Text(verbatim: text)
    }

    var body: some View {
        text
            .borealText(.footnote)
            .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A control with its words beside it, as the system lays it out, or the words above it at the
/// accessibility text sizes, where a switch or a menu beside a long label cuts the label. The
/// control keeps its own label either way: stacked, it is hidden from sight and still names the
/// control, and the words drawn above are hidden from VoiceOver so they are read once.
struct StackedControl<Control: View, Words: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let control: Control
    let words: Words

    init(@ViewBuilder control: () -> Control, @ViewBuilder words: () -> Words) {
        self.control = control()
        self.words = words()
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
                words
                    .accessibilityHidden(true)
                control
                    .labelsHidden()
            }
        } else {
            control
        }
    }
}

/// A switch's label, and what it does under it when the switch writes, each whole at
/// every text size and read as one element, the switch's name.
struct SwitchLabel: View {
    let label: LocalizedStringResource
    let hint: LocalizedStringResource?

    var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            Text(label)
                .borealText(.subheadline)
                .foregroundStyle(BorealTokens.Colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
            if let hint {
                SettingsFooter(hint)
            }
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
            Section {
                StackedControl {
                    Toggle(isOn: .constant(true)) {
                        Text(L10n.HumanCoach.shareTraining)
                    }
                } words: {
                    Text(L10n.HumanCoach.shareTraining)
                }
            } footer: {
                SettingsFooter(L10n.Shell.sciotteEncrypted)
            }
            FailureLine(text: L10n.Settings.changesFailed)
        }
        .settingsForm()
    }
#endif
