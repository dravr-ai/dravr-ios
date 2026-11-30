// ABOUTME: Reads the response bodies recorded from a live Pierre server that the scripted routers serve.
// ABOUTME: Package fixtures and the captures under UITests/Recorded are resources of the UI test bundle.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// The recorded bodies, by file name without its extension.
///
/// Each file is a body a live server answered: a package's fixture, or one of the captures under
/// `UITests/Recorded` (README, "UI tests and the scripted server", lists them). A router may
/// change names, ids and dates in a copy, as the scripted account chooses them, never a field's shape.
enum Recorded {
    /// The test bundle, which carries the recordings as resources.
    private final class BundleToken {}

    /// The body recorded as `name.json`, or an empty object when the bundle does not carry it,
    /// which the route reading it then fails on visibly.
    static func data(_ name: String, extension fileExtension: String = "json") -> Data {
        guard let url = Bundle(for: BundleToken.self).url(forResource: name, withExtension: fileExtension),
            let data = try? Data(contentsOf: url)
        else {
            return Data("{}".utf8)
        }
        return data
    }

    /// The body recorded as `name.json`, as a JSON object a router can copy and change.
    static func object(_ name: String) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: data(name))) as? [String: Any] ?? [:]
    }

    /// `object` as a JSON document.
    static func encode(_ object: Any) -> Data {
        (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
    }
}
