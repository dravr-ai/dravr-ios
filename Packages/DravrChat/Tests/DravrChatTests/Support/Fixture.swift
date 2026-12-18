// ABOUTME: Reads the wire captures bundled with the tests: JSON bodies and raw event-stream bodies of a live server.
// ABOUTME: Every model, stream and store test starts from what the server actually sent, never from a hand-written body.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation

/// A capture under `Fixtures/`, recorded from a live local Dravr server with seeded demo data and
/// its tokens replaced by `<redacted>`.
enum Fixture: String {
    /// `GET /api/chat/conversations`: one group room.
    case roomsList = "rooms-list.json"
    /// `GET /api/chat/conversations` as a coach: a room, a subject thread and the personal thread.
    case coachRoomsList = "coach.rooms-list-after.json"
    /// `GET /api/chat/conversations` as a coached athlete: their room and their personal thread.
    case athleteRoomsList = "athlete.rooms-list-after.json"
    /// `GET /api/chat/conversations` after a first chat forged the personal thread: that thread,
    /// then the one room.
    case roomsListAfterSend = "rooms-list-after-send.json"
    /// `GET /api/chat/personal` for an account with no personal thread.
    case personalNone = "personal.json"
    /// `GET /api/chat/personal` once the account has one.
    case personal = "personal-after-send.json"
    /// `POST /api/chat/personal/topics` for an account with no thread: the thread forged for the
    /// topic, and no divider, since a fresh thread already starts clean.
    case personalTopicOpened = "personal-topic-opened.json"
    /// `POST /api/chat/athletes/{id}/thread`: the coach's own thread about one athlete.
    case coachAthleteThread = "coach.athlete-thread.json"
    /// `GET /api/chat/conversations/{id}`.
    case conversation = "conversation.json"
    /// `POST /api/chat/groups/{id}/room` answered 200: the row the caller already held.
    case groupRoomHeld = "group-room.json"
    /// `POST /api/chat/groups/{id}/room` answered 201: the row opened now.
    case groupRoomOpened = "athlete.group-room.json"
    /// `GET …/messages` of a conversation with no rows.
    case messagesEmpty = "conversation-messages.json"
    /// `GET …/messages` of the personal thread after a failed turn, a reply, a divider and commands.
    case messagesAfterSend = "conversation-messages-after-send.json"
    /// `GET …/messages` of the coach's room conversation after one turn.
    case coachRoomMessages = "coach.group-messages-after-send.json"
    /// `GET /api/chat/groups/{id}/transcript` after the coach's turn.
    case coachTranscript = "coach.group-transcript-after-send.json"
    /// `GET /api/chat/groups/{id}/transcript` of a room with no entry yet.
    case emptyTranscript = "group-transcript.json"
    /// The send route asked for JSON: one turn envelope.
    case sendJSON = "send-json.json"
    /// The send route's event stream: four progress frames, a block, then `done`.
    case sendStream = "send-sse.txt"
    /// The send route's event stream when no model answered: a lone `failed` frame.
    case sendFailedStream = "send-sse-failed-503.txt"
    /// `/status` asked with `Accept: text/event-stream`: two blocks, then `done`.
    case slashStatusStream = "send-slash-status.txt"
    /// The coach's send into a group room: progress, a block, then `done`.
    case groupSendStream = "coach.group-send-sse.txt"
    /// A conversation the caller is not in.
    case notFound = "error-404-conversation.json"
    /// `GET /api/auth/session`: the signed-in user.
    case session = "session.json"
    /// A line chart of two series on a time axis, as photograveur v0.9.3 (the engine the platform
    /// pins) resolves it: one `RenderBlock`.
    case loadTrend = "photograveur.load-trend.json"
    /// A bar chart on a category axis, as photograveur v0.9.3 resolves it.
    case weeklyVolume = "photograveur.weekly-volume.json"
    /// An area chart with a gap, as photograveur v0.9.3 resolves it.
    case gapAndRecovery = "photograveur.gap-and-recovery.json"
    /// A line chart of the four pillar accents, as photograveur v0.9.3 resolves it.
    case fourSeries = "photograveur.four-series.json"
    /// A bar chart whose category labels are long, as photograveur v0.9.3 resolves it.
    case longLabels = "photograveur.long-labels.json"
    /// A table of three sessions with a missing cell, as photograveur v0.9.3 resolves it.
    case sessionTable = "photograveur.session-table.json"
    /// A run around Mont-Royal with its altitude, its distances and two climbs (one graded, one
    /// below the threshold), in the shape photograveur v0.9.3 resolves: one `RenderBlock`. The track
    /// follows OpenStreetMap paths (© OpenStreetMap contributors, ODbL) with Open-Meteo terrain
    /// elevation; its bounds and climbs are worked out from that track the way the engine reads them.
    case routeLoop = "photograveur.route-loop.json"
    /// A route the coach proposes, an out-and-back with distances and no altitude and no climbs, as
    /// photograveur v0.9.3 resolves it.
    case routeProposed = "photograveur.route-proposed.json"
    /// A live `workout_plan` block: the plan card of a build week, with the shapes of
    /// `plan_card_block_test.rs` of the platform (a threshold session with steps and a catalogue
    /// template, a rest entry, an outside-evidence mark, withheld fuelling).
    case planCardBlock = "plan-card.workout-plan-block.json"
    /// A history row whose `scene_blocks` holds a chart, a table and the plan card, and whose text
    /// holds the `⟦viz:N⟧` markers that point at the first two.
    case sceneMessage = "scene-blocks.message.json"
    /// A send route's event stream of a reply with a scene block and a `workout_plan` block, closed
    /// by the `done` frame of the `/status` capture.
    case sceneStream = "scene-blocks.stream.txt"
    /// `GET /api/chat/starters` for an athlete with an empty profile: no capture holds it, so it is
    /// written as the platform's own test reads it (`welcome_postback_test.rs`, the empty thread
    /// offers `about_me_more`, `connect` and `fuel`, each posting back its slot), in the shape of
    /// `StartersResponse` (`crates/pierre-server/src/routes/chat/dto.rs`) and with the English
    /// catalogue's labels of those use cases.
    case starters = "starters.json"

