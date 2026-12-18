// ABOUTME: Tests how a room presents itself: who each of its rows speaks as, its header line, its initials and its search.
// ABOUTME: Rows are composed from transcript entries as the server sends them; lists are the live captures.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrChat

/// The one row `entry` composes into, beside no row of the reader's own.
private func roomRow(_ entry: TranscriptEntry) throws -> RoomAttribution {
    try #require(RoomThread.compose(own: [], room: [entry]).first?.room)
}

private let coachID = "user-coach"

@Suite("Room voice")
struct RoomVoiceTests {
    @Test("another member's words carry their name, and the coach role only for the group's human coach")
    func memberWords() throws {
        let bobLine = try roomRow(try entry("e-1", at: "2026-09-14T11:00:00Z"))
        #expect(RoomVoice.of(bobLine, humanCoachID: coachID) == .memberWords(name: "Bob", isHumanCoach: false))
        let coachLine = try roomRow(
            try entry("e-2", at: "2026-09-14T11:00:00Z", author: coachID, authorName: "Marc"))
        #expect(RoomVoice.of(coachLine, humanCoachID: coachID) == .memberWords(name: "Marc", isHumanCoach: true))
        #expect(RoomVoice.of(coachLine, humanCoachID: nil) == .memberWords(name: "Marc", isHumanCoach: false))
    }

    @Test("a member the transcript does not name carries no name, never an empty one", arguments: [nil, ""])
    func unnamedMember(authorName: String?) throws {
        let line = try roomRow(try entry("e-1", at: "2026-09-14T11:00:00Z", authorName: authorName))
        #expect(RoomVoice.of(line, humanCoachID: coachID) == .memberWords(name: nil, isHumanCoach: false))
        let coachLine = try roomRow(
            try entry("e-2", at: "2026-09-14T11:00:00Z", author: coachID, authorName: authorName))
        #expect(RoomVoice.of(coachLine, humanCoachID: coachID) == .memberWords(name: nil, isHumanCoach: true))
    }

    @Test("the reader's own room line is their own words")
    func ownWords() throws {
        let own = try roomRow(try entry("e-1", at: "2026-09-14T11:00:00Z", own: true, author: alice))
        #expect(RoomVoice.of(own, humanCoachID: nil) == .ownWords)
    }

    @Test("the agent's reply names the member it answered, unless it answered the reader")
    func agentReplies() throws {
        let toBob = try roomRow(
            try entry("e-1", at: "2026-09-14T11:00:00Z", speaker: .agent, content: "Keep it at 2h."))
        #expect(RoomVoice.of(toBob, humanCoachID: nil) == .agentReply(answering: "Bob"))
        let toNobodyNamed = try roomRow(
            try entry("e-2", at: "2026-09-14T11:00:00Z", speaker: .agent, author: nil, authorName: nil))
        #expect(RoomVoice.of(toNobodyNamed, humanCoachID: nil) == .agentReply(answering: nil))
        let toReader = try roomRow(
            try entry("e-3", at: "2026-09-14T11:00:00Z", speaker: .agent, own: true, author: alice))
        #expect(RoomVoice.of(toReader, humanCoachID: nil) == .agentReplyToReader)
    }

