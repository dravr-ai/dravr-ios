// ABOUTME: A thread's title that is one button: the avatar, the name and the line under it, which a tap acts on.
// ABOUTME: Drawn as RoomTitle, so a title that gains or loses its action does not move or change shade.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// A ``RoomTitle`` that acts on a tap, for a thread whose line names something the person can change.
///
/// VoiceOver reads one button: the name, the line, then `hint`, which says what the tap does.
/// While `isActive` is false the button is disabled, and VoiceOver says so, but it is drawn the
/// same: the title is also what names the thread, and must not fade each time a reply is written.
///
/// ```swift
/// RoomTitleButton(name: "Dravr", subtitle: lead, avatar: .mark, hint: changeAgent, isActive: canSend) {
///     askForTheChoice()
/// }
/// ```
public struct RoomTitleButton: View {
    private let name: String
    private let subtitle: String
    private let avatar: BorealAvatar.Content
    private let hint: String
    private let isActive: Bool
    private let action: () -> Void

    /// Creates the title.
    ///
    /// - Parameters:
    ///   - name: The thread's name.
    ///   - subtitle: The line under it, which the tap acts on.
    ///   - avatar: What the avatar shows.
    ///   - hint: What the tap does, for VoiceOver.
    ///   - isActive: Whether a tap acts now.
    ///   - action: What the tap does.
    public init(
        name: String, subtitle: String, avatar: BorealAvatar.Content, hint: String, isActive: Bool = true,
        action: @escaping () -> Void
    ) {
        self.name = name
        self.subtitle = subtitle
        self.avatar = avatar
        self.hint = hint
        self.isActive = isActive
        self.action = action
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        Button(action: action) {
            RoomTitle(
                name: name, subtitle: subtitle, avatar: avatar, textMargin: ComponentMetrics.titleButtonTextMargin
            )
            .frame(minHeight: ComponentMetrics.minimumHitTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(TitleButtonStyle())
        .environment(\.isEnabled, isActive)
        .accessibilityLabel(Text(verbatim: RoomTitle.largeContentLabel(name: name, subtitle: subtitle)))
        .accessibilityHint(Text(verbatim: hint))
        .accessibilityAddTraits(.isHeader)
    }
}

/// Dims the title while a finger is on it, and never for being disabled.
private struct TitleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? PillButtonBody.pressedOpacity : 1)
    }
}

#if DEBUG
    #Preview("A title that acts") {
        RoomTitleButton(
            name: "Dravr", subtitle: "Road Running Agent", avatar: .mark, hint: "Change agent", action: {}
        )
        .padding()
        .background(BorealTokens.Colors.surface)
    }
#endif