    /// Why a capture could not be read.
    struct Missing: Error {
        let name: String
    }

    /// The capture's bytes.
    func data() throws -> Data {
        guard let url = Bundle.module.url(forResource: "Fixtures/\(rawValue)", withExtension: nil) else {
            throw Missing(name: rawValue)
        }
        return try Data(contentsOf: url)
    }

    /// The capture as text.
    func text() throws -> String {
        guard let text = String(bytes: try data(), encoding: .utf8) else {
            throw Missing(name: rawValue)
        }
        return text
    }

    /// The capture decoded with the wire's coding rules.
    func decode<Value: Decodable>(_ type: Value.Type) throws -> Value {
        try WireCoding.makeDecoder().decode(type, from: data())
    }
}

/// The instant a wire timestamp names.
struct BadTimestamp: Error {
    let text: String
}

/// Parses a wire timestamp, failing the test when it is not one.
func instant(_ text: String) throws -> Date {
    guard let date = WireCoding.timestamp(text) else {
        throw BadTimestamp(text: text)
    }
    return date
}

/// The bytes of `data` as an asynchronous sequence, one byte per element, so every frame and
/// every multi-byte character arrives split across reads.
func byteStream(_ data: Data) -> AsyncStream<UInt8> {
    AsyncStream { continuation in
        for byte in data {
            continuation.yield(byte)
        }
        continuation.finish()
    }
}

/// The bytes of `data`, then a read that fails with `error`, as a broken connection does.
func brokenByteStream(_ data: Data, error: any Error) -> AsyncThrowingStream<UInt8, any Error> {
    AsyncThrowingStream { continuation in
        for byte in data {
            continuation.yield(byte)
        }
        continuation.finish(throwing: error)
    }
}
