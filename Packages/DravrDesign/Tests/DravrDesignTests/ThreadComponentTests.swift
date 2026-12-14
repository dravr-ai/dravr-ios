// ABOUTME: Lays out the thread's run continuations and the reply cards: what a run leaves out, how choices wrap.
// ABOUTME: Also pins what the flagged-claim chips say to VoiceOver and the touch target of every choice.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import SwiftUI
import Testing

@testable import DravrDesign

@MainActor
@Suite("Thread runs and reply cards, laid out")
struct ThreadComponentTests {
    private static let phoneWidth: CGFloat = 390
    private static let target = ComponentMetrics.minimumHitTarget

    init() throws {
        try BorealFonts.register()
    }

    @Test("an agent turn that continues a run leaves its byline out")
    func agentContinuation() throws {
        let opening = try measure(
            AgentMessage(AttributedString("Rest on Sunday."), name: "Dravr", role: "agent"), width: Self.phoneWidth)
        let continuing = try measure(
            AgentMessage(AttributedString("Rest on Sunday."), name: "Dravr", role: "agent", showsByline: false),
            width: Self.phoneWidth)
        #expect(continuing.height < opening.height)
    }

    @Test("someone else's message that continues their run leaves their name line out, not the indent")
    func bubbleContinuation() throws {
        let sender = MessageBubble.Sender.other(name: "Marc", role: "coach", initials: "M")
        let opening = try measure(MessageBubble("Good ride.", sender: sender), width: Self.phoneWidth)
        let continuing = try measure(
            MessageBubble("Good ride.", sender: sender, showsSender: false), width: Self.phoneWidth)
        #expect(continuing.height < opening.height)
    }

    @Test("a footnote shows under someone else's bubble too")
    func otherFootnote() throws {
        let sender = MessageBubble.Sender.other(name: "Marc", initials: "M")
        let bare = try measure(MessageBubble("Lighter today.", sender: sender), width: Self.phoneWidth)
        let noted = try measure(
            MessageBubble("Lighter today.", sender: sender, footnote: "On: Run 20 km today"), width: Self.phoneWidth)
        #expect(noted.height > bare.height)
    }

