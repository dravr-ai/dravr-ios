// ABOUTME: The lines of the thread nobody wrote: the day separator, a step the agent is working through, a system notice.
// ABOUTME: Each is one VoiceOver element; a running step spins with the system's indicator, a failed one says so.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// The pill that separates two days of the thread.
///
/// ```swift
/// DayPill(dayLabel)
/// ```
public struct DayPill: View {
    private let text: String

    /// Creates a day separator showing `text`, the day already worded for the reader.
    public init(_ text: String) {
        self.text = text
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        Text(verbatim: text)
            .borealText(.caption)
            .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            .padding(.vertical, BorealTokens.Spacing.extraSmall)
            .padding(.horizontal, BorealTokens.Spacing.smPlus)
            .background(BorealTokens.Colors.surfaceContainerLow, in: Capsule())
            .frame(maxWidth: .infinity)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The rule that opens a new topic of the thread, with when it opened.
///
/// ```swift
/// TopicRule(openedLabel)
/// ```
public struct TopicRule: View {
    private let text: String

    /// Creates a topic rule showing `text`, the moment already worded for the reader.
    public init(_ text: String) {
        self.text = text
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        HStack(spacing: BorealTokens.Spacing.small) {
            line
            Text(verbatim: text)
                .borealText(.caption)
                .foregroundStyle(BorealTokens.Colors.outline)
                .layoutPriority(1)
            line
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: text))
        .accessibilityAddTraits(.isHeader)
    }

    private var line: some View {
        Rectangle()
            .fill(BorealTokens.Colors.ghostBorder)
            .frame(height: ComponentMetrics.hairline)
            .frame(maxWidth: .infinity)
    }
}

/// One step of a turn in progress: a stage the agent is in or a tool it is reading from.
///
/// The server names the step; the view only says whether it is still running, ended, or failed.
/// A tool call the server reports as `NotRun` never ran, so the caller leaves its note out of the
/// thread instead of drawing it in any state.
///
/// ```swift
/// ProgressNote(frame.title, state: .failed(spokenStatus: failedLabel))
/// ```
public struct ProgressNote: View {
    /// Where the step is.
    public enum State: Sendable, Equatable {
        /// The step is under way.
        case running
        /// The step ended and did what it set out to do.
        case finished
        /// The step ran and failed. `spokenStatus` is what VoiceOver says after the title, since the
        /// mark that shows it on screen is hidden from VoiceOver.
        case failed(spokenStatus: String)
    }

    /// The SF Symbol and colour drawn before the title of a step that is over.
    struct Mark: Equatable {
        let symbol: String
        let color: Color
    }

    private let title: String
    private let state: State

    /// Creates a progress line for the step the server calls `title`.
    public init(_ title: String, state: State) {
        self.title = title
        self.state = state
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        HStack(spacing: BorealTokens.Spacing.small) {
            if let mark = Self.mark(for: state) {
                Image(systemName: mark.symbol)
                    .font(BorealTextStyle.footnote.font)
                    .foregroundStyle(mark.color)
                    .accessibilityHidden(true)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
            Text(verbatim: title)
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Self.spokenLabel(title: title, state: state)))
        .accessibilityAddTraits(Self.traits(for: state))
    }

    /// What VoiceOver is told the line is: static text, which a running step also updates as it goes.
    static func traits(for state: State) -> AccessibilityTraits {
        state == .running ? [.isStaticText, .updatesFrequently] : .isStaticText
    }

    /// The mark of a step that is over, or nil while it runs and the system's spinner stands in its place.
    static func mark(for state: State) -> Mark? {
        switch state {
        case .running: nil
        case .finished: Mark(symbol: "checkmark", color: BorealTokens.Colors.success)
        case .failed: Mark(symbol: "xmark.circle", color: BorealTokens.Colors.error)
        }
    }

    /// What VoiceOver reads: the step, then whether it failed.
    static func spokenLabel(title: String, state: State) -> String {
        switch state {
        case .running, .finished: StyledLine.spoken([title])
        case .failed(let spokenStatus): StyledLine.spoken([title, spokenStatus])
        }
    }
}

/// A notice the system put in the thread: a quota warning, a message its author keeps private, a stopped reply.
///
/// ```swift
/// SystemNote(lines: notice.lines, heading: notice.heading, symbol: "info.circle")
/// ```
public struct SystemNote: View {
    private let heading: String?
    private let lines: [String]
    private let symbol: String?

    /// Creates a notice.
    ///
    /// - Parameters:
    ///   - lines: The notice's sentences, one per line.
    ///   - heading: A short title over them.
    ///   - symbol: The SF Symbol set before the text.
    public init(lines: [String], heading: String? = nil, symbol: String? = nil) {
        self.heading = heading
        self.lines = lines
        self.symbol = symbol
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: BorealTokens.Spacing.small) {
            if let symbol {
                Image(systemName: symbol)
                    .font(BorealTextStyle.footnote.font)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                if let heading, !heading.isEmpty {
                    Text(verbatim: heading)
                        .borealText(.footnote)
                        .fontWeight(BorealTokens.Weight.semibold)
                        .foregroundStyle(BorealTokens.Colors.onSurface)
                }
                ForEach(Array(lines.enumerated()), id: \.offset) { line in
                    Text(verbatim: line.element)
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                }
            }
        }
        .padding(.vertical, BorealTokens.Spacing.smPlus)
        .padding(.horizontal, BorealTokens.Spacing.mdMinus)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            BorealTokens.Colors.surfaceContainerLow,
            in: RoundedRectangle(cornerRadius: BorealTokens.Radius.extraExtraLarge, style: .continuous)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: StyledLine.spoken([heading] + lines)))
    }
}

#if DEBUG
    #Preview("Thread notes") {
        ComponentSamples.notes.padding().background(BorealTokens.Colors.surface)
    }
#endif
