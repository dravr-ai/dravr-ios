// ABOUTME: Tests the link that opens a provider's sign-in: the four providers it names, and every link it leaves alone.
// ABOUTME: A provider outside the account sign-ins (a card key, WHOOP) opens nothing, as a foreign link does.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import Foundation
import Testing

@Suite("ConnectLink")
struct ConnectLinkTests {
    @Test(
        "a connect link names the sign-in of its provider",
        arguments: [
            ("dravr://connect/garmin", AccountSignInTarget.garmin),
            ("dravr://connect/strava", .strava),
            ("dravr://connect/trainingpeaks", .trainingpeaks),
            ("dravr://connect/coros", .coros),
            ("dravr://connect/garmin/", .garmin),
            ("dravr://connect/garmin?from=web", .garmin),
            ("dravr://connect/garmin#signin", .garmin),
            ("Dravr://CONNECT/garmin", .garmin),
            ("DRAVR://connect/strava", .strava),
        ])
    func namesItsProvider(link: String, target: AccountSignInTarget) throws {
        let url = try #require(URL(string: link))
        #expect(ConnectLink.request(of: url) == .signIn(target))
    }

    @Test(
        "a connect link naming no sign-in the app runs says it is not offered",
        arguments: [
            "dravr://connect/whoop",
            "dravr://connect/polar",
            "dravr://connect/sciotte_garmin",
            "dravr://connect/Garmin",
            "dravr://connect/",
            "dravr://connect",
            "dravr://connect/garmin/extra",
            "dravr://connect/garmin%2Fextra",
            "dravr://connect/%2Fgarmin",
            "DRAVR://CONNECT/whoop",
        ])
    func notOffered(link: String) throws {
        let url = try #require(URL(string: link))
        #expect(ConnectLink.request(of: url) == .notOffered)
    }

    @Test(
        "a link that is not a connect link of the app's scheme is not the link's",
        arguments: [
            "dravr:///connect/garmin",
            "dravr://check-in",
            "dravr://check-in/garmin",
            "https://connect/garmin",
            "https://app.dravr.ai/connect/garmin",
            "other://connect/garmin",
        ])
    func opensNothingElse(link: String) throws {
        let url = try #require(URL(string: link))
        #expect(ConnectLink.request(of: url) == nil)
    }

    @Test("every sign-in the app runs has a link that names it")
    func everyTargetRoundTrips() throws {
        for target in AccountSignInTarget.allCases {
            let url = try #require(URL(string: "dravr://\(ConnectLink.host)/\(target.rawValue)"))
            #expect(ConnectLink.request(of: url) == .signIn(target))
        }
    }
}
