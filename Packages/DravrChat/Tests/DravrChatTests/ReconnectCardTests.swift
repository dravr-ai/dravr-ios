// ABOUTME: A reconnect offer is drawn once: the sentence in the prose or on the card, and the link only behind the button.
// ABOUTME: Covers prose that repeats the block, prose with words of its own, and a reply whose prose is empty.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrChat

/// A link of the shape the server mints.
private let link = "https://app.example.invalid/r/AbC-12_x"

/// The server's sentences, as its English and French catalogues word them.
private enum Sentence {
    static let linked =
        "Your Garmin connection has expired — I can't fetch your data right now. Reconnect here:\n\n\(link)\n\n"
        + "Once reconnected, ask me again."
    static let before =
        "Your Garmin connection has expired — I can't fetch your data right now. Reconnect here:"
    static let after = "Once reconnected, ask me again."
    static let linkedFrench =
        "La connexion à Garmin a expiré — je ne peux pas récupérer tes données pour le moment. "
        + "Reconnecte ton compte ici :\n\n\(link)\n\nUne fois reconnecté, repose-moi ta question."
    static let bare =
        "One note: your Garmin connection has expired, so what I just showed you comes from your other connected "
        + "accounts. Reconnect Garmin from your settings so I can see everything."
    static let linkedServed =
        "One note: your Garmin connection has expired, so what I just showed you comes from your other connected "
        + "accounts. Reconnect Garmin here so I can see everything:\n\n\(link)"
}

private func prompt(_ text: String) -> ReconnectPrompt {
    ReconnectPrompt(provider: "sciotte_garmin", displayName: "Garmin", url: link, text: text)
}

/// What a landed reply with one reconnect block draws: its prose, and its card's words.
private func drawn(content: String, text: String) throws -> (prose: String, words: ReconnectWords) {
    let message = ChatMessage(id: "m", role: .assistant, content: content, createdAt: .now)
    let cards = ReplyLayout.cards(for: message, streamed: [.prose(text: content), .reconnect(prompt(text))])
    #expect(cards.count == 1)
    guard case .reconnect(let card) = try #require(cards.first) else {
        throw Fixture.Missing(name: "reconnect card")
    }
    #expect(card.url == link)
    return (ReplyLayout.prose(content, beside: cards), ReconnectWords(card))
}

@Suite("A reconnect offer is drawn once")
struct ReconnectCardTests {
    @Test(
        "a reply that is the block's own sentence is drawn by the card alone, around the button",
        arguments: [Sentence.linked, Sentence.linkedFrench])
    func repeatedSentence(_ sentence: String) throws {
        let (prose, words) = try drawn(content: sentence, text: sentence)
        #expect(prose.isEmpty)
        #expect([words.before, words.after] == sentence.components(separatedBy: "\n\n\(link)\n\n"))
    }

    @Test("an answer that carries the block's sentence keeps its own words, and the card says the rest")
    func answerWithSentence() throws {
        let (prose, words) = try drawn(content: "You ran 20 km.\n\n\(Sentence.linked)", text: Sentence.linked)
        #expect(prose == "You ran 20 km.")
        #expect(words.before == Sentence.before)
        #expect(words.after == Sentence.after)
    }

    @Test("prose that says why in other words leaves the card its button only")
    func bareProse() throws {
        let content = "You ran 20 km.\n\n\(Sentence.bare)"
        let (prose, words) = try drawn(content: content, text: Sentence.linkedServed)
        #expect(prose == content)
        #expect(words.before.isEmpty)
        #expect(words.after.isEmpty)
    }

    @Test("an answer beside a sentence with no link in it leaves the card its sentence")
    func linklessSentenceBesideAnAnswer() throws {
        let why = "Your Garmin connection has expired, so nothing new from Garmin reaches me."
        let (prose, words) = try drawn(content: "Your week looks good.", text: why)
        #expect(prose == "Your week looks good.")
        #expect(words.before == why)
        #expect(words.after.isEmpty)
        let streamed = ReplyLayout.streamingCards(text: "Your week", blocks: [.reconnect(prompt(why))])
        #expect(streamed == [.reconnect(prompt(why))])
    }

    @Test("an empty prose leaves the whole sentence to the card, less its link", arguments: ["", " \n", link])
    func emptyProse(_ content: String) throws {
        let (prose, words) = try drawn(content: content, text: Sentence.linked)
        #expect(prose.isEmpty)
        #expect(words.before == Sentence.before)
        #expect(words.after == Sentence.after)
    }

    @Test(
        "a link the button opens is not written in the prose, on its own line or inside one",
        arguments: [
            ("Reconnect Garmin:\n\n\(link)", "Reconnect Garmin:"),
            ("Open \(link) to reconnect.", "Open to reconnect."),
            ("Reconnect at <\(link)>.", "Reconnect at"),
            ("[Reconnect](\(link)) Garmin.", "[Reconnect](\(link)) Garmin."),
            ("Reconnect at [\(link)](\(link)).", "Reconnect at"),
            ("Reconnect here:\n- \(link)", "Reconnect here:"),
            ("Reconnect:\r\n\r\n\(link)\r\n\r\nThen ask.", "Reconnect:\n\n\nThen ask."),
            ("- Garmin\n  - Open \(link) now", "- Garmin\n  - Open now"),
            ("Open \(link)9 instead.", "Open \(link)9 instead."),
        ])
    func rawLink(_ content: String, _ expected: String) throws {
        #expect(try drawn(content: content, text: Sentence.linked).prose == expected)
    }

