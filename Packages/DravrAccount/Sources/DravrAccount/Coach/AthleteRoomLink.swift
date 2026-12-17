// ABOUTME: Reads the link the coach's morning brief ends with, one per athlete to handle: the web's page about that athlete.
// ABOUTME: Only a link to the app's own server counts, so a page of anyone else's never opens an athlete's room.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The brief's « Ouvrir dans À traiter » link: `{server}/#home/athlete/<user id>`.
///
/// The server writes it for the web (`appendix`, `morning_brief.rs` in dravr-platform). The app
/// opens the athlete's room instead of a browser, so it depends on this shape, which the server's
/// own test of the brief holds (`routine_brief_test.rs`); no route writes a brief on demand, so the
/// live contract has none to compare. Any other page of the web, the athlete's plan included (`#home/athlete/<id>/plan`),
/// is not the room and is left to the browser.
///
/// ```swift
/// AthleteRoomLink.athleteUserID(in: url, server: configuration.baseURL)  // the athlete, or nil
/// ```
public enum AthleteRoomLink {
    /// The route of the web's page about one athlete, before their id.
    private static let route = ["home", "athlete"]

    /// The athlete `url` names, or `nil` when it is not such a link of `server`.
    public static func athleteUserID(in url: URL, server: URL) -> String? {
        guard origin(of: url) == origin(of: server), ["", "/"].contains(url.path(percentEncoded: true)),
            let fragment = url.fragment(percentEncoded: true)
        else {
            return nil
        }
        let parts = fragment.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == route.count + 1, parts.dropLast().elementsEqual(route), let athlete = parts.last,
            UUID(uuidString: athlete) != nil
        else {
            return nil
        }
        return athlete
    }

    /// What two addresses of one server share: the scheme, the host and the port, the scheme's own
    /// port when none is written.
    private static func origin(of url: URL) -> Origin? {
        guard let scheme = url.scheme?.lowercased(), let host = url.host()?.lowercased() else {
            return nil
        }
        return Origin(scheme: scheme, host: host, port: url.port ?? defaultPorts[scheme])
    }

    private static let defaultPorts = ["https": 443, "http": 80]

    private struct Origin: Equatable {
        let scheme: String
        let host: String
        let port: Int?
    }
}
