// ABOUTME: A provider's account sign-in: the credentials first, then the provider's own page in the app's web view.
// ABOUTME: The web view keeps no data on the device; a password, a code and the cookies are sent once and never kept.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI
import WebKit

/// How a provider sign-in ended, for the screen that opened it.
enum ProviderSignInResult: Equatable {
    /// The server stored the session and the cards were read again.
    case connected
    /// The person closed the sheet.
    case closed
    /// The sign-in could not go through and the card's authorization follows: the screen starts it
    /// for `provider`, the name the authorization route takes, marked as following a failed sign-in.
    case authorize(provider: String)
}

/// The provider sign-in sheet. It opens on the credentials, or on the provider's own page for a
/// connect link (``AccountSignInStart/providerPage``); what follows is
/// ``AccountSignInModel``'s decision, which this sheet draws. A robot check runs on the platform's
/// `/sign-in-check` page in the same web view, which tells the sheet how it ended
/// (``SignInCheckBridge``).
struct ProviderSignInSheet: View {
    let provider: String
    let finish: (ProviderSignInResult) -> Void

    @State private var signIn: AccountSignInModel
    @State private var page: WebPage
    /// The web view's store: in memory only, so nothing of the provider's session outlives the sheet.
    @State private var store: WKWebsiteDataStore
    /// Counts the landings handed over; each one starts a hand-over the sheet cancels when it closes.
    @State private var landings = 0
    /// What the robot check's page posts as it ends.
    @State private var checkBridge: SignInCheckBridge
    /// Whether the app is in front: back from the provider's prompt, the sign-in looks at once.
    @Environment(\.scenePhase) private var scenePhase

    init(
        model: DataSourcesModel, target: AccountSignInTarget, card: ProviderCard?, provider: String,
        consents: ConnectConsents, start: AccountSignInStart = .credentials,
        finish: @escaping (ProviderSignInResult) -> Void
    ) {
        self.provider = provider
        self.finish = finish
        _signIn = State(
            initialValue: AccountSignInModel(
                sources: model, target: target, card: card, consents: consents, start: start))
        let store = WKWebsiteDataStore.nonPersistent()
        let bridge = SignInCheckBridge()
        var configuration = WebPage.Configuration()
        configuration.websiteDataStore = store
        configuration.userContentController = bridge.contentController()
        _store = State(initialValue: store)
        _checkBridge = State(initialValue: bridge)
        _page = State(initialValue: WebPage(configuration: configuration))
    }

    var body: some View {
        NavigationStack {
            content
                .background(BorealTokens.Colors.surface)
                .navigationTitle(Text(title))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { finish(.closed) }
                    }
                }
                .safeAreaBar(edge: .top) { banner }
        }
        .tint(BorealTokens.Colors.primary)
        .task { await signIn.begin() }
        .task(id: signIn.phase) { await follow(signIn.phase) }
        .onChange(of: page.url) { _, url in
            if let url, signIn.landed(at: url) {
                landings += 1
            }
        }
        .onChange(of: scenePhase) { _, scene in
            if scene == .active {
                signIn.returnedToForeground()
            }
        }
        .task(id: landings) {
            guard landings > 0 else {
                return
            }
            await signIn.handOver(await store.httpCookieStore.allCookies())
        }
        .task {
            for await message in checkBridge.messages {
                await signIn.takeoverEnded(message.body, from: message.origin)
            }
        }
        // However the sheet goes (its close button, a swipe, the end of the sign-in), the attempt
        // still running on the server is stopped.
        .onDisappear {
            Task { await signIn.close() }
        }
    }

    @ViewBuilder private var content: some View {
        switch signIn.phase {
        case .credentials:
            AccountCredentialsForm(target: signIn.target) { credentials in
                Task { await signIn.signIn(credentials) }
            }
        case .twoFactorChoice(let options):
            TwoFactorChoiceForm(options: options) { option in
                Task { await signIn.choose(option) }
            }
        case .code(let rejected):
            SignInCodeForm(provider: provider, rejected: rejected) { code in
                Task { await signIn.submit(code: code) }
            }
        case .approval:
            PhonePromptView(number: nil, useAnotherMethod: nil, anotherMethodAsked: false)
        case .numberMatch(let number):
            PhonePromptView(
                number: number, useAnotherMethod: { signIn.useAnotherMethod() },
                anotherMethodAsked: signIn.anotherMethodAsked)
        case .providerPage, .takeover, .handingOver:
            WebView(page)
                .overlay {
                    if signIn.phase == .handingOver {
                        LoadingState(String(localized: L10n.App.signingInTo(provider: provider)))
                            .background(BorealTokens.Colors.surface)
                    }
                }
                // The page keeps the provider's own colours, often white, in the dark appearance
                // too: the bar draws its own surface, so its title never lies on the page's.
                .toolbarBackground(BorealTokens.Colors.surface, for: .navigationBar)
                .toolbarBackgroundVisibility(.visible, for: .navigationBar)
        case .signingIn, .verifying, .connected, .authorize:
            LoadingState(String(localized: L10n.App.signingInTo(provider: provider)))
        case .failed(let failure):
            SignInFailureView(
                failure: failure, provider: provider,
                openProviderPage: { Task { await signIn.openProviderPage() } },
                authorize: { signIn.continueWithAuthorization() },
                retry: { Task { await signIn.retry() } })
        }
    }

    /// The connect's title, as the web's sign-in names it; the provider's page and its robot check
    /// are named as the page they show.
    private var title: LocalizedStringResource {
        switch signIn.phase {
        case .providerPage, .takeover, .handingOver:
            L10n.Shell.sciotteTakeoverViewAria(provider: provider)
        default:
            L10n.Companion.Sources.connectProvider(provider: provider)
        }
    }

    @ViewBuilder private var banner: some View {
        if case .takeover = signIn.phase {
            Text(L10n.Shell.sciotteTakeoverPrompt(provider: provider))
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurface)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(BorealTokens.Spacing.smMd)
                .background(BorealTokens.Colors.surfaceContainer)
        }
    }

    /// Does what a phase asks of the sheet itself: load a page in the web view, ask a number match
    /// again, or end the sheet.
    private func follow(_ phase: AccountSignInPhase) async {
        switch phase {
        case .providerPage(let entry):
            guard let login = URL(string: entry.loginURL) else {
                return
            }
            // The navigation events are not read: the landing is recognised from the page's address.
            _ = page.load(URLRequest(url: login))
        case .takeover(let url):
            _ = page.load(URLRequest(url: url))
        case .numberMatch:
            await signIn.followNumberMatch()
        case .connected:
            finish(.connected)
        case .authorize(let target):
            finish(.authorize(provider: target.rawValue))
        case .credentials, .signingIn, .twoFactorChoice, .approval, .code, .verifying, .handingOver, .failed:
            break
        }
    }
}
