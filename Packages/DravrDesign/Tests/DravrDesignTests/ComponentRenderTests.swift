// ABOUTME: Lays the components out and measures them: widths, touch targets, avatar sides, accessibility-size layouts.
// ABOUTME: A component that shrinks below 44 pt or stops restacking at the largest text sizes fails here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

/// The sizes of a metric row, of its label alone and of its figure alone.
private struct MetricRowParts {
    let row: CGSize
    let label: CGSize
    let value: CGSize
}

@MainActor
@Suite("Components, laid out")
struct ComponentRenderTests {
    /// A width wide enough that no sample text wraps, so a height compares lines and not wrapping.
    private static let wideWidth: CGFloat = 2000
    /// The width and height of the phone the canvas draws on.
    private static let phoneWidth: CGFloat = 390
    private static let phoneHeight: CGFloat = 844
    private static let target = ComponentMetrics.minimumHitTarget
    /// The height a metric row adds to its text when its figure sits under its label: the padding
    /// above and below, and the gap between the two lines.
    private static let metricRowPadding = 2 * BorealTokens.Spacing.small + BorealTokens.Spacing.extraSmall

    init() throws {
        try BorealFonts.register()
    }

    @Test("every sample fits a phone's width in both appearances", arguments: [ColorScheme.light, .dark])
    func samplesFitTheWidth(scheme: ColorScheme) throws {
        let samples = ComponentSamples.all
        try #require(!samples.isEmpty)
        for sample in samples {
            // Offered the width, not forced to it: a sample with a fixed width or a line that will not
            // wrap takes more than it is offered and fails here.
            let size = try measure(sample.view.environment(\.colorScheme, scheme), offering: Self.phoneWidth)
            #expect(size.width <= Self.phoneWidth, "\(sample.name)")
        }
    }

    @Test(
        "an avatar is the side the canvas gives its place",
        arguments: [(BorealAvatar.Size.thread, CGFloat(24)), (.title, 40), (.row, 48)])
    func avatarSide(size: BorealAvatar.Size, side: CGFloat) throws {
        for content in [BorealAvatar.Content.initials("CS"), .mark, .symbol("person.2")] {
            let drawn = try measure(BorealAvatar(content, shape: .roundedSquare, size: size))
            #expect(drawn == CGSize(width: side, height: side))
        }
    }

    @Test("a round glass button is at least the smallest touch target", arguments: [true, false])
    func glassButtonTarget(isProminent: Bool) throws {
        let drawn = try measure(
            GlassCircleButton(symbol: "arrow.up", accessibilityLabel: "Send", isProminent: isProminent) {})
        #expect(drawn.width >= Self.target)
        #expect(drawn.height >= Self.target)
    }

    @Test(
        "a pill button with a one-letter label is still the smallest touch target",
        arguments: BorealPillButtonStyle.Kind.allCases)
    func pillTarget(kind: BorealPillButtonStyle.Kind) throws {
        let drawn = try measure(
            Button {
            } label: {
                Text(verbatim: "L")
            }
            .buttonStyle(BorealPillButtonStyle(kind)))
        #expect(drawn.width >= Self.target)
        #expect(drawn.height >= Self.target)
    }

    @Test("the composer and the Today strip are at least one touch target high")
    func chromeHeights() throws {
        let composer = try measure(
            ComposerBar(text: .constant(""), prompt: "Write", fieldLabel: "Message", primary: .send(label: "Send") {}),
            width: 390)
        #expect(composer.height >= Self.target)
        let strip = try measure(
            TodayStrip(overline: "Tonight", title: "Threshold", accessibilityLabel: "Tonight: threshold") {},
            width: 390)
        #expect(strip.height >= Self.target)
    }

    @Test("a room row is never shorter than the list's row height")
    func roomRowHeight() throws {
        let row = try measure(RoomRow(name: "Dravr", avatar: .mark), width: 390)
        #expect(row.height >= ComponentMetrics.roomRowHeight)
    }

    /// A preview longer than the two lines a row gives a message at any text size.
    private static let longPreview = String(repeating: "Nothing is shown until they agree. ", count: 6)

    @Test("a room row cuts a message to the list's row height")
    func roomRowCutsMessage() throws {
        let cut = try measure(
            RoomRow(name: "Elsa", avatar: .initials("E"), preview: Self.longPreview), width: Self.phoneWidth)
        #expect(cut.height == ComponentMetrics.roomRowHeight)
    }

    @Test(
        "a room row shows a whole preview on every line it needs, beside its avatar and stacked",
        arguments: [DynamicTypeSize.large, .accessibility5])
    func roomRowWholePreview(size: DynamicTypeSize) throws {
        let avatarColumn = size.isAccessibilitySize ? 0 : BorealAvatar.Size.row.side + BorealTokens.Spacing.smMd
        let row = try measure(
            RoomRow(name: "Elsa", avatar: .initials("E"), preview: Self.longPreview, showsWholePreview: true)
                .environment(\.dynamicTypeSize, size), width: Self.phoneWidth)
        let name = try measure(Text(verbatim: "Elsa").borealText(.callout).environment(\.dynamicTypeSize, size))
        let preview = try measure(
            Text(verbatim: Self.longPreview).borealText(.subheadline).environment(\.dynamicTypeSize, size),
            width: Self.phoneWidth - avatarColumn)
        let spacing = 2 * BorealTokens.Spacing.small + BorealTokens.Spacing.extraSmall
        #expect(row.height >= name.height + preview.height + spacing)
    }