    @Test("a correction names its coach, the member answered and the reply's opening")
    func corrections() throws {
        let corrects = CorrectedReply(entryID: "e-0", messageID: "bob-msg-2", excerpt: "Keep it at 2h, Bob.")
        let toBob = try roomRow(
            try entry(
                "e-1", at: "2026-09-14T11:00:00Z", speaker: .correction, content: "Make it 90 minutes.",
                corrects: corrects, corrector: Corrector(userID: coachID, displayName: "Marc")))
        #expect(
            RoomVoice.of(toBob, humanCoachID: coachID)
                == .correction(coach: "Marc", member: "Bob", ofReader: false, excerpt: "Keep it at 2h, Bob."))
        let ofReader = try roomRow(
            try entry(
                "e-2", at: "2026-09-14T11:00:00Z", speaker: .correction, own: true, author: alice, authorName: "Alice",
                corrects: CorrectedReply(entryID: "e-0", messageID: nil, excerpt: ""),
                corrector: Corrector(userID: coachID, displayName: nil)))
        #expect(
            RoomVoice.of(ofReader, humanCoachID: coachID)
                == .correction(coach: nil, member: "Alice", ofReader: true, excerpt: nil))
    }

    @Test("a correction whose answered member is not named carries no member, never an empty one")
    func correctionOfUnnamedMember() throws {
        let unnamed = try roomRow(
            try entry(
                "e-1", at: "2026-09-14T11:00:00Z", speaker: .correction, authorName: "",
                corrects: CorrectedReply(entryID: "e-0", messageID: nil, excerpt: "Keep it at 2h."),
                corrector: Corrector(userID: coachID, displayName: "Marc")))
        #expect(
            RoomVoice.of(unnamed, humanCoachID: coachID)
                == .correction(coach: "Marc", member: nil, ofReader: false, excerpt: "Keep it at 2h."))
    }

    @Test("a correction's heading names whom the transcript names, and is dropped when it would name nobody")
    func correctionHeadings() {
        #expect(CorrectionHeading.of(coach: "Marc", member: nil, ofReader: true) == .ownNamed(coach: "Marc"))
        #expect(CorrectionHeading.of(coach: nil, member: "Alice", ofReader: true) == .own)
        #expect(
            CorrectionHeading.of(coach: "Marc", member: "Bob", ofReader: false)
                == .toNamed(coach: "Marc", member: "Bob"))
        #expect(CorrectionHeading.of(coach: nil, member: "Bob", ofReader: false) == .toMember("Bob"))
        #expect(CorrectionHeading.of(coach: "Marc", member: nil, ofReader: false) == nil)
        #expect(CorrectionHeading.of(coach: nil, member: nil, ofReader: false) == nil)
    }

    @Test("a withheld entry keeps its place as a placeholder for words or for a reply")
    func withheld() throws {
        let words = try roomRow(try withheldEntry("e-1", at: "2026-09-14T11:00:00Z"))
        #expect(RoomVoice.of(words, humanCoachID: coachID) == .withheldWords)
        let reply = TranscriptEntry(
            id: "e-2", speaker: .agent, withheld: true, own: false, authorUserID: nil, authorDisplayName: nil,
            content: nil, messageID: nil, corrects: nil, corrector: nil, createdAt: try instant("2026-09-14T11:00:01Z"))
        #expect(RoomVoice.of(try roomRow(reply), humanCoachID: coachID) == .withheldReply)
    }

    @Test("a speaker this build has never heard of reads as its author's line")
    func unknownSpeaker() throws {
        let line = try roomRow(
            try entry("e-1", at: "2026-09-14T11:00:00Z", speaker: TranscriptSpeaker(rawValue: "observer")))
        #expect(RoomVoice.of(line, humanCoachID: nil) == .memberWords(name: "Bob", isHumanCoach: false))
    }
}

@Suite("Room names")
struct RoomNamesTests {
    @Test("a room's agent is its group's, before the conversation's own and never an empty title")
    func agentTitle() {
        #expect(
            ThreadAgent.title(groupAgentTitle: "Tri — longue distance Agent", conversationAgentTitle: nil)
                == "Tri — longue distance Agent")
        #expect(ThreadAgent.title(groupAgentTitle: "Group Agent", conversationAgentTitle: "Bound") == "Group Agent")
        #expect(
            ThreadAgent.title(groupAgentTitle: "", conversationAgentTitle: "Ultra-Trail Agent") == "Ultra-Trail Agent")
        #expect(ThreadAgent.title(groupAgentTitle: nil, conversationAgentTitle: "") == nil)
        #expect(ThreadAgent.title(groupAgentTitle: nil, conversationAgentTitle: nil) == nil)
    }

    @Test("a stored reply decodes the agent that answered it, and a row without the field decodes nil")
    func answeredByWire() throws {
        let decoder = WireCoding.makeDecoder()
        let mentioned = Data(
            #"{"id":"m1","role":"assistant","content":"Ok","created_at":"2026-12-05T12:00:00Z","answered_by":"agent-1","answered_by_title":"Recovery Coach"}"#
                .utf8)
        let legacy = Data(#"{"id":"m2","role":"assistant","content":"Ok","created_at":"2026-12-05T12:00:00Z"}"#.utf8)
        #expect(try decoder.decode(ChatMessage.self, from: mentioned).answeredByTitle == "Recovery Coach")
        #expect(try decoder.decode(ChatMessage.self, from: legacy).answeredByTitle == nil)
    }

    @Test(
        "initials are the first letters of the first and the last word",
        arguments: [
            ("Club du samedi", "CS"), ("TrainingPeaks Squad", "TS"), ("Tri — longue distance", "TD"),
            ("équipe", "É"), ("  marc   et   dravr ", "MD"), ("2026 🏃 Relais", "R"), ("", ""), ("— 42", ""),
        ])
    func initials(name: String, expected: String) {
        #expect(RoomInitials.of(name, locale: Locale(identifier: "fr_CA")) == expected)
    }
}

