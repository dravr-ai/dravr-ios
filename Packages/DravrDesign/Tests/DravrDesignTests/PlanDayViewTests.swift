// ABOUTME: Tests the Today and Week sheet blocks: what VoiceOver reads for a week day, their heights and restacking.
// ABOUTME: A row below a touch target, or one that stops restacking at the largest text sizes, fails here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

@MainActor
@Suite("Plan day blocks")
struct PlanDayViewTests {
    private static let phoneWidth: CGFloat = 390
    private static let wideWidth: CGFloat = 2000

    init() throws {
        try BorealFonts.register()
    }

    @Test("VoiceOver reads a week day's date, then today, the plan, what was recorded and the status")
    func weekDaySpeech() {
        let today = WeekDayRow(
            weekday: "Sat", day: "28", spokenDate: "Saturday, November 28", todayLabel: "Today",
            lines: [.init(title: "Long run", suffix: "1h 30m")], details: ["Morning Run · 52 min"], status: "done")
        #expect(today.spoken == "Saturday, November 28, Today, Long run, 1h 30m, Morning Run · 52 min, done")
        let rest = WeekDayRow(
            weekday: "Sun", day: "29", spokenDate: "Sunday, November 29", lines: [.init("Rest", isMuted: true)])
        #expect(rest.spoken == "Sunday, November 29, Rest")
    }

    @Test("a week day and a timeline item are at least one touch target high")
    func heights() throws {
        let row = try measure(
            WeekDayRow(weekday: "Sun", day: "29", spokenDate: "Sunday", lines: [.init("Rest", isMuted: true)]),
            width: Self.phoneWidth)
        #expect(row.height >= ComponentMetrics.weekRowHeight)
        let item = try measure(
            TimelineRow("Run", time: "07:12", accessibilityLabel: "Done: Run"), width: Self.phoneWidth)
        #expect(item.height >= ComponentMetrics.minimumHitTarget)
    }

    @Test("a session's line without a length reads its title alone")
    func lineWithoutSuffix() {
        let row = WeekDayRow(
            weekday: "Tue", day: "24", spokenDate: "Tuesday, November 24",
            lines: [.init(title: "Easy run", suffix: nil)])
        #expect(row.spoken == "Tuesday, November 24, Easy run")
    }

    @Test("a timeline item still to come is a touch target high, like a done one")
    func upcomingHeight() throws {
        let item = try measure(
            TimelineRow("Threshold", time: nil, state: .upcoming, accessibilityLabel: "Coming up: Threshold"),
            width: Self.phoneWidth)
        #expect(item.height >= ComponentMetrics.minimumHitTarget)
    }

    @Test("a section with no leading rule is shorter by the rule and the gap under it")
    func leadingRule() throws {
        let ruled = try measure(SessionSection(title: "Threshold", detail: "57 min"), width: Self.phoneWidth)
        let bare = try measure(
            SessionSection(title: "Threshold", detail: "57 min", showsLeadingRule: false), width: Self.phoneWidth)
        #expect(ruled.height - bare.height == ComponentMetrics.hairline + BorealTokens.Spacing.medium)
    }

    @Test("a row with no figure is still one touch target high")
    func rowWithoutFigure() throws {
        let row = try measure(MetricRow("Strides", value: nil), width: Self.phoneWidth)
        #expect(row.height >= ComponentMetrics.minimumHitTarget)
    }

    @Test("a session section with steps is taller than its heading alone")
    func sessionSectionRows() throws {
        let heading = try measure(SessionSection(title: "Threshold", detail: "57 min"), width: Self.phoneWidth)
        let withSteps = try measure(
            SessionSection(title: "Threshold", detail: "57 min") {
                MetricRow("Warm-up", value: "15 min")
                MetricRow("Cool-down", value: "10 min")
            }, width: Self.phoneWidth)
        #expect(withSteps.height >= heading.height + 2 * ComponentMetrics.minimumHitTarget)
    }

    // The text styles keep one size on the Mac whatever the Dynamic Type size, so the layouts that
    // switch on it are measured on the simulator.
    #if os(iOS)
        private static let largest = DynamicTypeSize.accessibility5

        @Test("a timeline item puts its time under its text at the accessibility sizes")
        func timelineStacks() throws {
            let item = try measure(
                TimelineRow("Morning Run", time: "07:12", accessibilityLabel: "Done: Morning Run")
                    .environment(\.dynamicTypeSize, Self.largest), width: Self.wideWidth)
            let text = try measure(
                Text(verbatim: "Morning Run").borealText(.callout).environment(\.dynamicTypeSize, Self.largest))
            let time = try measure(
                Text(verbatim: "07:12").borealNumber(.footnote).environment(\.dynamicTypeSize, Self.largest))
            #expect(item.height >= text.height + time.height)
        }

        @Test("the view switcher grows with the text at the accessibility sizes, where the segmented picker does not")
        func switcherGrows() throws {
            let options: [ViewSwitcher<Int>.Option] = [.init(0, "Today"), .init(1, "Week")]
            let switcher = try measure(
                ViewSwitcher("View", selection: .constant(0), options: options)
                    .environment(\.dynamicTypeSize, Self.largest), width: Self.phoneWidth)
            let title = try measure(
                Text(verbatim: "Today").borealText(.subheadline).environment(\.dynamicTypeSize, Self.largest))
            #expect(switcher.height >= max(title.height, ComponentMetrics.minimumHitTarget))
        }

        @Test("a week day puts its stamp above its text at the accessibility sizes")
        func weekDayStacks() throws {
            let row = try measure(
                WeekDayRow(weekday: "Sat", day: "28", spokenDate: "Saturday", lines: [.init("Long run")])
                    .environment(\.dynamicTypeSize, Self.largest), width: Self.wideWidth)
            let stamp = try measure(
                Text(verbatim: "28").borealNumber(.callout).environment(\.dynamicTypeSize, Self.largest))
            let line = try measure(
                Text(verbatim: "Long run").borealText(.callout).environment(\.dynamicTypeSize, Self.largest))
            #expect(row.height >= stamp.height + line.height)
        }
    #endif
}
