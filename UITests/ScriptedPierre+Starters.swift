// ABOUTME: The starters the scripted server offers an empty thread, and the words a tapped one stands for.
// ABOUTME: GET /api/chat/starters in the server's shape; a starter's postback is stored as its words, as the server does.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

extension ScriptedPierre {
    /// The starters an empty thread is offered, in slot order: what the platform's own test reads
    /// for an athlete with an empty profile (`welcome_postback_test.rs`), worded as the English
    /// catalogue labels those use cases.
    static let starters: [(id: String, label: String)] = [
        ("about_me_more", "Finish my profile"), ("connect", "Connect my watch"), ("fuel", "Fuel a long ride"),
    ]

    /// What a tap on the starter in `slot` sends: `uc:<slot>:<id>`.
    static func postback(ofStarterAt slot: Int) -> String {
        "uc:\(slot):\(starters[slot].id)"
    }

    /// `GET /api/chat/starters`, in the shape of the server's `StartersResponse`
    /// (`crates/pierre-server/src/routes/chat/dto.rs`); `nil` for any other request.
    static func starters(_ request: ServedRequest) -> ServedResponse? {
        guard request.method == "GET", request.path == "/api/chat/starters" else {
            return nil
        }
        let answer: [String: Any?] = [
            "starters": starters.indices.map { slot -> [String: Any?] in
                ["id": starters[slot].id, "label": starters[slot].label, "postback": postback(ofStarterAt: slot)]
            }
        ]
        return .json(200, Data(encode(answer).utf8))
    }

    /// The question a sent message stores: a starter's postback is resolved before the turn, as the
    /// server resolves it, and the thread then shows the starter's words; anything else as sent.
    static func question(_ content: String) -> String {
        starters.indices.first { postback(ofStarterAt: $0) == content }.map { starters[$0].label } ?? content
    }
}