    @Test("a metric row sets its figure beside its label at the ordinary text sizes")
    func metricRowSideBySide() throws {
        let parts = try metricRowParts(at: .large)
        #expect(parts.row.height < parts.label.height + parts.value.height + Self.metricRowPadding)
    }

    /// The heights of a metric row, of its label alone and of its figure alone, at `size`.
    private func metricRowParts(at size: DynamicTypeSize) throws -> MetricRowParts {
        let row = try measure(
            MetricRow("Warm-up", value: "15 min · Z2").environment(\.dynamicTypeSize, size), width: Self.wideWidth)
        let label = try measure(Text(verbatim: "Warm-up").borealText(.callout).environment(\.dynamicTypeSize, size))
        let value = try measure(
            Text(verbatim: "15 min · Z2").borealNumber(.footnote).environment(\.dynamicTypeSize, size))
        return MetricRowParts(row: row, label: label, value: value)
    }

    // The text styles keep one size on the Mac whatever the Dynamic Type size, so the layouts that
    // switch on it are measured on the simulator.
    #if os(iOS)
        private static let largest = DynamicTypeSize.accessibility5

        @Test("a metric row puts its figure under its label at the accessibility sizes")
        func metricRowStacks() throws {
            let parts = try metricRowParts(at: Self.largest)
            #expect(parts.row.height >= parts.label.height + parts.value.height + Self.metricRowPadding)
        }

        @Test("an avatar grows with the person's text size", arguments: BorealAvatar.Size.allCases)
        func avatarGrows(size: BorealAvatar.Size) throws {
            let drawn = try measure(
                BorealAvatar(.initials("M"), size: size).environment(\.dynamicTypeSize, Self.largest))
            #expect(drawn.width > size.side)
            #expect(drawn.width == drawn.height)
        }

        @Test("a room row drops its avatar and stacks its facts at the accessibility sizes")
        func roomRowStacks() throws {
            let row = try measure(
                RoomRow(name: "Saturday club", avatar: .initials("SC"), preview: "Sam: Me!", time: "12:14")
                    .environment(\.dynamicTypeSize, Self.largest), width: Self.wideWidth)
            let name = try measure(
                Text(verbatim: "Saturday club").borealText(.callout).environment(\.dynamicTypeSize, Self.largest))
            let preview = try measure(
                Text(verbatim: "Sam: Me!").borealText(.subheadline).environment(\.dynamicTypeSize, Self.largest))
            let time = try measure(
                Text(verbatim: "12:14").borealNumber(.caption).environment(\.dynamicTypeSize, Self.largest))
            #expect(row.height >= name.height + preview.height + time.height)
        }

        /// The most of the screen the Today strip may cover at the largest text size, so that with the
        /// composer under it the dock leaves most of the screen to the thread. Its overline and title
        /// each wrap to two lines there (one cap for every row's text), which takes 27.5% of a phone.
        private static let stripScreenShare: CGFloat = 0.28

        @Test("the Today strip stays a small part of the screen at the largest text size")
        func stripHeightAtLargestSize() throws {
            let strip = try measure(
                TodayStrip(
                    overline: "Offline · your plan stays readable", title: "Sortie vélo · 1 h 40", suffix: "done",
                    tone: .warning, accessibilityLabel: "Today: Sortie vélo · 1 h 40. Open Today."
                ) {}
                .environment(\.dynamicTypeSize, Self.largest),
                width: Self.phoneWidth - 2 * BorealTokens.Spacing.smMd)
            #expect(strip.height <= Self.phoneHeight * Self.stripScreenShare, "the strip is \(strip.height) pt high")
        }

        @Test("an agent turn gives its text the full width at the accessibility sizes")
        func agentProseIsNotIndented() throws {
            let text = "Three blocks instead of four"
            let turn = try measure(
                AgentMessage(AttributedString(text), name: "D", role: "a")
                    .environment(\.dynamicTypeSize, Self.largest))
            let prose = try measure(
                Text(verbatim: text).borealText(.callout).environment(\.dynamicTypeSize, Self.largest))
            let indented = try measure(
                AgentMessage(AttributedString(text), name: "D", role: "a"))
            let standardProse = try measure(Text(verbatim: text).borealText(.callout))
            // Indented, the turn is wider than its prose by the avatar and the gap; at the largest size it is not.
            #expect(indented.width >= standardProse.width + ComponentMetrics.threadAvatar)
            #expect(turn.width <= prose.width + 1)
        }
    #endif
}
