// ABOUTME: Pins what the components say and decide without drawing: VoiceOver sentences, styled lines, the send rule.
// ABOUTME: Also pins the mark's geometry and the card fill per appearance, which no render test can read back.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

@MainActor
@Suite("Component speech and rules")
struct ComponentSpeechTests {
    @Test(
        "a draft is sendable only when it holds a character that is not white space",
        arguments: [
            ("", false), ("   ", false), ("\n\t ", false), ("ok", true), ("  ok  ", true), ("\nok", true),
        ])
    func sendRule(draft: String, expected: Bool) {
        #expect(ComposerBar.canSend(draft) == expected)
    }

    @Test("VoiceOver names the reader before their own words, then the time and the line under the bubble")
    func ownBubbleSpeech() {
        let spoken = MessageBubble.spokenLabel(
            text: "Tired: lighten it", sender: .own(spokenName: "You"), time: "08:05", footnote: "From the lock screen")
        #expect(spoken == "You, Tired: lighten it, 08:05, From the lock screen")
    }

    @Test("VoiceOver reads someone else's name and role before their words, and leaves out what is absent")
    func otherBubbleSpeech() {
        let coach = MessageBubble.spokenLabel(
            text: "Good ride.", sender: .other(name: "Marc", role: "coach", initials: "M"), time: "19:02",
            footnote: nil)
        #expect(coach == "Marc, coach, Good ride., 19:02")
        let member = MessageBubble.spokenLabel(
            text: "Me!", sender: .other(name: "Sam", initials: "S"), time: nil, footnote: "  ")
        #expect(member == "Sam, Me!")
        let unnamed = MessageBubble.spokenLabel(
            text: "Me!", sender: .other(name: nil, role: "coach", initials: ""), time: nil, footnote: nil)
        #expect(unnamed == "coach, Me!")
    }

    @Test("the name line over a bubble is the name, then the role after a separator")
    func nameLine() throws {
        let line = try #require(MessageBubble.nameLine(name: "Marc", role: "coach"))
        #expect(String(line.characters) == "Marc" + ComponentMetrics.inlineSeparator + "coach")
        #expect(MessageBubble.nameLine(name: "Sam", role: nil).map { String($0.characters) } == "Sam")
        #expect(MessageBubble.nameLine(name: "Sam", role: "").map { String($0.characters) } == "Sam")
    }

