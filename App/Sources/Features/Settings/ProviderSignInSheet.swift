// ABOUTME: A provider's own sign-in page in the app's web view; once it lands signed in, its session goes to the server.
// ABOUTME: The web view keeps no data on the device, and the session's cookies are sent once and never logged or stored.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI
import WebKit

/// How a provider sign-in ended, for the screen that opened it.
enum ProviderSignInResult {
    /// The server stored the session and the cards were read again.
    case connected
    /// The person closed the sheet.
    case closed
}

/// The provider sign-in sheet.
struct ProviderSignInSheet: View {
    let model: DataSourcesModel
    let target: AccountSignInTarget
    let provider: String
    let consents: ConnectConsents
    let finish: (ProviderSignInResult) -> Void

    /// Where the sign-in stands.
    private enum Phase: Equatable {
        /// The catalogue of sign-in pages is being read.
        case preparing
        /// The provider's page is on screen.
        case signingIn
        /// The provider stopped at a robot check, which its page now shows.
        case takeover
        /// The session is being handed to the server.
        case handingOver
        /// The sign-in did not go through: what happened, and what the person can do.
        case failed(String, advice: String?)
    }

    @State private var phase = Phase.preparing
    @State private var page: WebPage
    /// The web view's store: in memory only, so nothing of the provider's session outlives the sheet.
    @State private var store: WKWebsiteDataStore
    @State private var entry: BrowserSignIn?
    /// Counts the landings handed over; each one starts a hand-over the sheet cancels when it closes.
    @State private var landings = 0

    init(
        model: DataSourcesModel, target: AccountSignInTarget, provider: String, consents: ConnectConsents,
        finish: @escaping (ProviderSignInResult) -> Void
    ) {
        self.model = model
        self.target = target
        self.provider = provider
        self.consents = consents
        self.finish = finish
        let store = WKWebsiteDataStore.nonPersistent()
        var configuration = WebPage.Configuration()
        configuration.websiteDataStore = store
        _store = State(initialValue: store)
        _page = State(initialValue: WebPage(configuration: configuration))
    }

    var body: some View {
        NavigationStack {
            content
                .background(BorealTokens.Colors.surface)
                .navigationTitle(Text(L10n.Shell.sciotteTakeoverViewAria(provider: provider)))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { finish(.closed) }
                    }
                }
                .safeAreaBar(edge: .top) { banner }
        }
        .tint(BorealTokens.Colors.primary)
        .task { await prepare() }
        .onChange(of: page.url) { _, url in
            guard let url, let entry, phase == .signingIn || phase == .takeover, entry.landed(at: url) else {
                return
            }
            // Set before the hand-over runs, so a second landing in the same redirect chain
            // finds the session already on its way and sends nothing.
            phase = .handingOver
            landings += 1
        }
        .task(id: landings) {
            guard landings > 0, let entry else {
                return
            }
            await handOver(entry)
        }
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .preparing:
            LoadingState(String(localized: L10n.App.signingInTo(provider: provider)))
        case .signingIn, .takeover, .handingOver:
            WebView(page)
                .overlay {
                    if phase == .handingOver {
                        LoadingState(String(localized: L10n.App.signingInTo(provider: provider)))
                            .background(BorealTokens.Colors.surface)
                    }
                }
        case .failed(let sentence, let advice):
            ContentState(.failure, symbol: "person.crop.circle.badge.exclamationmark", title: sentence, message: advice)
            {
                Button(String(localized: L10n.Common.retry)) {
                    Task { await prepare() }
                }
            }
        }
    }

    @ViewBuilder private var banner: some View {
        if phase == .takeover {
            Text(L10n.Shell.sciotteTakeoverPrompt(provider: provider))
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurface)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(BorealTokens.Spacing.smMd)
                .background(BorealTokens.Colors.surfaceContainer)
        }
    }

    /// Finds where this provider is signed in to, and opens its page.
    private func prepare() async {
        phase = .preparing
        if model.browserSignIns.value == nil {
            await model.loadBrowserSignIns()
        }
        guard let found = model.browserSignIns.value?.first(where: { $0.provider == target.rawValue }),
            let login = URL(string: found.loginURL)
        else {
            phase = .failed(String(localized: L10n.Companion.Sources.connectFailed(provider: provider)), advice: nil)
            return
        }
        entry = found
        phase = .signingIn
        // The navigation events are not read: the landing is recognised from the page's address.
        _ = page.load(URLRequest(url: login))
    }

    /// Hands the session the page opened to the server, and follows its answer.
    private func handOver(_ entry: BrowserSignIn) async {
        let cookies = entry.sessionCookies(from: await store.httpCookieStore.allCookies())
        let step = await model.handOverBrowserSignIn(target: target, cookies: cookies, consents: consents)
        guard !Task.isCancelled else {
            return
        }
        switch step {
        case .connected:
            finish(.connected)
        case .takeoverRequired(_, let takeover):
            guard let url = URL(string: takeover) else {
                phase = .failed(String(localized: L10n.Shell.sciotteTakeoverEnded(provider: provider)), advice: nil)
                return
            }
            phase = .takeover
            _ = page.load(URLRequest(url: url))
        case .failed:
            phase = .failed(
                String(localized: L10n.Shell.sciotteLoginFailed),
                advice: String(localized: L10n.Shell.sciotteTurnedDownAdvice))
        case .twoFactorChoice, .codeRequired, .numberMatch, nil:
            phase = .failed(String(localized: L10n.Companion.Sources.connectFailed(provider: provider)), advice: nil)
        }
    }
}
