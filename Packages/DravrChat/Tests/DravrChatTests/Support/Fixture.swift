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
