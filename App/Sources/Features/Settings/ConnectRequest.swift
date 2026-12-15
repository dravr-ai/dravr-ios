// ABOUTME: The connect a data-sources screen is opened for: a reply's reconnect card, or a connect link.
// ABOUTME: Its origin decides how the connect starts, and its token makes a link opened again a new request.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// The connect a data-sources screen is opened for: a reply's reconnect card, or a connect link.
nonisolated struct ConnectRequest: Equatable, Sendable {
    /// What the request asks the screen to start.
    enum Target: Equatable, Sendable {
        /// A reply's reconnect card: the named card's own step, as its button runs it.
        case reconnectCard(String)
        /// A connect link (`dravr://connect/<provider>`): the named card's terms when it owes them,
        /// then the account sign-in on the provider's own page, whatever the card's own step is.
        /// The link is offered because the server's sign-in was stopped, so its credentials and
        /// its authorization are not what the person came for.
        case link(String)
        /// A connect link that names no sign-in the app runs, which the screen says is not offered.
        case linkNotOffered
    }

    /// What the request asks the screen to start.
    let target: Target
    /// Names this request: the same link opened again is a new request, which starts again.
    let token = UUID()

    /// Creates the request for a reply's reconnect card.
    init(reconnecting cardKey: String) {
        target = .reconnectCard(cardKey)
    }

    /// Creates the request for a connect link; a `nil` card is a link that names no sign-in the
    /// app runs.
    init(link cardKey: String?) {
        target = cardKey.map(Target.link) ?? .linkNotOffered
    }

    /// The sheet's id: one per card for each kind of request, so a link never takes a reconnect
    /// card's sheet for its own, and a link opened again keeps its sheet and restarts in it.
    var sheetID: String {
        switch target {
        case .reconnectCard(let cardKey): "reconnect-" + cardKey
        case .link(let cardKey): "connect-link-" + cardKey
        case .linkNotOffered: "connect-link"
        }
    }
}
