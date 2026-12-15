// ABOUTME: The link that opens a provider's sign-in: `dravr://connect/<provider>`, which a web page offers when it cannot.
// ABOUTME: Names only the account sign-ins the app runs; any other opens the data sources saying it is not offered.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
public import Foundation

/// The link that opens a provider's sign-in in the app: `dravr://connect/garmin`, `…/strava`,
/// `…/trainingpeaks` or `…/coros`, the platform's lowercase key. A web page offers it when the
/// server's own sign-in was stopped (Garmin's robot check); the app then opens the data sources on
/// the card's terms when it owes them, and the sign-in on the provider's own page
/// (``AccountSignInStart/providerPage``).
///
/// The scheme and the host are read in any case, as the system may hand them over; the provider is
/// the one path segment, exactly as the platform spells it. A query or a fragment is ignored.
///
/// The provider is read strictly as an ``AccountSignInTarget``, not through
/// ``ConnectPlan/card(forSlug:in:)``, which takes any other slug as a card key. A connect link that
/// names anything else (`whoop`, a card key, an unknown key, no key) is still the app's: it opens
/// the data sources saying the data source is not offered, never nothing.
///
/// ```swift
/// if let url = URL(string: "dravr://connect/garmin") {
///     ConnectLink.request(of: url)  // .signIn(.garmin)
/// }
/// ```
public enum ConnectLink {
    /// What a connect link asks for.
    public enum Request: Equatable, Sendable {
        /// The account sign-in of a provider the app runs one for.
        case signIn(AccountSignInTarget)
        /// A provider the app runs no account sign-in for, or none named: the data sources say so.
        case notOffered
    }

    /// The host that names a provider's sign-in.
    public static let host = "connect"

    /// What `url` asks for, or `nil` when it is not a connect link of the app's scheme.
    public static func request(of url: URL) -> Request? {
        guard url.scheme?.lowercased() == FirstPartyClient.callbackScheme, url.host()?.lowercased() == host else {
            return nil
        }
        // The encoded path, so an escaped slash stays inside its segment and names no provider.
        let segments = url.path(percentEncoded: true).split(separator: "/")
        guard segments.count == 1, let provider = segments.first,
            let target = AccountSignInTarget(rawValue: String(provider))
        else {
            return .notOffered
        }
        return .signIn(target)
    }
}
