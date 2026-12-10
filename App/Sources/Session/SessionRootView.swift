// ABOUTME: Shows the screen the session's state opens: the wordmark, sign-in, the waiting, suspended or accept screen, or the shell.
// ABOUTME: Restores the session at launch and checks it again whenever the app returns to the foreground.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import AuthenticationServices
import DravrAPI
import DravrAccount
import DravrDesign
import SwiftUI

/// The session's screens. `AccountGate` picks one from the state alone, so a session that ends
/// deep in a feature (a refused refresh, a suspension) lands here on the right screen.
struct SessionRootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession

    var body: some View {
        screen
            .task { await app.session.run() }
            .onOpenURL { app.open($0) }
            .onChange(of: scenePhase) { _, phase in
                // The launch's own restore runs from the task above; a return to the foreground
                // reads the session again, which also brings back a Keychain the launch could
                // not read before the device's first unlock.
                guard phase == .active else {
                    return
                }
                Task { await app.session.refresh() }
                // The server's device row follows the token and the alert permission the person
                // may have changed in Settings while the app was away.
                if case .active = AccountGate(app.session.state), !app.session.isSigningOut {
                    app.registerForPush()
                }
            }
    }

    @ViewBuilder private var screen: some View {
        if app.session.isSigningOut {
            // The device's delete runs first and waits on the network: nothing to tap meanwhile.
            WordmarkView()
        } else {
            gated
        }
    }

    @ViewBuilder private var gated: some View {
        switch AccountGate(app.session.state) {
        case .restoring:
            WordmarkView()
        case .signIn(let reason):
            SignInView(
                reason: reason,
                failure: app.session.signInError.map(SignInFailure.init),
                isSigningIn: app.session.isSigningIn
            ) {
                Task {
                    await app.session.signIn(presenting: SystemWebAuthentication(webAuthenticationSession))
                }
            }
        case .pending:
            PendingScreen(check: app.makeStandingCheck()) {
                Task { await app.session.signOut() }
            }
        case .suspended:
            SuspendedView {
                Task { await app.session.signOut() }
            }
        case .legal(let user, let required):
            LegalGateScreen(user: user, required: required, acceptance: app.makeLegalAcceptance()) {
                Task { await app.session.signOut() }
            }
        case .active(let user):
            // A new identity is a new shell: the stores of the account that left go with it.
            AccountShell(app: app, user: user)
                .id(user.userID)
                .legalNotice(for: user, app: app)
                // Each identity registers this install's device for itself, on every launch.
                .task(id: user.userID) { app.registerForPush() }
        }
    }
}
