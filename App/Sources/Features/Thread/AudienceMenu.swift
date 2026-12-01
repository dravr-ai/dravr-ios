// ABOUTME: The composer's audience choice in a coach's room of one athlete: « Groupe » or « Dravr seulement ».
// ABOUTME: A compact system menu on a glass pill of the composer's chrome; VoiceOver reads the choice in full.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// Who the next message reaches: the room, or the agent alone in the coach's private lane.
struct AudienceMenu: View {
    @Binding var audience: MessageAudience
    let agentName: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Menu {
            Picker(selection: $audience) {
                Text(L10n.Companion.Coach.Room.audienceRoom).tag(MessageAudience.room)
                Text(L10n.Companion.Coach.Room.audiencePrivate(agent: agentName)).tag(MessageAudience.privateLane)
            } label: {
                Text(L10n.Companion.Coach.Room.audienceLabel)
            }
        } label: {
            HStack(spacing: BorealTokens.Spacing.extraSmall) {
                if audience == .privateLane {
                    Image(systemName: "lock.fill")
                        .accessibilityHidden(true)
                }
                pillText
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                Image(systemName: "chevron.down")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            .borealText(.subheadline)
            .fontWeight(BorealTokens.Weight.semibold)
            .foregroundStyle(BorealTokens.Colors.onSurface)
            .frame(minHeight: Self.minimumHitTarget)
        }
        .buttonStyle(.glass)
        // Beside the field the pill keeps its own width; at the accessibility sizes it sits over
        // the field and wraps inside the screen's width rather than pushing the room past it.
        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
        // The visible choice starts the label (WCAG 2.5.3), which says it in full; the question is its hint.
        .accessibilityLabel(Text(choice))
        .accessibilityHint(Text(L10n.Companion.Coach.Room.audienceLabel))
    }

    /// The smallest touch target, from Apple's Human Interface Guidelines.
    private static var minimumHitTarget: CGFloat { 44 }

    /// The pill's words: the room's name, or for the private lane the agent's name beside the
    /// lock, so the field beside it keeps the row's width (canvas F3).
    @ViewBuilder private var pillText: some View {
        if audience == .privateLane {
            Text(verbatim: agentName)
        } else {
            Text(L10n.Companion.Coach.Room.audienceRoom)
        }
    }

    /// The choice in full, as the menu words it.
    private var choice: String {
        String(
            localized: audience == .privateLane
                ? L10n.Companion.Coach.Room.audiencePrivate(agent: agentName)
                : L10n.Companion.Coach.Room.audienceRoom)
    }
}

#Preview("Audience") {
    @Previewable @State var audience = MessageAudience.room
    AudienceMenu(audience: $audience, agentName: "Dravr")
        .padding()
        .background(BorealTokens.Colors.surface)
}

#Preview("Private") {
    @Previewable @State var audience = MessageAudience.privateLane
    AudienceMenu(audience: $audience, agentName: "Dravr")
        .padding()
        .background(BorealTokens.Colors.surface)
}
