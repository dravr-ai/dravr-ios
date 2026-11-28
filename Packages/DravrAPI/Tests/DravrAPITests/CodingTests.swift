// ABOUTME: Tests for the wire's JSON rules: RFC 3339 timestamps in every form the server writes, free-form details.
// ABOUTME: Proves a timestamp survives a round trip through what the client stores.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@Suite("Wire coding")
struct WireCodingTests {
    private struct Stamped: Codable, Equatable {
        let stamp: Date
    }

    /// 2026-11-27T17:15:02Z.
    private let reference = Date(timeIntervalSince1970: 1_795_799_702)

    @Test(
        "parses the timestamp forms the server writes",
        arguments: [
            "2026-11-27T17:15:02Z",
            "2026-11-27T17:15:02+00:00",
            "2026-11-27T12:15:02-05:00",
            "2026-11-27T17:15:02.000Z",
            "2026-11-27T17:15:02.000000000+00:00",
        ])
    func parses(text: String) throws {
        let date = try #require(WireCoding.timestamp(text))
        #expect(date == reference)
    }

    @Test("keeps fractional seconds")
    func fractional() throws {
        let date = try #require(WireCoding.timestamp("2026-11-27T17:15:02.250+00:00"))
        #expect(abs(date.timeIntervalSince(reference) - 0.25) < 0.001)
    }

    @Test("rejects text that is not a timestamp", arguments: ["", "yesterday", "2026-11-27", "1795799702"])
    func rejects(text: String) {
        #expect(WireCoding.timestamp(text) == nil)
    }

    @Test("a decoded timestamp that is not RFC 3339 fails the decode")
    func decodeFailure() {
        #expect(throws: DecodingError.self) {
            try WireCoding.makeDecoder().decode(Stamped.self, from: Data(#"{"stamp":"soon"}"#.utf8))
        }
    }

    @Test("a timestamp survives encoding and decoding")
    func roundTrip() throws {
        let original = Stamped(stamp: reference.addingTimeInterval(0.5))
        let data = try WireCoding.makeEncoder().encode(original)
        let decoded = try WireCoding.makeDecoder().decode(Stamped.self, from: data)
        #expect(abs(decoded.stamp.timeIntervalSince(original.stamp)) < 0.001)
    }
}

@Suite("JSONValue")
struct JSONValueTests {
    @Test("decodes every JSON kind and reads members by key")
    func decodes() throws {
        let json = #"{"reason":"group_full","count":3,"ok":true,"none":null,"list":[1,"a"],"nested":{"k":"v"}}"#
        let value = try WireCoding.makeDecoder().decode(JSONValue.self, from: Data(json.utf8))
        #expect(value["reason"]?.stringValue == "group_full")
        #expect(value["count"]?.numberValue == 3)
        #expect(value["ok"] == .bool(true))
        #expect(value["none"] == .null)
        #expect(value["list"] == .array([.number(1), .string("a")]))
        #expect(value["nested"]?["k"]?.stringValue == "v")
        #expect(value["missing"] == nil)
    }

    @Test("typed accessors answer nil for another kind")
    func accessors() {
        #expect(JSONValue.number(1).stringValue == nil)
        #expect(JSONValue.string("a").numberValue == nil)
        #expect(JSONValue.string("a")["k"] == nil)
    }

    @Test("round-trips through the encoder")
    func roundTrip() throws {
        let value = JSONValue.object(["a": .array([.null, .bool(false), .number(1.5), .string("s")])])
        let data = try WireCoding.makeEncoder().encode(value)
        #expect(try WireCoding.makeDecoder().decode(JSONValue.self, from: data) == value)
    }
}