    @Test("a block with no sentence is its button, and the prose keeps the sentence less its link")
    func emptyText() throws {
        let (prose, words) = try drawn(content: Sentence.linked, text: "")
        #expect(prose.contains(Sentence.before))
        #expect(prose.contains(Sentence.after))
        #expect(!prose.contains(link))
        #expect(words.before.isEmpty)
        #expect(words.after.isEmpty)
    }

    @Test("two connections to make again each keep their sentence when the prose is only one of them")
    func twoConnections() {
        let other = ReconnectPrompt(
            provider: "whoop", displayName: "WHOOP", url: "\(link)-w", text: "WHOOP expired:\n\n\(link)-w")
        let blocks: [ReplyBlock] = [.reconnect(prompt(Sentence.linked)), .reconnect(other)]
        #expect(ReplyLayout.streamingCards(text: Sentence.linked, blocks: blocks) == blocks)
        #expect(ReplyLayout.streamingProse(text: Sentence.linked, blocks: blocks).isEmpty)
    }

    @Test("a block whose sentence holds no link is drawn as it is")
    func linklessSentence() {
        let words = ReconnectWords(prompt("Garmin signed you out."))
        #expect(words.before == "Garmin signed you out.")
        #expect(words.after.isEmpty)
    }

    @Test("a reply read from history has no button, so it keeps its link")
    func historyKeepsTheLink() {
        let message = ChatMessage(id: "m", role: .assistant, content: Sentence.linked, createdAt: .now)
        let cards = ReplyLayout.cards(for: message, streamed: nil)
        #expect(cards.isEmpty)
        #expect(ReplyLayout.prose(message.content, beside: cards) == Sentence.linked)
    }

    @Test("a streaming reply is laid out as the landed one, from its text or from its prose blocks")
    func streaming() {
        let block = ReplyBlock.reconnect(prompt(Sentence.linked))
        #expect(ReplyLayout.streamingProse(text: Sentence.linked, blocks: [block]).isEmpty)
        #expect(ReplyLayout.streamingProse(text: "", blocks: [.prose(text: Sentence.linked), block]).isEmpty)
        #expect(ReplyLayout.streamingCards(text: "", blocks: [.prose(text: Sentence.linked), block]) == [block])
        #expect(
            ReplyLayout.streamingCards(text: Sentence.bare, blocks: [block])
                == [.reconnect(prompt(Sentence.linked).withoutText)])
        // Before the block arrives there is no button, so the words show as they stream.
        #expect(ReplyLayout.streamingProse(text: Sentence.linked, blocks: []) == Sentence.linked)
    }
}

@MainActor
@Suite("A reply that is only a reconnect card lands")
struct ReconnectOnlyReplyTests {
    @Test("an empty reply with a reconnect block is a row that holds its card")
    func emptyReplyLands() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        let feed = harness.service.nextTurn()
        let sending = await harness.beginSending("/status")
        feed.yield(.done(try envelope(blocks: [["type": "prose", "text": ""], reconnectBlock])))
        await sending.value

        let answer = try #require(store.rows.last)
        #expect(answer.message.role == .assistant)
        #expect(
            ReplyLayout.cards(for: answer.message, streamed: store.replyBlocks[answer.id])
                == [.reconnect(prompt(Sentence.linked))])
    }

    @Test("an empty reply with nothing to draw is still no row")
    func blankReplyDoesNotLand() async throws {
        let harness = StoreHarness(page: try emptyPage())
        let store = harness.store
        await store.load()
        let feed = harness.service.nextTurn()
        let sending = await harness.beginSending("/status")
        feed.yield(.done(try envelope(blocks: [["type": "prose", "text": ""]])))
        await sending.value

        #expect(store.rows.map(\.message.role) == [.user])
    }

    private var reconnectBlock: [String: Any] {
        [
            "type": "reconnect", "provider": "sciotte_garmin", "display_name": "Garmin", "url": link,
            "text": Sentence.linked,
        ]
    }

    /// The captured envelope of a whole reply, with an empty prose and `blocks` in place of its own.
    private func envelope(blocks: [[String: Any]]) throws -> TurnEnvelope {
        var body = try #require(try JSONSerialization.jsonObject(with: Fixture.sendJSON.data()) as? [String: Any])
        var assistant = try #require(body["assistant"] as? [String: Any])
        var message = try #require(assistant["message"] as? [String: Any])
        message["content"] = ""
        assistant["message"] = message
        assistant["blocks"] = blocks
        body["assistant"] = assistant
        return try WireCoding.makeDecoder().decode(
            TurnEnvelope.self, from: JSONSerialization.data(withJSONObject: body))
    }
}
