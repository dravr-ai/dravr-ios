// ABOUTME: Tests which links of a coach's thread open an athlete's room: the brief's own, on the app's own server.
// ABOUTME: Another host, another page or an id that is not one is left to the browser.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import Foundation
import Testing

/// The athlete the links name.
private let lea = "6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a105"

@Suite("Athlete room link")
struct AthleteRoomLinkTests {
    private func athlete(in link: String, server: String = "https://app.dravr.ai") throws -> String? {
        AthleteRoomLink.athleteUserID(
            in: try #require(URL(string: link)), server: try #require(URL(string: server)))
    }

    @Test(
        "the brief's link names its athlete",
        arguments: [
            "https://app.dravr.ai/#home/athlete/\(lea)", "https://app.dravr.ai#home/athlete/\(lea)",
            "HTTPS://App.Dravr.ai:443/#home/athlete/\(lea)",
        ])
    func brief(link: String) throws {
        #expect(try athlete(in: link) == lea)
    }

    @Test("a local server's link is read with its port")
    func localServer() throws {
        let link = "http://127.0.0.1:8081/#home/athlete/\(lea)"
        #expect(try athlete(in: link, server: "http://127.0.0.1:8081") == lea)
        #expect(try athlete(in: link, server: "http://127.0.0.1:9000") == nil)
    }

    @Test(
        "anything else is left to the browser",
        arguments: [
            "https://example.com/#home/athlete/\(lea)", "https://app.dravr.ai.example.com/#home/athlete/\(lea)",
            "http://app.dravr.ai/#home/athlete/\(lea)", "https://app.dravr.ai/login#home/athlete/\(lea)",
            "https://app.dravr.ai/#home/athlete/\(lea)/plan", "https://app.dravr.ai/#home/athlete/",
            "https://app.dravr.ai/#home/athlete/not-an-id", "https://app.dravr.ai/#home/team",
            "https://app.dravr.ai/home/athlete/\(lea)", "dravr://home/athlete/\(lea)",
        ])
    func others(link: String) throws {
        #expect(try athlete(in: link) == nil)
    }
}
