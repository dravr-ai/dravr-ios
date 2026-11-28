// ABOUTME: The JSON coding rules of the Dravr wire: keys as written, timestamps as RFC 3339.
// ABOUTME: One decoder and one encoder factory, so every model reads and writes the same way.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// How JSON is read from and written to the server.
///
/// Keys are never converted: each model spells its wire names in `CodingKeys`, so a renamed
/// property cannot silently change what is sent. Timestamps are RFC 3339 strings, which the
/// server writes with or without fractional seconds and with a numeric offset or `Z`.
public enum WireCoding {
    /// Returns a decoder for server responses.
    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = timestamp(text) else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "not an RFC 3339 timestamp")
            }
            return date
        }
        return decoder
    }

    /// Returns an encoder for request bodies and for what the client stores.
    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(fractionalStyle))
        }
        return encoder
    }

    /// Parses an RFC 3339 timestamp, with or without fractional seconds.
    public static func timestamp(_ text: String) -> Date? {
        if let date = try? Date(text, strategy: fractionalStyle) {
            return date
        }
        // A timestamp with no fractional part is a different grammar to the parser; a value that
        // matches neither is not a timestamp, which is what `nil` reports.
        return try? Date(text, strategy: wholeSecondStyle)
    }

    private static let fractionalStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let wholeSecondStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: false)
}