    @Test("a message on its way has the dashed outline and the clock; a failed one only the error mark")
    func deliveryMarks() {
        #expect(MessageBubble.footnoteMark(for: .sent) == nil)
        #expect(
            MessageBubble.footnoteMark(for: .pending)
                == .init(symbol: "clock", ink: BorealTokens.Colors.onSurfaceVariant))
        #expect(
            MessageBubble.footnoteMark(for: .failed)
                == .init(symbol: "exclamationmark.circle", ink: BorealTokens.Colors.error))
        #expect(MessageBubble.isDashed(.pending))
        #expect(!MessageBubble.isDashed(.failed))
        #expect(!MessageBubble.isDashed(.sent))
    }

    @Test("choices that fit share a line, and wrap onto the next when they do not")
    func choicesWrap() throws {
        let few = ReplyChoices(title: nil, choices: [.init(id: 0, label: "Yes", opensLink: false) {}])
        let many = ReplyChoices(
            title: nil,
            choices: (0..<8).map { .init(id: $0, label: "Choice number \($0)", opensLink: false) {} })
        let one = try measure(few, width: Self.phoneWidth)
        let wrapped = try measure(many, width: Self.phoneWidth)
        #expect(one.height >= Self.target)
        #expect(wrapped.height >= 2 * Self.target)
        #expect(wrapped.width <= Self.phoneWidth)
    }

    @Test("a choice's label longer than the line wraps inside its button instead of overflowing")
    func longChoice() throws {
        let label = String(repeating: "A long label that goes on ", count: 6)
        let size = try measure(
            ReplyChoices(title: nil, choices: [.init(id: 0, label: label, opensLink: false) {}]),
            offering: Self.phoneWidth)
        #expect(size.width <= Self.phoneWidth)
    }

    @Test("the reconnect card's button is at least one touch target high")
    func reconnectTarget() throws {
        let size = try measure(
            ReconnectCard(before: "", actionLabel: "Reconnect", after: "") {}, width: Self.phoneWidth)
        #expect(size.height >= Self.target)
    }

    @Test("a flagged claim is spoken as the claim, then what is wrong with it")
    func claimSpeech() {
        let claim = ClaimChips.Claim(claim: "VO2max 72", status: "contradicted", isContradicted: true)
        #expect(StyledLine.spoken([claim.claim, claim.status]) == "VO2max 72, contradicted")
    }

    @Test("a room title's subtitle stops at two lines, never taller, however long the member list is")
    func titleLineLimit() throws {
        let width: CGFloat = 220
        let members = "Coach Home, coach · Route — Gran Fondo Agent, agent"
        let twoLines = try measure(
            RoomTitle(name: "Route — Gran Fondo", subtitle: members, avatar: .initials("RF"), shape: .roundedSquare)
                .environment(\.dynamicTypeSize, .large),
            width: width)
        let manyLines = try measure(
            RoomTitle(
                name: "Route — Gran Fondo", subtitle: Array(repeating: members, count: 4).joined(separator: ", "),
                avatar: .initials("RF"), shape: .roundedSquare
            )
            .environment(\.dynamicTypeSize, .large),
            width: width)
        #expect(manyLines.height <= twoLines.height, "two lines \(twoLines), many \(manyLines)")
    }

    #if os(iOS)
        @Test("a long room name wraps onto its second line at the accessibility sizes instead of truncating")
        func titleWraps() throws {
            let width: CGFloat = 340
            let long = try measure(
                RoomTitle(
                    name: "TrainingPeaks Squad Agent", subtitle: "agent", avatar: .symbol("person.2.fill"),
                    shape: .roundedSquare
                )
                .environment(\.dynamicTypeSize, .accessibility5),
                width: width)
            let short = try measure(
                RoomTitle(
                    name: "Dravr", subtitle: "agent", avatar: .symbol("person.2.fill"), shape: .roundedSquare
                )
                .environment(\.dynamicTypeSize, .accessibility5),
                width: width)
            #expect(long.height > short.height)
        }
    #endif

    @Test("a group's member list wraps onto a second line in the bar's narrow slot at the default size")
    func titleSubtitleWrapsAtDefaultSize() throws {
        let width: CGFloat = 220
        let long = try measure(
            RoomTitle(
                name: "Route — Gran Fondo", subtitle: "Coach Home, coach · Route — Gran Fondo Agent, agent",
                avatar: .initials("RF"), shape: .roundedSquare
            )
            .environment(\.dynamicTypeSize, .large),
            width: width)
        let short = try measure(
            RoomTitle(name: "Route — Gran Fondo", subtitle: "agent", avatar: .initials("RF"), shape: .roundedSquare)
                .environment(\.dynamicTypeSize, .large),
            width: width)
        #expect(long.height > short.height)
    }

    @Test("a dock's accessory adds its own row above the strip, and a dock without one adds none")
    func dockAccessory() throws {
        let bare = try measure(
            ThreadDock {
                Text(verbatim: "Today")
            } composer: {
                Text(verbatim: "Compose")
            }, width: Self.phoneWidth)
        let accessorized = try measure(
            ThreadDock {
                GlassCircleButton(symbol: "arrow.down", accessibilityLabel: "Latest messages") {}
            } strip: {
                Text(verbatim: "Today")
            } composer: {
                Text(verbatim: "Compose")
            },
            width: Self.phoneWidth)
        #expect(accessorized.height >= bare.height + Self.target)
    }

    #if os(iOS)
        @Test("a placeholder too long for the field's line wraps at the accessibility sizes instead of being cut")
        func composerPlaceholderWraps() throws {
            func composer(_ prompt: String) -> some View {
                ComposerBar(
                    text: .constant(""), prompt: prompt, fieldLabel: "Message to Ultra-Trail Agent",
                    primary: .send(label: "Send") {}
                )
                .environment(\.dynamicTypeSize, .accessibility5)
            }
            let short = try measure(composer("Hi"), width: Self.phoneWidth)
            let long = try measure(composer("Message Ultra-Trail Agent"), width: Self.phoneWidth)
            #expect(long.height > short.height)
            #expect(long.width <= Self.phoneWidth)
        }

        @Test("choices stack one per line at the accessibility sizes")
        func choicesStack() throws {
            let choices = ReplyChoices(
                title: nil,
                choices: [
                    .init(id: 0, label: "Yes", opensLink: false) {}, .init(id: 1, label: "No", opensLink: false) {},
                ])
            let regular = try measure(choices, width: Self.phoneWidth)
            let large = try measure(
                choices.environment(\.dynamicTypeSize, .accessibility3), width: Self.phoneWidth)
            #expect(large.height >= 2 * regular.height)
        }
    #endif
}