@Suite("Thread search")
struct ThreadSearchTests {
    @Test("a blank query keeps every thread, in the server's order")
    func blankQuery() throws {
        let threads = try Fixture.athleteRoomsList.decode(ConversationList.self).conversations
        #expect(ThreadSearch.filter(threads, query: "  ", productName: "Dravr") == threads)
    }

    @Test("a query finds a room by its name, ignoring case and accents")
    func byName() throws {
        let threads = try Fixture.athleteRoomsList.decode(ConversationList.self).conversations
        let room = try #require(threads.first { $0.groupID != nil })
        let name = try #require(room.groupName)
        let query = String(name.prefix(4)).uppercased()
        #expect(ThreadSearch.filter(threads, query: query, productName: "Dravr").map(\.id).contains(room.id))
        #expect(ThreadSearch.filter(threads, query: "zzqx", productName: "Dravr").isEmpty)
    }

    @Test("a query finds a thread by its last words")
    func byPreview() throws {
        let threads = try Fixture.roomsListAfterSend.decode(ConversationList.self).conversations
        let personal = try #require(threads.first { $0.personal })
        #expect(ThreadSearch.filter(threads, query: "dravr status", productName: "Dravr").map(\.id) == [personal.id])
    }

    @Test("the reader's own thread is found by the product's name it goes by, and by its specialist's title")
    func ownThreadByProductName() throws {
        let threads = try Fixture.athleteRoomsList.decode(ConversationList.self).conversations
        let personal = try #require(threads.first { $0.personal })
        #expect(!personal.title.localizedStandardContains("dravr"))
        #expect(ThreadSearch.filter(threads, query: "DRAVR", productName: "Dravr").map(\.id) == [personal.id])
        #expect(ThreadSearch.filter(threads, query: "ultra", productName: "Dravr").map(\.id) == [personal.id])
    }

    @Test("a query finds a thread by its agent's title when neither its name nor its last words hold it")
    func byAgentTitle() throws {
        let thread = try summary(title: "Morning check", agentTitle: "Ultra-Trail Agent", preview: "Easy 40 minutes.")
        let other = try summary(title: "Club du samedi", agentTitle: nil, preview: "See you at 8.")
        let threads = [other, thread]
        #expect(!thread.title.localizedStandardContains("trail"))
        #expect(thread.lastMessage?.preview.localizedStandardContains("trail") == false)
        #expect(ThreadSearch.filter(threads, query: "TRAIL", productName: "Dravr").map(\.id) == [thread.id])
    }
}

/// A row of the conversation list, decoded from the wire's shape as the list route sends it.
private func summary(title: String, agentTitle: String?, preview: String) throws -> ConversationSummary {
    let row: [String: Any?] = [
        "id": UUID().uuidString, "title": title, "model": "gemini-2.5-flash", "message_count": 2,
        "total_tokens": 0, "agent_id": nil, "agent_handle": nil, "agent_title": agentTitle, "group_id": nil,
        "group_name": nil, "channel_type": "web", "archived_at": nil, "personal": false, "subject_user_id": nil,
        "subject_group_id": nil, "subject_display_name": nil,
        "last_message": ["preview": preview, "role": "assistant", "created_at": "2026-11-28T09:55:54Z"],
        "unread_count": 0, "created_at": "2026-11-28T09:55:51Z", "updated_at": "2026-11-28T09:55:54Z",
    ]
    let data = try JSONSerialization.data(withJSONObject: row.mapValues { $0 ?? NSNull() })
    return try WireCoding.makeDecoder().decode(ConversationSummary.self, from: data)
}
