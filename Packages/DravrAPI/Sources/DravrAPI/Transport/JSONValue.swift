// ABOUTME: A JSON value of unknown shape, for the free-form `details` object of an error body.
// ABOUTME: Decodes any JSON document and gives typed access to the members a caller branches on.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// Any JSON value.
///
/// The server's error `details` differ per route (a quota's counts, a refusal's `reason`), so
/// they are kept as they arrived and read by key.
public enum JSONValue: Equatable, Sendable {
    /// `null`.
    case null
    /// `true` or `false`.
    case bool(Bool)
    /// A number.
    case number(Double)
    /// A string.
    case string(String)
    /// An array.
    case array([Self])
    /// An object.
    case object([String: Self])

    /// The member named `key` when this value is an object that has it.
    public subscript(key: String) -> Self? {
        guard case .object(let members) = self else {
            return nil
        }
        return members[key]
    }

    /// The string, when this value is one.
    public var stringValue: String? {
        guard case .string(let value) = self else {
            return nil
        }
        return value
    }

    /// The number, when this value is one.
    public var numberValue: Double? {
        guard case .number(let value) = self else {
            return nil
        }
        return value
    }
}

extension JSONValue: Codable {
    /// Decodes whichever JSON value the decoder holds.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        // Each kind is tried in turn: a failed attempt means "not this kind", and the last
        // attempt throws when the value is none of them.
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    /// Encodes the value as the JSON it holds.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}
