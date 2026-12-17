// ABOUTME: The sheets a signed-in shell asks the root to present, and what each one shows.
// ABOUTME: One list for both shells: settings, Today, the check-in and the data sources a reconnect or a link opens.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import SwiftUI

/// What the shell asks the root to present over its screens (``RootSheets``, which orders it after
/// the legal notice and never over a sheet already open). Nonisolated, so the package's
/// `Sendable` sheet state can hold it.
nonisolated enum ShellSheet: Identifiable, Equatable, Sendable {
    /// Profile and settings, behind the avatar.
    case settings
    /// Today and the week, behind the strip and the plan button.
    case today
    /// The check-in, behind a notification or its action, a link or « Modifier » on its card.
    case checkIn
    /// The data sources, running the connect a reply's reconnect card or a connect link asks for.
    case reconnect(ConnectRequest)

    var id: String {
        switch self {
        case .settings: "settings"
        case .today: "today"
        case .checkIn: "checkIn"
        case .reconnect(let request): request.sheetID
        }
    }
}

/// A requested sheet's content.
struct ShellSheetContent: View {
    let sheet: ShellSheet
    let app: AppModel
    let user: UserInfo
    /// The person's own training, which Today and the check-in show; `nil` on a screen with no
    /// shell under it yet, which asks for neither.
    let stores: AthleteStores?
    /// The agent bound to the person's own thread, when it is known.
    let agentTitle: String?
    let close: () -> Void

    var body: some View {
        switch sheet {
        case .settings:
            ShellSettingsSheet(app: app, email: user.email, dismiss: close)
        case .reconnect(let request):
            ReconnectSheet(app: app, request: request, dismiss: close)
        case .today:
            if let stores {
                TodaySheet(today: stores.today, plan: stores.plan)
            }
        case .checkIn:
            if let stores {
                CheckInSheet(
                    store: stores.checkIn,
                    recipients: stores.recipients(viewerID: user.userID, agentTitle: agentTitle),
                    cards: stores.sources.cards.value ?? [], close: close)
            }
        }
    }
}
