// ABOUTME: Presents the signed-in root's one sheet: the legal notice, or the shell's own sheet, as RootSheets orders them.
// ABOUTME: Each signed-in screen attaches it; the coach's roster read alone does not, and what is due waits for the shell.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import SwiftUI

extension View {
    /// Presents `sheets`' sheet over this view: the notice period's prompt itself, and a requested
    /// sheet through `requested`, which is handed the sheet and the action that closes it.
    func rootSheets<Requested: View>(
        _ sheets: Binding<RootSheets<ShellSheet>>, user: UserInfo, app: AppModel,
        @ViewBuilder requested: @escaping (ShellSheet, _ close: @escaping () -> Void) -> Requested
    ) -> some View {
        modifier(RootSheetsPresenter(sheets: sheets, user: user, app: app, requested: requested))
    }
}

/// The one `sheet` of the signed-in root. The state lives with the account's shell
/// (``AccountShell``), so it outlives the shell this screen shows: a closed notice stays closed
/// when the coach's shell replaces its loading screen.
struct RootSheetsPresenter<Requested: View>: ViewModifier {
    @Binding var sheets: RootSheets<ShellSheet>
    let user: UserInfo
    let app: AppModel
    let requested: (ShellSheet, _ close: @escaping () -> Void) -> Requested

    func body(content: Content) -> some View {
        let check = app.session.sessionChecks
        content
            // The notice is due at a session check, and goes once the user the session reads has
            // accepted it.
            .onChange(of: NoticeInput(user: user, check: check), initial: true) { _, input in
                sheets.update(for: input.user, check: input.check)
            }
            .sheet(
                item: Binding(
                    get: { sheets.presented },
                    set: { presented in
                        // Swiped away: the same as closing it.
                        if presented == nil, let shown = sheets.presented {
                            sheets.close(shown)
                        }
                    })
            ) { presented in
                switch presented {
                case .legalNotice(let required):
                    LegalNoticeSheet(required: required, acceptance: app.makeLegalAcceptance()) {
                        sheets.close(presented)
                    }
                case .requested(let sheet):
                    requested(sheet) { sheets.close(presented) }
                }
            }
    }
}

/// What decides whether the notice is due.
private struct NoticeInput: Equatable {
    let user: UserInfo
    let check: Int
}