    @Test("a room title's large content view shows its name and its line, whole")
    func roomTitleLargeContent() {
        #expect(
            RoomTitle.largeContentLabel(name: "TrainingPeaks Squad", subtitle: "Alice Johnson, coach · Dravr, agent")
                == "TrainingPeaks Squad, Alice Johnson, coach · Dravr, agent")
        #expect(RoomTitle.largeContentLabel(name: "Club du samedi", subtitle: nil) == "Club du samedi")
    }

    @Test("an unnamed speaker gets the role alone, with no separator, or no name line at all")
    func unnamedNameLine() {
        #expect(MessageBubble.nameLine(name: nil, role: "coach").map { String($0.characters) } == "coach")
        #expect(MessageBubble.nameLine(name: "", role: nil) == nil)
        #expect(MessageBubble.nameLine(name: nil, role: "") == nil)
    }

    @Test("a streaming agent turn tells VoiceOver that more is coming; a whole one does not")
    func agentSpeech() {
        let streaming = AgentMessage<EmptyView>.spokenLabel(
            name: "Dravr", role: "agent", time: "08:05", text: "Three blocks",
            phase: .streaming(spokenStatus: "Writing"))
        #expect(streaming == "Dravr, agent, 08:05, Three blocks, Writing")
        let complete = AgentMessage<EmptyView>.spokenLabel(
            name: "Dravr", role: "agent", time: nil, text: "Three blocks", phase: .complete)
        #expect(complete == "Dravr, agent, Three blocks")
        // Before the first word arrives, the turn is announced by its status alone.
        let empty = AgentMessage<EmptyView>.spokenLabel(
            name: "Dravr", role: "agent", time: nil, text: "", phase: .streaming(spokenStatus: "Writing"))
        #expect(empty == "Dravr, agent, Writing")
    }

    @Test("a turn signed with the product's name is spoken with no role between the name and the time")
    func productTurnSpeech() {
        let spoken = AgentMessage<EmptyView>.spokenLabel(
            name: "Dravr", role: nil, time: "9:55 AM", text: "Rest on Sunday.", phase: .complete)
        #expect(spoken == "Dravr, 9:55 AM, Rest on Sunday.")
    }

    @Test("a byline sets the role after the name and the time after a dot, or the time after the name alone")
    func bylineText() {
        let tagged = AgentMessage<EmptyView>.bylineText(name: "Club Agent", role: "agent", time: "09:57")
        #expect(String(tagged.characters) == "Club Agent\u{2002}agent · 09:57")
        let product = AgentMessage<EmptyView>.bylineText(name: "Dravr", role: nil, time: "09:54")
        #expect(String(product.characters) == "Dravr\u{2002}09:54")
        #expect(String(AgentMessage<EmptyView>.bylineText(name: "Dravr", role: "", time: nil).characters) == "Dravr")
    }

    @Test("a time in the thread is SF with tabular digits, never the mono face of compared numbers")
    func timesAreSystemFace() throws {
        let byline = AgentMessage<EmptyView>.bylineText(name: "Dravr", role: nil, time: "09:54")
        let bylineTime = try #require(byline.runs.last)
        #expect(String(byline[bylineTime.range].characters) == "09:54")
        #expect(bylineTime.font == BorealTextStyle.caption.font.monospacedDigit())
        for isOwn in [true, false] {
            let bubble = MessageBubble.content("On my way.", time: "09:55", isOwn: isOwn, isEmphasised: false)
            let bubbleTime = try #require(bubble.runs.last)
            #expect(String(bubble[bubbleTime.range].characters) == "\u{2002}09:55")
            #expect(bubbleTime.font == BorealTextStyle.bubbleTimestamp.font.monospacedDigit())
        }
    }

    @Test("a room row says it is unread only when it is given the words for it")
    func roomSpeech() {
        #expect(
            RoomRow.spokenLabel(name: "Saturday club", unreadLabel: "12 unread", preview: "Sam: Me!", time: "12:14")
                == "Saturday club, 12 unread, Sam: Me!, 12:14")
        #expect(RoomRow.spokenLabel(name: "Dravr", unreadLabel: nil, preview: nil, time: "Mon") == "Dravr, Mon")
    }

    @Test("a styled line keeps each part's font and colour and drops the empty parts")
    func styledLine() throws {
        let line = StyledLine.make([
            StyledLine.Part("Marc", color: BorealTokens.Colors.onSurface, style: .caption),
            StyledLine.Part("", color: BorealTokens.Colors.error, style: .body),
            StyledLine.Part(" · coach", color: BorealTokens.Colors.outline, style: .caption),
        ])
        #expect(String(line.characters) == "Marc · coach")
        let runs = Array(line.runs)
        try #require(runs.count == 2)
        #expect(runs[0].foregroundColor == BorealTokens.Colors.onSurface)
        #expect(runs[1].foregroundColor == BorealTokens.Colors.outline)
        #expect(runs.allSatisfy { $0.font != nil })
    }

    @Test("a spoken sentence trims each part and skips the blank ones")
    func spokenParts() {
        #expect(StyledLine.spoken([" a ", nil, "", "\n", "b"]) == "a, b")
        #expect(StyledLine.spoken([nil, " "]).isEmpty)
    }

    @Test("each status tone has its own colour, so the dot repeats the sentence's meaning")
    func toneColours() {
        let colours = StatusTone.allCases.map(\.color)
        #expect(Set(colours.map(\.description)).count == StatusTone.allCases.count)
        #expect(StatusTone.success.color == BorealTokens.Colors.success)
        #expect(StatusTone.error.color == BorealTokens.Colors.error)
    }

    @Test("a card sits on the lowest surface in light and on a raised one in dark")
    func cardFill() {
        var light = EnvironmentValues()
        light.colorScheme = .light
        var dark = EnvironmentValues()
        dark.colorScheme = .dark
        #expect(BorealCardFill().resolve(in: light) == BorealTokens.Colors.surfaceContainerLowest)
        #expect(BorealCardFill().resolve(in: dark) == BorealTokens.Colors.surfaceContainerHigh)
    }

    @Test(
        "the mark fits the largest centred square of its frame",
        arguments: [
            CGRect(x: 0, y: 0, width: 64, height: 64), CGRect(x: 10, y: 20, width: 200, height: 100),
            CGRect(x: 0, y: 0, width: 30, height: 90),
        ])
    func markFits(rect: CGRect) {
        let bounds = DravrMark().path(in: rect).boundingRect
        let side = min(rect.width, rect.height)
        let square = CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
        #expect(!bounds.isEmpty)
        #expect(square.insetBy(dx: -0.01, dy: -0.01).contains(bounds))
        // The drawing fills most of its square, so it is not lost in a corner of it.
        #expect(bounds.width > side / 2)
        #expect(bounds.height > side / 2)
    }

    @Test("a failed step draws a cross in the error colour, never the check of a step that succeeded")
    func failedStepMark() throws {
        let failed = try #require(ProgressNote.mark(for: .failed(spokenStatus: "Failed")))
        let finished = try #require(ProgressNote.mark(for: .finished))
        #expect(failed.symbol != finished.symbol)
        #expect(failed.color == BorealTokens.Colors.error)
        #expect(finished.color == BorealTokens.Colors.success)
        #expect(ProgressNote.mark(for: .running) == nil)
    }

    @Test("VoiceOver hears that a step failed, since the cross that shows it is hidden from it")
    func progressSpeech() {
        #expect(
            ProgressNote.spokenLabel(title: "get_activities", state: .failed(spokenStatus: "Failed"))
                == "get_activities, Failed")
        #expect(ProgressNote.spokenLabel(title: "dispatch", state: .running) == "dispatch")
        #expect(ProgressNote.spokenLabel(title: "dispatch", state: .finished) == "dispatch")
    }

    @Test("a status that waits on someone or failed is set semibold in the full ink; a settled one is not")
    func statusLineEmphasis() {
        for tone in [StatusTone.warning, .error] {
            #expect(StatusLine.ink(for: tone) == BorealTokens.Colors.onSurface)
            #expect(StatusLine.weight(for: tone) == BorealTokens.Weight.semibold)
        }
        for tone in [StatusTone.neutral, .success] {
            #expect(StatusLine.ink(for: tone) == BorealTokens.Colors.onSurfaceVariant)
            #expect(StatusLine.weight(for: tone) == BorealTokens.Weight.normal)
        }
    }

    @Test("a message takes at most the canvas's share of the thread, and nearly all of it at the accessibility sizes")
    func bubbleColumnWidth() {
        let thread: CGFloat = 390
        #expect(MessageBubble.columnWidth(isOwn: true, isAccessibilitySize: false)(thread) == thread * 0.84)
        #expect(MessageBubble.columnWidth(isOwn: false, isAccessibilitySize: false)(thread) == thread * 0.8)
        #expect(MessageBubble.columnWidth(isOwn: true, isAccessibilitySize: true)(thread) == thread - 16)
        #expect(MessageBubble.columnWidth(isOwn: false, isAccessibilitySize: true)(thread) == thread - 16)
    }

    @Test("the Today strip keeps to one line at the accessibility sizes only")
    func stripIsCompact() {
        #expect(TodayStrip.isCompact(at: .accessibility1))
        #expect(TodayStrip.isCompact(at: .accessibility5))
        #expect(!TodayStrip.isCompact(at: .xxxLarge))
        #expect(!TodayStrip.isCompact(at: .large))
    }

    @Test("the composer keeps to one line at the accessibility sizes until the person writes, then grows to three")
    func composerSize() {
        let standard = ComposerBar.Size(fieldLines: 1...5, placeholderLines: nil)
        for (focused, draft) in [(false, false), (true, false), (false, true), (true, true)] {
            #expect(ComposerBar.size(isAccessibilitySize: false, isFocused: focused, hasDraft: draft) == standard)
        }
        #expect(
            ComposerBar.size(isAccessibilitySize: true, isFocused: false, hasDraft: false)
                == ComposerBar.Size(fieldLines: 1...1, placeholderLines: 1))
        let writing = ComposerBar.Size(fieldLines: 1...3, placeholderLines: 3)
        #expect(ComposerBar.size(isAccessibilitySize: true, isFocused: true, hasDraft: false) == writing)
        #expect(ComposerBar.size(isAccessibilitySize: true, isFocused: false, hasDraft: true) == writing)
    }

    @Test(
        "the mark's stroke is the canvas's at each size it draws: 7 units at 13 and 14 px, 6 at 16, 5 from 24",
        arguments: [(CGFloat(13), CGFloat(7)), (14, 7), (15.84, 6), (16, 6), (24, 5), (30, 5)])
    func markStrokeUnits(side: CGFloat, units: CGFloat) {
        #expect(abs(DravrMark.strokeStyle(side: side).lineWidth - side * units / 64) < 0.0001)
    }

    @Test("the mark's stroke is heavier in proportion below 24 pt and grows with the side")
    func markStroke() {
        let small = DravrMark.strokeStyle(side: 16)
        let large = DravrMark.strokeStyle(side: 64)
        #expect(small.lineCap == .round)
        #expect(small.lineWidth / 16 > large.lineWidth / 64)
        #expect(large.lineWidth > small.lineWidth)
    }
}
