// ABOUTME: A JSON document as a value, with a decoder and a deterministic pretty-printer.
// ABOUTME: Generated files are compared byte for byte, so the writer sorts keys and never depends on Foundation's layout.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// A JSON value. Objects keep no order of their own: the writer sorts their keys.
enum JSONValue: Equatable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null
    case array([Self])
    case object([String: Self])
}

extension JSONValue: Decodable {
    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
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
}

extension JSONValue {
    private static let indentUnit = "  "

    /// Parses `data`, naming `path` in the error.
    static func parse(_ data: Data, path: String) throws(GeneratorError) -> JSONValue {
        do {
            return try JSONDecoder().decode(JSONValue.self, from: data)
        } catch {
            throw .malformedJSON(path: path, reason: String(describing: error))
        }
    }

    /// The document as text: two-space indentation, keys sorted by code point, one trailing newline.
    func rendered() -> String {
        var output = ""
        write(into: &output, depth: 0)
        output.append("\n")
        return output
    }

    private func write(into output: inout String, depth: Int) {
        let inner = String(repeating: Self.indentUnit, count: depth + 1)
        let outer = String(repeating: Self.indentUnit, count: depth)
        switch self {
        case .string(let value):
            output.append(Self.quoted(value))
        case .number(let value):
            // The generator writes whole numbers only; a fraction keeps Swift's shortest form.
            output.append(value == value.rounded() ? String(Int(value)) : String(value))
        case .bool(let value):
            output.append(value ? "true" : "false")
        case .null:
            output.append("null")
        case .array(let values):
            guard !values.isEmpty else {
                output.append("[]")
                return
            }
            output.append("[\n")
            for (index, value) in values.enumerated() {
                output.append(inner)
                value.write(into: &output, depth: depth + 1)
                output.append(index == values.count - 1 ? "\n" : ",\n")
            }
            output.append(outer + "]")
        case .object(let members):
            guard !members.isEmpty else {
                output.append("{}")
                return
            }
            let keys = members.keys.sorted { $0.unicodeScalars.lexicographicallyPrecedes($1.unicodeScalars) }
            output.append("{\n")
            for (index, key) in keys.enumerated() {
                output.append(inner + Self.quoted(key) + ": ")
                members[key]?.write(into: &output, depth: depth + 1)
                output.append(index == keys.count - 1 ? "\n" : ",\n")
            }
            output.append(outer + "}")
        }
    }

    /// A JSON string literal. Non-ASCII text is written as is, so a diff shows the words.
    private static func quoted(_ text: String) -> String {
        var result = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": result.append("\\\"")
            case "\\": result.append("\\\\")
            case "\n": result.append("\\n")
            case "\r": result.append("\\r")
            case "\t": result.append("\\t")
            default:
                if scalar.value < 0x20 {
                    let hex = String(scalar.value, radix: 16)
                    result.append("\\u" + String(repeating: "0", count: 4 - hex.count) + hex)
                } else {
                    result.unicodeScalars.append(scalar)
                }
            }
        }
        result.append("\"")
        return result
    }
}
