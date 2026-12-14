// ABOUTME: The agent's turn in the thread: a byline with the Dravr mark, then prose on the page with no bubble.
// ABOUTME: While a reply streams it shows the text received so far and a writing indicator that respects Reduce Motion.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// What the agent says. People speak in bubbles; the agent writes on the page, under its name and
/// its role, and anything it attaches (a card, buttons) hangs under the text at the same indent.
///
/// ```swift
/// AgentMessage(reply.text, name: "Dravr", role: agentLabel, time: "08:04")
/// AgentMessage(received, name: "Dravr", role: agentLabel, phase: .streaming(spokenStatus: writingLabel)) {
///     ProgressNote(frame.title, state: .running)
/// }
/// ```
public struct AgentMessage<Attachment: View>: View {
    /// Whether the reply is whole.
    public enum Phase: Sendable, Equatable {
        /// The whole reply is here.
        case complete
        /// The reply is still arriving. `spokenStatus` is what VoiceOver says in place of the indicator.
        case streaming(spokenStatus: String)
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.fontResolutionContext) private var fontContext
    @ScaledMetric(relativeTo: .caption) private var avatarSide = ComponentMetrics.threadAvatar
    private let text: AttributedString
    private let name: String
    private let role: String
    private let time: String?
    private let phase: Phase
    private let showsByline: Bool
    private let attachment: Attachment

    /// Creates an agent turn.
    ///
    /// - Parameters:
    ///   - text: The reply so far. The caller turns the server's Markdown into an attributed string.
    ///   - name: The agent's name.
    ///   - role: The agent's role label, set after the name.
    ///   - time: The time of day, already formatted.
    ///   - phase: Whether the reply is still streaming.
    ///   - showsByline: Whether the byline is drawn. A turn that continues a run of the agent's
    ///     leaves it out and keeps the indent; VoiceOver still hears who speaks.
    ///   - attachment: What hangs under the text: a card, a progress line, buttons.
    public init(
        _ text: AttributedString, name: String, role: String, time: String? = nil, phase: Phase = .complete,
        showsByline: Bool = true, @ViewBuilder attachment: () -> Attachment
    ) {
        self.text = text
        self.name = name
        self.role = role
        self.time = time
        self.phase = phase
        self.showsByline = showsByline
        self.attachment = attachment()
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                if showsByline {
                    byline
                }
                prose
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spokenLabel))
            .accessibilityAddTraits(isStreaming ? .updatesFrequently : [])
            attachment
                .padding(.leading, indent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var byline: some View {
        HStack(spacing: BorealTokens.Spacing.small) {
            BorealAvatar(.mark)
            Text(bylineText)
        }
    }

    @ViewBuilder private var prose: some View {
        let hasText = !text.characters.isEmpty
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            if hasText {
                Text(text)
                    .borealText(.callout)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if isStreaming {
                StreamingIndicator()
            }
        }
        .padding(.leading, indent)
    }

    private var bylineText: AttributedString {
        var parts = [
            StyledLine.Part(
                name, color: BorealTokens.Colors.onSurface, style: .footnote, weight: BorealTokens.Weight.semibold),
            StyledLine.Part(ComponentMetrics.timeSeparator + role, color: BorealTokens.Colors.outline, style: .caption),
        ]
        if let time, !time.isEmpty {
            parts.append(
                StyledLine.Part(ComponentMetrics.inlineSeparator, color: BorealTokens.Colors.outline, style: .caption))
            parts.append(
                StyledLine.Part(
                    time, color: BorealTokens.Colors.outline, font: BorealTextStyle.caption.numberFont(in: fontContext))
            )
        }
        return StyledLine.make(parts)
    }

    /// The text sits under the name, clear of the avatar; at the accessibility sizes it takes the full width.
    private var indent: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 0 : avatarSide + BorealTokens.Spacing.small
    }

    private var isStreaming: Bool {
        if case .streaming = phase { true } else { false }
    }

    private var spokenLabel: String {
        Self.spokenLabel(name: name, role: role, time: time, text: String(text.characters), phase: phase)
    }

    /// What VoiceOver reads: who, in what role, when, the words so far, and that more is coming.
    static func spokenLabel(name: String, role: String, time: String?, text: String, phase: Phase) -> String {
        var parts: [String?] = [name, role, time, text]
        if case .streaming(let spokenStatus) = phase {
            parts.append(spokenStatus)
        }
        return StyledLine.spoken(parts)
    }
}

extension AgentMessage where Attachment == EmptyView {
    /// Creates an agent turn with nothing attached.
    public init(
        _ text: AttributedString, name: String, role: String, time: String? = nil, phase: Phase = .complete,
        showsByline: Bool = true
    ) {
        self.init(text, name: name, role: role, time: time, phase: phase, showsByline: showsByline) { EmptyView() }
    }
}

/// Three dots that say the agent is writing. They pulse one after the other, and stand still when
/// the person asked for reduced motion; VoiceOver hears the turn's spoken status in their place.
struct StreamingIndicator: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: "ellipsis")
            .font(BorealTextStyle.callout.font)
            .foregroundStyle(BorealTokens.Colors.outline)
            .symbolEffect(.variableColor.iterative, options: .repeat(.continuous), isActive: !reduceMotion)
            .accessibilityHidden(true)
    }
}

#if DEBUG
    #Preview("Agent turns") {
        ComponentSamples.agentTurns.padding().background(BorealTokens.Colors.surface)
    }
#endif
