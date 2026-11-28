// ABOUTME: One Server-Sent Event and the incremental parser that frames a byte stream into events.
// ABOUTME: Byte-at-a-time, so an event split across network chunks, even mid-character, decodes whole.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// One event of a `text/event-stream` body.
public struct ServerSentEvent: Equatable, Sendable {
    /// The name an event has when its frame carried no `event:` field.
    public static let defaultName = "message"

    /// The `event:` field.
    public let event: String
    /// The `data:` lines, joined with a newline.
    public let data: String
    /// The most recent `id:` field of the stream, if any.
    public let id: String?

    /// Creates an event.
    public init(event: String = Self.defaultName, data: String, id: String? = nil) {
        self.event = event
        self.data = data
        self.id = id
    }

    /// Decodes ``data`` as a JSON `type` with the wire's coding rules.
    ///
    /// - Throws: ``APIError/decoding(type:requestID:)`` when the payload is not a `type`.
    public func decode<Value: Decodable>(_ type: Value.Type) throws(APIError) -> Value {
        do {
            return try WireCoding.makeDecoder().decode(type, from: Data(data.utf8))
        } catch {
            throw .decoding(type: String(describing: type), requestID: nil)
        }
    }
}

/// Frames bytes into ``ServerSentEvent`` values, following the WHATWG event-stream rules.
///
/// - A line ends at `\n`, `\r\n` or `\r`.
/// - A blank line dispatches the event collected so far. An event with no `data:` line is not
///   dispatched, which is how a `:keepalive` comment and a lone `event:` line vanish.
/// - A line starting with `:` is a comment.
/// - `retry:` and unknown fields are ignored.
///
/// Feed it bytes in whatever pieces the network delivers:
///
/// ```swift
/// var parser = ServerSentEventParser()
/// for byte in chunk {
///     if let event = parser.consume(byte) { handle(event) }
/// }
/// ```
///
/// Bytes left over when the stream ends without a blank line are an unfinished event and are
/// dropped, as the specification requires.
public struct ServerSentEventParser: Sendable {
    private enum Byte {
        static let lineFeed: UInt8 = 0x0A
        static let carriageReturn: UInt8 = 0x0D
        static let colon: UInt8 = 0x3A
        static let space: UInt8 = 0x20
        static let null: UInt8 = 0x00
        static let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]
    }

    private enum Field {
        static let event = "event"
        static let data = "data"
        static let id = "id"
    }

    private var line: [UInt8] = []
    private var eventName: String?
    private var dataLines: [String] = []
    private var lastID: String?
    /// A `\r` ended the previous line, so a `\n` that follows belongs to the same line ending.
    private var afterCarriageReturn = false
    /// No line has been completed yet, so a byte order mark may still lead the stream.
    private var atStreamStart = true

    /// Creates a parser at the start of a stream.
    public init() {}

    /// Takes the next byte of the stream and returns the event it completed, if any.
    public mutating func consume(_ byte: UInt8) -> ServerSentEvent? {
        if afterCarriageReturn {
            afterCarriageReturn = false
            if byte == Byte.lineFeed {
                return nil
            }
        }
        switch byte {
        case Byte.lineFeed:
            return endLine()
        case Byte.carriageReturn:
            afterCarriageReturn = true
            return endLine()
        default:
            line.append(byte)
            return nil
        }
    }

    /// Takes the next bytes of the stream and returns the events they completed, in order.
    public mutating func consume(_ bytes: some Sequence<UInt8>) -> [ServerSentEvent] {
        var events: [ServerSentEvent] = []
        for byte in bytes {
            if let event = consume(byte) {
                events.append(event)
            }
        }
        return events
    }

    private mutating func endLine() -> ServerSentEvent? {
        var bytes = line
        line.removeAll(keepingCapacity: true)
        if atStreamStart {
            atStreamStart = false
            if bytes.starts(with: Byte.byteOrderMark) {
                bytes.removeFirst(Byte.byteOrderMark.count)
            }
        }
        guard !bytes.isEmpty else {
            return dispatch()
        }
        guard bytes.first != Byte.colon else {
            return nil
        }
        store(field: bytes)
        return nil
    }

    /// Reads one `name: value` line into the event being collected.
    private mutating func store(field bytes: [UInt8]) {
        let colon = bytes.firstIndex(of: Byte.colon) ?? bytes.endIndex
        let name = bytes[..<colon]
        var value = bytes[colon...].dropFirst()
        if value.first == Byte.space {
            value = value.dropFirst()
        }
        // Decoding per line, never per chunk, is what keeps a character whose bytes arrive in
        // two chunks intact. A line that is not UTF-8 is not a field and is ignored.
        guard let field = String(bytes: name, encoding: .utf8), let text = String(bytes: value, encoding: .utf8)
        else {
            return
        }
        switch field {
        case Field.event:
            eventName = text
        case Field.data:
            dataLines.append(text)
        case Field.id where !value.contains(Byte.null):
            lastID = text
        default:
            break
        }
    }

    private mutating func dispatch() -> ServerSentEvent? {
        defer {
            eventName = nil
            dataLines.removeAll(keepingCapacity: true)
        }
        guard !dataLines.isEmpty else {
            return nil
        }
        return ServerSentEvent(
            event: eventName ?? ServerSentEvent.defaultName,
            data: dataLines.joined(separator: "\n"),
            id: lastID
        )
    }
}
