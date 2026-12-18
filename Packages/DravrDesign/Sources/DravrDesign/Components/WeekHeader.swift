// ABOUTME: The head of the Week view: which week it shows, the lines about it, and the controls that page to the weeks around.
// ABOUTME: Flat content on the sheet; the previous and next chevrons are 44 pt buttons that grey out at the ends of the plan.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// The heading of one week, with the way to the week before and the week after.
///
/// The title is a heading for VoiceOver, and a change of week is announced with the new title,
/// since the chevron that paged keeps the focus. A step with no action is drawn and disabled, so
/// the controls never move under a finger at the ends. At the accessibility sizes the controls
/// move under the title, which then takes the whole width.
///
/// ```swift
/// WeekHeader(
///     title: "This week · Nov 23 – 29", notes: [focus],
///     previous: .init(previousLabel) { show(earlier) }, next: .init(nextLabel, action: nil),
///     thisWeek: nil)
/// ```
public struct WeekHeader: View {
    /// One control of the header: what it is called, and what a tap does; `nil` disables it.
    public struct Step {
        let label: String
        let action: (() -> Void)?

        /// Creates a step; with no `action` the control is drawn disabled.
        public init(_ label: String, action: (() -> Void)?) {
            self.label = label
            self.action = action
        }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let title: String
    private let notes: [String]
    private let previous: Step
    private let next: Step
    private let thisWeek: Step?

    /// Creates a header.
    ///
    /// - Parameters:
    ///   - title: Which week it is, with its days.
    ///   - notes: Lines under the title, each its own line: the plan's focus, what the history holds.
    ///   - previous: The step to the week before.
    ///   - next: The step to the week after.
    ///   - thisWeek: The step back to the week holding today; `nil` on that week.
    public init(title: String, notes: [String] = [], previous: Step, next: Step, thisWeek: Step?) {
        self.title = title
        self.notes = notes
        self.previous = previous
        self.next = next
        self.thisWeek = thisWeek
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                    texts
                    controls
                }
            } else {
                HStack(alignment: .center, spacing: BorealTokens.Spacing.small) {
                    texts.frame(maxWidth: .infinity, alignment: .leading)
                    controls
                }
            }
        }
        .padding(.leading, BorealTokens.Spacing.extraSmall)
        .onChange(of: title) { _, title in
            AccessibilityNotification.Announcement(title).post()
        }
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            Text(verbatim: title)
                .borealText(.subheadline)
                .fontWeight(BorealTokens.Weight.semibold)
                .foregroundStyle(BorealTokens.Colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ForEach(notes, id: \.self) { note in
                Text(verbatim: note)
                    .borealText(.footnote)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            if let thisWeek {
                Button {
                    thisWeek.action?()
                } label: {
                    Text(verbatim: thisWeek.label)
                        .borealText(.footnote)
                        .fontWeight(BorealTokens.Weight.semibold)
                        .padding(.horizontal, BorealTokens.Spacing.small)
                        .frame(minHeight: ComponentMetrics.minimumHitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .environment(\.isEnabled, thisWeek.action != nil)
            }
            chevron("chevron.backward", previous)
            chevron("chevron.forward", next)
        }
    }

    private func chevron(_ symbol: String, _ step: Step) -> some View {
        Button {
            step.action?()
        } label: {
            Image(systemName: symbol)
                .font(BorealTextStyle.body.font.weight(BorealTokens.Weight.semibold))
                .frame(minWidth: ComponentMetrics.minimumHitTarget, minHeight: ComponentMetrics.minimumHitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .environment(\.isEnabled, step.action != nil)
        .accessibilityLabel(Text(verbatim: step.label))
    }
}

#if DEBUG
    #Preview("Week header") {
        VStack(spacing: BorealTokens.Spacing.large) {
            WeekHeader(
                title: "This week · Nov 23 – 29", notes: ["Threshold block"],
                previous: .init("Previous week") {}, next: .init("Following week") {}, thisWeek: nil)
            WeekHeader(
                title: "Dec 7 – 13", notes: ["Dravr has no activities synced before November 24."],
                previous: .init("Previous week") {}, next: .init("Following week", action: nil),
                thisWeek: .init("This week") {})
        }
        .padding()
        .background(BorealTokens.Colors.surface)
    }
#endif
