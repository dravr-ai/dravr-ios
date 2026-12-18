// ABOUTME: The agent's turn in the thread: a byline with the Dravr mark, then prose on the page with no bubble.
// ABOUTME: A tap on its byline or a VoiceOver action tells which specialist wrote it; a streaming turn shows its words.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// What the agent says. People speak in bubbles; the agent writes on the page, under its name and,
/// where people speak beside it, its role, and anything it attaches (a card, buttons) hangs under
/// the text at the same indent.
///
/// A turn signed with the product's name can carry a ``SpecialistReveal``: a tap on its byline,
/// or its VoiceOver action, shows which specialist wrote it in a popover.
///
/// ```swift
/// let reveal = SpecialistReveal(sentence: answeredBy, actionName: whoAnswered)
/// AgentMessage(reply.text, name: "Dravr", time: "08:04", reveal: reveal)
/// AgentMessage(received, name: roomAgent, role: agentLabel, phase: .streaming(spokenStatus: writingLabel)) {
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
    @ScaledMetric(relativeTo: .caption) private var avatarSide = ComponentMetrics.threadAvatar
    @State private var isRevealing = false
    private let text: AttributedString
    private let name: String
    private let role: String?
    private let time: String?
    private let phase: Phase
    private let showsByline: Bool
    private let reveal: SpecialistReveal?
    private let attachment: Attachment

    /// Creates an agent turn.
    ///
    /// - Parameters:
    ///   - text: The reply so far. The caller turns the server's Markdown into an attributed string.
    ///   - name: The agent's name.
    ///   - role: The agent's role label, set after the name; `nil` where the name alone says who
    ///     speaks (the product, in the reader's own thread).
    ///   - time: The time of day, already formatted.
    ///   - phase: Whether the reply is still streaming.
    ///   - showsByline: Whether the byline is drawn. A turn that continues a run of the agent's
    ///     leaves it out and keeps the indent; VoiceOver still hears who speaks.
    ///   - reveal: Which specialist wrote the turn, told on demand; `nil` when there is none to tell.
    ///   - attachment: What hangs under the text: a card, a progress line, buttons.
    public init(
        _ text: AttributedString, name: String, role: String? = nil, time: String? = nil, phase: Phase = .complete,
        showsByline: Bool = true, reveal: SpecialistReveal? = nil, @ViewBuilder attachment: () -> Attachment
    ) {
        self.text = text
        self.name = name
        self.role = role
        self.time = time
        self.phase = phase
        self.showsByline = showsByline
        self.reveal = reveal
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
            .modifier(SpecialistPresentation(reveal: reveal, isRevealing: $isRevealing, anchorSide: avatarSide))
            attachment
                .padding(.leading, indent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var byline: some View {
        #if os(watchOS)
            bylineContent
        #else
            if reveal != nil {
                Button {
                    isRevealing = true
                } label: {
                    bylineContent
                }
                .buttonStyle(.plain)
                // The byline is shorter than a touch target: the target reaches past it on every
                // side without moving the text.
                .contentShape(Rectangle().inset(by: -targetSlack))
            } else {
                bylineContent
            }
        #endif
    }

    private var bylineContent: some View {
        HStack(spacing: BorealTokens.Spacing.small) {
            BorealAvatar(.mark)
            Text(bylineText)
        }
    }

    /// How far the byline's touch target reaches past it on each side to be 44 pt tall.
    private var targetSlack: CGFloat {
        max((ComponentMetrics.minimumHitTarget - avatarSide) / 2, 0)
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
        Self.bylineText(name: name, role: role, time: time)
    }

    /// The byline: the name, then the role after a space, then the time after a dot. With no role
    /// the time follows the name after the space. The time is SF with tabular digits: it is read
    /// on its own, not set in a column against other figures, which is the mono face's job.
    static func bylineText(name: String, role: String?, time: String?) -> AttributedString {
        var parts = [
            StyledLine.Part(
                name, color: BorealTokens.Colors.onSurface, style: .footnote, weight: BorealTokens.Weight.semibold)
        ]
        let hasRole = role.map { !$0.isEmpty } ?? false
        if let role, hasRole {
            parts.append(
                StyledLine.Part(
                    ComponentMetrics.timeSeparator + role, color: BorealTokens.Colors.outline, style: .caption))
        }
        if let time, !time.isEmpty {
            parts.append(
                StyledLine.Part(
                    hasRole ? ComponentMetrics.inlineSeparator : ComponentMetrics.timeSeparator,
                    color: BorealTokens.Colors.outline, style: .caption))
            parts.append(
                StyledLine.Part(
                    time, color: BorealTokens.Colors.outline, font: BorealTextStyle.caption.font.monospacedDigit()))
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

    /// What VoiceOver reads: who, in what role when it has one, when, the words so far, and that
    /// more is coming.
    static func spokenLabel(name: String, role: String?, time: String?, text: String, phase: Phase) -> String {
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
        _ text: AttributedString, name: String, role: String? = nil, time: String? = nil, phase: Phase = .complete,
        showsByline: Bool = true, reveal: SpecialistReveal? = nil
    ) {
        self.init(
            text, name: name, role: role, time: time, phase: phase, showsByline: showsByline, reveal: reveal
        ) { EmptyView() }
    }
}

/// Which specialist wrote an agent turn signed with the product's name, as the turn tells it on demand.
///
/// ```swift
/// SpecialistReveal(sentence: "Answered by Ultra-Trail Agent", actionName: "Who answered")
/// ```
public struct SpecialistReveal: Equatable, Sendable {
    /// What the popover says: which specialist answered.
    public let sentence: String
    /// The name of the VoiceOver action that shows it.
    public let actionName: String

    /// Creates a reveal from its two strings, both already worded for the reader.
    public init(sentence: String, actionName: String) {
        self.sentence = sentence
        self.actionName = actionName
    }
}

/// Shows which specialist wrote a turn: the VoiceOver action, and the popover it and a tap on the
/// byline open. The watch has no popover, so a turn there shows only its byline.
private struct SpecialistPresentation: ViewModifier {
    let reveal: SpecialistReveal?
    @Binding var isRevealing: Bool
    /// The side of the avatar, whose place the popover points at.
    let anchorSide: CGFloat
    /// The turn's width, which the popover's sentence wraps within.
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        #if os(watchOS)
            content
        #else
            content
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width
                } action: { newWidth in
                    width = newWidth
                }
                .accessibilityActions {
                    if let reveal {
                        Button(reveal.actionName) { isRevealing = true }
                    }
                }
                // Anchored on the avatar's place, which a turn that continues a run keeps empty, so
                // the VoiceOver action reveals it there too. It opens under the avatar, where the
                // thread's whole width is free, rather than beside it, where the avatar takes some.
                .popover(
                    isPresented: $isRevealing,
                    attachmentAnchor: .rect(.rect(CGRect(x: 0, y: 0, width: anchorSide, height: anchorSide))),
                    arrowEdge: .top
                ) {
                    if let reveal {
                        WrappingWidth(limit: width) {
                            Text(verbatim: reveal.sentence)
                                .borealText(.subheadline)
                                .foregroundStyle(BorealTokens.Colors.onSurface)
                                .padding(.horizontal, BorealTokens.Spacing.medium)
                                .padding(.vertical, BorealTokens.Spacing.smMd)
                        }
                        // A popover on iPhone too, not a sheet: it holds one line and asks nothing.
                        .presentationCompactAdaptation(.popover)
                    }
                }
        #endif
    }
}

/// Sizes text to its one line, or, when that line is wider than `limit`, to `limit` wide and as
/// tall as the text then wraps.
///
/// A popover takes the size its content asks for with no width offered, and text asks for its one
/// line however wide that is. The system then narrows the popover to the screen and keeps the
/// one line's height, which cut the second line of a sentence at the largest text sizes.
struct WrappingWidth: Layout {
    /// The widest the text may be; zero before the width it wraps within is known.
    let limit: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first else {
            return .zero
        }
        let line = text.sizeThatFits(.unspecified).width
        let width = [proposal.width, limit > 0 ? limit : nil].compactMap { $0 }.reduce(line, min)
        let height = text.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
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
