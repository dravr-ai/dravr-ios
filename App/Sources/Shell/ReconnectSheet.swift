// ABOUTME: The data sources over a thread, opened by a reply's reconnect card or a connect link on that connect.
// ABOUTME: The same screen and order as Settings, so a reconnect from chat runs the connect Settings would run.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrDesign
import SwiftUI

/// The data sources in a sheet of their own, starting the connect `request` asks for.
struct ReconnectSheet: View {
    let app: AppModel
    /// The connect that starts once the cards are read, and again for a new request.
    let request: ConnectRequest
    /// Closes the sheet.
    let dismiss: () -> Void

    var body: some View {
        NavigationStack {
            DataSourcesScreen(app: app, connecting: request)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
        }
        .tint(BorealTokens.Colors.primary)
    }
}
