// ABOUTME: The composer at the foot of a thread: a glass field that grows with the draft, and one round button to send or stop.
// ABOUTME: System Liquid Glass in the dock's container; one line at the accessibility sizes until the person writes.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// The message composer.
///
/// ```swift
/// ComposerBar(text: $draft, prompt: placeholder, fieldLabel: fieldLabel, primary: .send(label: sendLabel) { send() })
/// ```
public struct ComposerBar: View {
    /// What the round button does.
    public enum Primary {
        /// Sends the draft. The button is disabled while the draft is blank.
        case send(label: String, action: () -> Void)
        /// Stops the reply that is streaming.
        case stop(label: String, action: () -> Void)
    }

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isInGlassGroup) private var isInGlassGroup
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Whether the field has the keyboard, when the caller does not follow it itself.
    @FocusState private var hasOwnFocus: Bool
    @Binding private var text: String
    private let prompt: String
    private let fieldLabel: String
    private let primary: Primary
    private let focus: FocusState<Bool>.Binding?

    /// Creates a composer.
    ///
    /// - Parameters:
    ///   - text: The draft.
    ///   - prompt: The placeholder, which also says who will read the message.
    ///   - fieldLabel: What VoiceOver calls the field.
    ///   - focus: Whether the field has the keyboard, for a screen that lays out differently
    ///     while the person writes; `nil` when nothing depends on it.
    ///   - primary: The round button: send, or stop while a reply streams.
    public init(
        text: Binding<String>, prompt: String, fieldLabel: String, focus: FocusState<Bool>.Binding? = nil,
        primary: Primary
    ) {
        _text = text
        self.prompt = prompt
        self.fieldLabel = fieldLabel
        self.focus = focus
        self.primary = primary
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    ///
    /// Alone, the bar groups its field and button in a glass container of its own. Inside a
    /// `ThreadDock` it joins the dock's container instead, since a nested container would keep its
    /// glass from blending with the Today strip's.
    public var body: some View {
        if isInGlassGroup {
            controls
        } else {
            GlassEffectContainer(spacing: BorealTokens.Spacing.small) { controls }
        }
    }

    private var controls: some View {
        HStack(alignment: .bottom, spacing: BorealTokens.Spacing.small) {
            field
            button
        }
    }

    @ViewBuilder private var field: some View {
        if let focus {
            textField.focused(focus)
        } else {
            textField.focused($hasOwnFocus)
        }
    }

    /// Whether the field has the keyboard.
    private var isFocused: Bool {
        focus?.wrappedValue ?? hasOwnFocus
    }

    /// The field over its placeholder. The system draws a vertical field's prompt on one line and
    /// cuts it short at the largest text sizes ("Message U…"), so the placeholder is drawn here, as
    /// text that wraps, and the field grows to hold it. VoiceOver hears the field's label instead.
    ///
    /// At the accessibility sizes the field keeps to one line, its placeholder cut short, until the
    /// person writes: then the placeholder wraps so they can read whom they write to, and the field
    /// grows to ``ComponentMetrics/composerLineLimitAccessible`` lines.
    private var textField: some View {
        let size = Self.size(
            isAccessibilitySize: dynamicTypeSize.isAccessibilitySize, isFocused: isFocused, hasDraft: !text.isEmpty)
        return ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(verbatim: prompt)
                    .foregroundStyle(BorealTokens.Colors.outline)
                    .lineLimit(size.placeholderLines)
                    .fixedSize(horizontal: false, vertical: true)
                    // Out of the tree by an empty representation: `accessibilityHidden` left the
                    // placeholder there, read beside the field's own label.
                    .accessibilityRepresentation { EmptyView() }
            }
            // An empty prompt, since a field without one draws its label as the placeholder.
            TextField(text: $text, prompt: Text(verbatim: ""), axis: .vertical) {
                Text(verbatim: fieldLabel)
            }
            .lineLimit(size.fieldLines)
            // A vertical field is a text view, which does not take its label view as its name: the
            // name is set here, or VoiceOver reads nothing for an empty field.
            .accessibilityLabel(Text(verbatim: fieldLabel))
            .foregroundStyle(BorealTokens.Colors.onSurface)
        }
        .borealText(.callout)
        .padding(.vertical, BorealTokens.Spacing.smPlus)
        .padding(.horizontal, BorealTokens.Spacing.medium)
        .frame(minHeight: ComponentMetrics.minimumHitTarget)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: ComponentMetrics.chromeRadius))
    }

    @ViewBuilder private var button: some View {
        switch primary {
        case .send(let label, let action):
            GlassCircleButton(symbol: "arrow.up", accessibilityLabel: label, isProminent: true, action: action)
                // Written through the environment, as the system's disabling is, and kept off while a
                // container above has turned the bar off.
                .environment(\.isEnabled, isEnabled && Self.canSend(text))
        case .stop(let label, let action):
            GlassCircleButton(symbol: "stop.fill", accessibilityLabel: label, action: action)
        }
    }

    /// Whether a draft holds anything worth sending: at least one character that is not white space.
    static func canSend(_ draft: String) -> Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// How many lines the field and its placeholder take.
    struct Size: Equatable {
        /// The field's lines: it starts at one and grows with the draft up to the upper bound.
        let fieldLines: ClosedRange<Int>
        /// The placeholder's most lines; `nil` lets it wrap as far as it needs.
        let placeholderLines: Int?
    }

    /// The lines of the field and its placeholder. Below the accessibility sizes the placeholder
    /// wraps whole and the field grows to ``ComponentMetrics/composerLineLimit`` lines. At them,
    /// an idle field (no keyboard, no draft) is one line, so the foot leaves the thread its room;
    /// once the person writes, both grow to ``ComponentMetrics/composerLineLimitAccessible`` lines.
    static func size(isAccessibilitySize: Bool, isFocused: Bool, hasDraft: Bool) -> Size {
        guard isAccessibilitySize else {
            return Size(fieldLines: 1...ComponentMetrics.composerLineLimit, placeholderLines: nil)
        }
        guard isFocused || hasDraft else {
            return Size(fieldLines: 1...1, placeholderLines: 1)
        }
        return Size(
            fieldLines: 1...ComponentMetrics.composerLineLimitAccessible,
            placeholderLines: ComponentMetrics.composerLineLimitAccessible)
    }
}

extension EnvironmentValues {
    /// Whether a view sits inside a glass container that groups the glass around it, so it must not open its own.
    @Entry var isInGlassGroup = false
}

#if DEBUG
    #Preview("Composer") {
        ComponentSamples.composers.padding().background(BorealTokens.Colors.surface)
    }
#endif
