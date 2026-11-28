// ABOUTME: Reads captured send-route bodies into typed turn events, one byte at a time.
// ABOUTME: Covers the six frames, a slash command's single document, a lost connection and a body with no end.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import Foundation
import Testing

/// Reads every event of `bytes`, and the error the sequence ended on, if any.
private func read<Base: AsyncSequence>(_ bytes: Base) async -> ([TurnEvent], TurnStreamError?)
where Base.Element == UInt8 {
    var events: [TurnEvent] = []
    var iterator = TurnEvents(bytes).makeAsyncIterator()
    do {
        while let event = try await iterator.next() {
            events.append(event)
        }
        return (events, nil)
    } catch {
        return (events, error)
    }
}

/// The `delta` and `retract` frames exactly as `TurnEvent::frame` writes them
/// (`crates/pierre-services/src/chat_stream.rs`). The captured turns ran on a model that streams
/// no text, so these two frames come from the server's own serializer, not from a capture.
private func textFrames() -> String {
    """
    event: delta
    data: {"delta":"Rest "}

    event: delta
    data: {"delta":"on Sunday, Léa."}

    event: retract
    data: {}

    event: delta
    data: {"delta":""}

    : keepalive

    event: delta
    data: {"delta":"Sunday off."}


    """
}

@Suite("A turn's body reads as typed events")
struct TurnEventsTests {
    @Test("a streamed turn yields its progress, its block, then its envelope, and ends there")
    func streamedTurn() async throws {
        let (events, error) = await read(byteStream(try Fixture.sendStream.data()))

        #expect(error == nil)
        #expect(events.count == 6)
        let progress = events.prefix(4).compactMap { event -> TurnProgress? in
            if case .progress(let progress) = event { progress } else { nil }
        }
        #expect(progress.map(\.id) == ["prompt_assembly", "prompt_assembly", "dispatch", "dispatch"])
        #expect(progress.map(\.status) == ["started", "finished", "started", "finished"])
        #expect(progress.allSatisfy { $0.kind == .stage })
        guard case .block(.prose(let text)) = events[4] else {
            Issue.record("the fifth event is not the prose block")
            return
        }
        #expect(text.hasPrefix("Hello! I'm Dravr's Ultra-Trail Agent"))
        guard case .done(let turn) = events[5] else {
            Issue.record("the stream did not end on done")
            return
        }
        #expect(turn.assistant.message.id == "85ef69e3-db41-424b-8fd0-10db3aa87e85")
        #expect(turn.userMessage.channelType == "mobile")
        #expect(turn.telemetry.toolsCalled == ["get_activities"])
        #expect(events[5].isTerminal)
    }

    @Test("a turn into a group room streams the same way")
    func groupTurn() async throws {
        let (events, error) = await read(byteStream(try Fixture.groupSendStream.data()))

        #expect(error == nil)
        guard case .done(let turn) = events.last else {
            Issue.record("the stream did not end on done")
            return
        }
        #expect(turn.userMessage.id == "685975c6-1154-4467-b32a-403450b00539")
        #expect(turn.assistant.message.id == "b92e06c8-cbf7-48fa-8679-165865dc3ed0")
    }

    @Test("a turn no model answered ends on its failure, with the server's code and status")
    func failedTurn() async throws {
        let (events, error) = await read(byteStream(try Fixture.sendFailedStream.data()))

        #expect(error == nil)
        #expect(
            events == [
                .failed(
                    TurnFailure(
                        message: "The resource is temporarily unavailable", status: 503,
                        code: .resourceUnavailable))
            ])
        #expect(events.first?.isTerminal == true)
    }

    @Test("a slash command asked as a stream streams its blocks, then its envelope")
    func slashCommandStream() async throws {
        let (events, error) = await read(byteStream(try Fixture.slashStatusStream.data()))

        #expect(error == nil)
        #expect(events.count == 3)
        guard case .block(.actions(let actions)) = events[1], case .done(let turn) = events[2] else {
            Issue.record("the stream is not a prose block, a control block and done")
            return
        }
        #expect(actions.actions.map(\.value) == ["nx:0:about_me_more"])
        #expect(turn.assistant.blocks.count == 2)
    }

    @Test("a slash command answered with one document yields each of its blocks, then the envelope")
    func slashCommandDocument() async throws {
        let (events, error) = await read(byteStream(try Fixture.sendJSON.data()))

        #expect(error == nil)
        #expect(events.count == 3)
        guard case .block(.prose) = events[0], case .block(.actions) = events[1], case .done(let turn) = events[2]
        else {
            Issue.record("the document did not read as two blocks and done")
            return
        }
        #expect(turn.turnID == "a281e7bc-2503-429c-b299-22fb0aa73350")
    }

    @Test("text slices append, a retraction empties the bubble, and an empty slice or a comment is nothing")
    func deltasAndRetract() async throws {
        let body = textFrames() + (try Fixture.sendFailedStream.text())
        let (events, error) = await read(byteStream(Data(body.utf8)))

        #expect(error == nil)
        #expect(events.count == 5)
        let text: [TurnEvent] = [.delta("Rest "), .delta("on Sunday, Léa."), .retract, .delta("Sunday off.")]
        #expect(Array(events.prefix(4)) == text)
    }

    @Test("a body that ends with no terminal frame throws: only a read says whether the reply was written")
    func endedWithoutReply() async throws {
        let (events, error) = await read(byteStream(Data(textFrames().utf8)))

        #expect(events.count == 4)
        #expect(error == .endedWithoutReply)
    }

    @Test("a connection that breaks mid-turn throws, after the events that arrived")
    func connectionLost() async throws {
        let full = try Fixture.sendStream.text()
        let cut = try #require(full.range(of: "event: done"))
        let partial = Data(full[..<cut.lowerBound].utf8)
        let (events, error) = await read(brokenByteStream(partial, error: URLError(.networkConnectionLost)))

        #expect(events.count == 5)
        #expect(error == .connectionLost)
    }

    @Test("a read cancelled under the stream reports the cancellation, not a lost connection")
    func cancelled() async throws {
        let (_, error) = await read(brokenByteStream(Data(), error: CancellationError()))

        #expect(error == .cancelled)
    }

    @Test("a done frame that holds no envelope ends the turn without a reply")
    func unreadableDone() async throws {
        let body = "event: done\ndata: {\"turn_id\":\"t\"}\n\n"
        let (events, error) = await read(byteStream(Data(body.utf8)))

        #expect(events.isEmpty)
        #expect(error == .unreadableReply)
    }
}
