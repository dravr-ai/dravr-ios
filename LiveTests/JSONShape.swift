// ABOUTME: Compares two JSON documents by shape: the key set of every object and the kind of every value, recursively.
// ABOUTME: The wire contract check reads a scripted body against the live one with it and reports each difference by path.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// What one value is on the wire.
enum JSONKind: String, Equatable {
    case null
    case bool
    case number
    case string
    case array
    case object

    /// The kind of a value `JSONSerialization` produced.
    init(_ value: Any) {
        switch value {
        case is NSNull: self = .null
        case let number as NSNumber:
            self = CFGetTypeID(number) == CFBooleanGetTypeID() ? .bool : .number
        case is String: self = .string
        case is [Any]: self = .array
        case is [String: Any]: self = .object
        default: self = .null
        }
    }
}

/// What comparing a scripted document with a live one found.
struct ShapeReport: Equatable {
    /// Differences that fail the contract, one line per difference, by path.
    var drift: [String] = []
    /// What one side carries and the other does not, where that is the body's content and not its
    /// shape: a key the script sends that this live body lacks (the server leaves an empty optional
    /// field out, `skip_serializing_if`, so one body cannot prove a key is never sent), and a
    /// variant of a tagged list one side holds alone. Reported, never failed on.
    var unverified: [String] = []

    /// Adds what `other` found to this report.
    mutating func append(_ other: Self) {
        drift += other.drift
        unverified += other.unverified
    }
}

/// Compares a scripted document with a live one by shape.
///
/// Rules, and why each is what it is:
///
/// - **A key the server sends and the script omits is drift**: a field the app is never tested
///   on. A key the script sends and this live body lacks is reported as unverified (see
///   ``ShapeReport/unverified``). A key one side holds as `null` and the other omits is the same
///   absence, and passes.
/// - **Kinds are compared where both sides hold a value.** `null` on either side proves nothing
///   about the other's kind (a nullable field holds a value on some rows only), so it is passed.
/// - **An array is read as the union of its elements.** Rows of one list differ by the data they
///   carry (a rest day has no duration; a session has steps); the union of their keys is the
///   list's shape. An empty array on either side proves nothing about its elements. A tagged list,
///   whose elements all name their variant (`type`, `kind`), is compared variant by variant.
enum JSONShape {
    /// Everything comparing `scripted` with `live` found, by path.
    static func compare(scripted: Any, live: Any, at path: String = "$") -> ShapeReport {
        let scriptedKind = JSONKind(scripted)
        let liveKind = JSONKind(live)
        if scriptedKind == .null || liveKind == .null {
            return ShapeReport()
        }
        guard scriptedKind == liveKind else {
            return ShapeReport(
                drift: ["\(path): the script sends \(scriptedKind.rawValue), the server sends \(liveKind.rawValue)"])
        }
        switch (scripted, live) {
        case (let scriptedObject as [String: Any], let liveObject as [String: Any]):
            return compareObjects(scriptedObject, liveObject, at: path)
        case (let scriptedArray as [Any], let liveArray as [Any]):
            if let scriptedVariants = variants(scriptedArray), let liveVariants = variants(liveArray) {
                return compareVariants(scriptedVariants, liveVariants, at: path)
            }
            guard let scriptedElement = union(scriptedArray), let liveElement = union(liveArray) else {
                return ShapeReport()
            }
            return compare(scripted: scriptedElement, live: liveElement, at: path + "[]")
        default:
            return ShapeReport()
        }
    }

    /// The keys that name which variant of a tagged list an element is: a reply block's `type`, a
    /// progress frame's `kind`.
    private static let discriminators = ["type", "kind"]

    /// The elements of `array` by the variant they name, when every element is an object that
    /// names one with the same discriminator; `nil` for any other array.
    private static func variants(_ array: [Any]) -> [String: [Any]]? {
        let objects = array.compactMap { $0 as? [String: Any] }
        guard !objects.isEmpty, objects.count == array.count else {
            return nil
        }
        for key in discriminators where objects.allSatisfy({ $0[key] is String }) {
            return Dictionary(grouping: objects, by: { $0[key] as? String ?? "" })
        }
        return nil
    }

    /// A tagged list compared variant by variant. Which variants a body holds is its content (a
    /// reply with a plan holds a plan block, one without does not), so a variant one side lacks is
    /// unverified, never drift; each variant both hold is compared as a list of its own.
    private static func compareVariants(_ scripted: [String: [Any]], _ live: [String: [Any]], at path: String)
        -> ShapeReport
    {
        var report = ShapeReport(
            unverified: Set(scripted.keys).symmetricDifference(live.keys).sorted().map { "\(path)[\($0)]" })
        for variant in Set(scripted.keys).intersection(live.keys).sorted() {
            if let scriptedElement = scripted[variant].flatMap(union), let liveElement = live[variant].flatMap(union) {
                report.append(compare(scripted: scriptedElement, live: liveElement, at: "\(path)[\(variant)]"))
            }
        }
        return report
    }

    private static func compareObjects(_ scripted: [String: Any], _ live: [String: Any], at path: String)
        -> ShapeReport
    {
        let scriptedKeys = Set(scripted.keys)
        let liveKeys = Set(live.keys)
        var report = ShapeReport(
            drift: liveKeys.subtracting(scriptedKeys).sorted().filter { !(live[$0] is NSNull) }.map {
                "\(path).\($0): the server sends a key the script omits"
            },
            unverified: scriptedKeys.subtracting(liveKeys).sorted().filter { !(scripted[$0] is NSNull) }.map {
                "\(path).\($0)"
            })
        for key in scriptedKeys.intersection(liveKeys).sorted() {
            if let scriptedValue = scripted[key], let liveValue = live[key] {
                report.append(compare(scripted: scriptedValue, live: liveValue, at: "\(path).\(key)"))
            }
        }
        return report
    }

    /// One element standing for every element of `array`: for objects, every key any of them
    /// carries, with the first value that is not `null`; otherwise the first element that is not
    /// `null`. `nil` for an empty array.
    static func union(_ array: [Any]) -> Any? {
        let objects = array.compactMap { $0 as? [String: Any] }
        guard objects.count == array.count, !objects.isEmpty else {
            return array.first { JSONKind($0) != .null } ?? array.first
        }
        var merged: [String: Any] = [:]
        for object in objects {
            for (key, value) in object {
                if let existing = merged[key], JSONKind(existing) != .null {
                    if let existingArray = existing as? [Any], let newArray = value as? [Any] {
                        merged[key] = existingArray + newArray
                    } else if let existingObject = existing as? [String: Any], let newObject = value as? [String: Any] {
                        merged[key] = union([existingObject, newObject])
                    }
                    continue
                }
                merged[key] = value
            }
        }
        return merged
    }
}
