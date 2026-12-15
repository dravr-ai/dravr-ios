// ABOUTME: The data sources in Settings: every provider card with its status, and the connects and disconnects a phone runs.
// ABOUTME: A connect opens its notice and consents first when the card owes them, then the provider's sign-in or form.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import AuthenticationServices
import DravrAPI
import DravrAccount
import DravrDesign
import DravrStrings
import Foundation
import SwiftUI

/// The sheet a connect opens.
private enum ConnectSheet: Identifiable {
    /// The notice and the offered consents, before `next`.
    case terms(SourceRow, notice: ProviderNotice?, offered: [OfferedConsent], next: ConnectNext)
    /// The Intervals.icu form.
    case intervals(SourceRow, IntervalsConnectPath)
    /// The provider's sign-in, starting where `start` says.
    case signIn(SourceRow, AccountSignInTarget, ConnectConsents, AccountSignInStart)

    var id: String {
        switch self {
        case .terms(let row, _, _, _): "terms-" + row.id
        case .intervals(let row, _): "intervals-" + row.id
        case .signIn(let row, _, _, _): "sign-in-" + row.id
        }
    }
}

/// What a connect runs once its terms are agreed.
private enum ConnectNext {
    /// The provider's authorization.
    case authorize(provider: String)
    /// The provider's sign-in, starting where the second value says.
    case signIn(AccountSignInTarget, AccountSignInStart)
}

/// The sentence the screen shows after an action, with its tone.
private struct Notice: Equatable {
    let text: String
    let tone: StatusTone
}

/// The data-sources screen.
struct DataSourcesScreen: View {
    @State private var model: DataSourcesModel
    @State private var sheet: ConnectSheet?
    @State private var notice: Notice?
    @State private var disconnecting: SourceRow?
    /// The request whose connect has started, so each request starts once.
    @State private var startedToken: UUID?
    /// The connect that starts as soon as the cards are read: a reply's reconnect card's, or a
    /// connect link's.
    private let requested: ConnectRequest?
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession

    /// Creates the screen; `connecting` starts its card's connect once the cards are read, and
    /// again whenever a new request (a link opened again) arrives.
    init(app: AppModel, connecting: ConnectRequest? = nil) {
        _model = State(initialValue: app.makeDataSourcesModel())
        requested = connecting
    }

    var body: some View {
        Form {
            if let notice {
                Section {
                    // One element named for the notice, so a test reads the sentence once.
                    StatusLine(notice.text, tone: notice.tone)
                        .accessibilityIdentifier(Self.noticeIdentifier)
                }
                .settingsRow()
            }
            if let cards = model.cards.value {
                let rows = cards.map(SourceRow.init)
                ForEach(rows.filter { $0.status != .connect }) { row in
                    SourceCardSection(row: row) { perform($0, on: row) }
                }
                let unconnected = rows.filter { $0.status == .connect }
                if !unconnected.isEmpty {
                    Section {
                        ForEach(unconnected) { row in
                            SourceConnectRow(row: row) { perform(.act($0), on: row) }
                        }
                    }
                    .settingsRow()
                }
            } else if model.cards.error != nil {
                LoadFailedRow(text: L10n.Companion.Sources.loadFailed) {
                    await load()
                }
            } else {
                LoadingRow()
            }
        }
        .settingsForm()
        .navigationTitle(Text(L10n.Companion.Sources.settingsRow))
        .navigationBarTitleDisplayMode(.inline)
        // One task reads the cards and starts the request, again for each new request: a request
        // that arrives during the first read starts once that read is done, never on a later one.
        .task(id: requested?.token) {
            if model.cards.value == nil {
                await model.load()
            }
            startRequestedConnect()
        }
        .refreshable { await load() }
        .environment(\.isEnabled, !model.action.isSaving)
        // A new request redraws its sheet from scratch, so a link opened again while its sign-in is
        // up starts a new sign-in, even when the sheet keeps its id.
        .sheet(item: $sheet) { shown in
            sheetContent(shown).id(startedToken)
        }
        .confirmationDialog(
            Text(L10n.Companion.Sources.disconnectConfirm(provider: disconnecting?.card.displayName ?? "")),
            isPresented: isAskingToDisconnect, titleVisibility: .visible, presenting: disconnecting
        ) { row in
            Button(role: .destructive) {
                Task { await disconnect(row) }
            } label: {
                Text(L10n.Providers.disconnect)
            }
        }
        .onChange(of: notice) { _, shown in
            if let shown {
                AccessibilityNotification.Announcement(shown.text).post()
            }
        }
    }

    private var isAskingToDisconnect: Binding<Bool> {
        Binding {
            disconnecting != nil
        } set: { isShown in
            if !isShown {
                disconnecting = nil
            }
        }
    }

    @ViewBuilder private func sheetContent(_ shown: ConnectSheet) -> some View {
        switch shown {
        case .terms(let row, let notice, let offered, let next):
            ConnectTermsSheet(notice: notice, offered: offered) { consents in
                switch next {
                case .authorize(let provider):
                    sheet = nil
                    Task { await authorize(provider, consents: consents, row: row) }
                case .signIn(let target, let start):
                    sheet = .signIn(row, target, consents, start)
                }
            }
        case .intervals(let row, let path):
            IntervalsSheet(path: path, model: model) { choice in
                switch choice {
                case .authorize:
                    sheet = nil
                    Task { await authorize(Self.intervalsProvider, consents: ConnectConsents(), row: row) }
                case .link(let athleteID, let apiKey):
                    Task { await link(athleteID: athleteID, apiKey: apiKey, row: row) }
                }
            }
        case .signIn(let row, let target, let consents, let start):
            ProviderSignInSheet(
                model: model, target: target, card: row.card, provider: row.card.displayName, consents: consents,
                start: start
            ) { result in
                sheet = nil
                switch result {
                case .connected:
                    show(L10n.Shell.sciotteConnectedDataReady(provider: row.card.displayName), tone: .success)
                case .closed:
                    // A robot check answered on the provider's page can have connected it there.
                    Task { await model.load() }
                case .authorize(let provider):
                    let blocked = ConnectConsents(
                        noticeAccepted: consents.noticeAccepted, offered: consents.offered, signInBlocked: true)
                    Task { await authorize(provider, consents: blocked, row: row) }
                }
            }
        }
    }

    /// The accessibility identifier of the screen's notice line.
    static let noticeIdentifier = "dataSources.notice"

    /// The name the authorization route takes for Intervals.icu.
    private static let intervalsProvider = "intervals_icu"

    private func perform(_ intent: SourceIntent, on row: SourceRow) {
        notice = nil
        switch intent {
        case .act(let action):
            act(action, on: row)
        case .disconnect:
            disconnecting = row
        case .aiConsent(let granted):
            Task { await setAIConsent(granted, row: row) }
        case .transferConsent(let granted):
            Task { await setTransferConsent(granted, row: row) }
        }
    }

    /// Runs `action` on `row`: its terms first when they are owed, then the step, an account sign-in
    /// starting where `start` says (the provider's page for a connect link).
    private func act(_ action: SourceAction, on row: SourceRow, start: AccountSignInStart = .credentials) {
        switch action {
        case .authorize(let provider, let notice, let offered):
            if notice != nil || !offered.isEmpty {
                sheet = .terms(row, notice: notice, offered: offered, next: .authorize(provider: provider))
            } else {
                Task { await authorize(provider, consents: ConnectConsents(), row: row) }
            }
        case .intervals(let path):
            sheet = .intervals(row, path)
        case .accountSignIn(let target, let notice, let offered):
            sheet =
                notice != nil || !offered.isEmpty
                ? .terms(row, notice: notice, offered: offered, next: .signIn(target, start))
                : .signIn(row, target, ConnectConsents(), start)
        case .addHistory(let target):
            sheet = .signIn(row, target, ConnectConsents(), start)
        }
    }

    private func authorize(_ provider: String, consents: ConnectConsents, row: SourceRow) async {
        let name = row.card.displayName
        let outcome = await model.authorize(
            provider, consents: consents, presenting: SystemWebAuthentication(webAuthenticationSession))
        switch outcome {
        case .returned(.connected):
            show(L10n.Shell.sciotteConnectedDataReady(provider: name), tone: .success)
        case .returned(.refused(_, _, let tombstone?)):
            let date =
                tombstone.deletedAt.flatMap(WireCoding.timestamp)?.formatted(date: .abbreviated, time: .omitted)
                ?? tombstone.deletedAt ?? ""
            show(L10n.Providers.connectTombstoned(provider: name, date: date), tone: .warning)
        case .returned(.refused):
            // A refused Strava authorization opens Strava's sign-in, unless it followed that
            // sign-in failing; any other goes back to its card, which offers it again.
            if let target = ConnectPlan.credentialFallbackOnRefusal(provider: provider, after: consents) {
                sheet = .signIn(row, target, consents, .credentials)
            } else {
                show(L10n.Companion.Sources.connectFailed(provider: name), tone: .error)
            }
        case .planChanged:
            show(L10n.Companion.Sources.planChanged(provider: name), tone: .warning)
        case .failed:
            let fallback = L10n.Companion.Sources.connectFailed(provider: name)
            show(model.action.error.map { SettingsWording.failure($0, otherwise: fallback) } ?? fallback, tone: .error)
        case .returned(.unreported), .cancelled, .busy:
            break
        }
    }

    /// Reads the cards, then starts the connect the screen was opened for if it has not started:
    /// after a retry or a refresh that follows a failed first read.
    private func load() async {
        await model.load()
        startRequestedConnect()
    }

    /// Starts the connect of the request the screen was opened for, once per request. A card the
    /// server does not offer, or one that asks nothing of the person, is said in the notice line
    /// rather than opening nothing in silence.
    private func startRequestedConnect() {
        guard let requested, startedToken != requested.token, let cards = model.cards.value else {
            return
        }
        startedToken = requested.token
        sheet = nil
        notice = nil
        switch requested.target {
        case .reconnectCard(let cardKey):
            start(cardKey, in: cards, running: \.action, at: .credentials)
        case .link(let cardKey):
            start(cardKey, in: cards, running: \.linkAction, at: .providerPage)
        case .linkNotOffered:
            show(Self.notOffered, tone: .warning)
        }
    }

    /// Starts the connect of the card `cardKey` names among `cards`: a reconnect card runs the
    /// row's own step, as its button does, and a link its account sign-in on the provider's page
    /// (``SourceRow/linkAction``).
    private func start(
        _ cardKey: String, in cards: [ProviderCard], running action: KeyPath<SourceRow, SourceAction?>,
        at start: AccountSignInStart
    ) {
        guard let card = cards.first(where: { $0.provider == cardKey }) else {
            show(Self.notOffered, tone: .warning)
            return
        }
        let row = SourceRow(card)
        if let action = row[keyPath: action] {
            act(action, on: row, start: start)
        } else if card.connected {
            showConnected(card.displayName)
        } else {
            show(Self.notOffered, tone: .warning)
        }
    }

    /// The sentence for a link naming no sign-in the app runs, or a card the server does not offer
    /// this account. The app's own catalog carries it (`App/Resources/Localizable.xcstrings`).
    private static let notOffered: LocalizedStringResource = "sources.link.notOffered"

    /// Says that `provider`'s card, which a link asked to connect, is connected already.
    private func showConnected(_ provider: String) {
        let sentence = String.localizedStringWithFormat(String(localized: "sources.link.connected"), provider)
        notice = Notice(text: sentence, tone: .success)
    }

    private func link(athleteID: String, apiKey: String, row: SourceRow) async {
        guard await model.linkIntervals(athleteID: athleteID, apiKey: apiKey) != nil else {
            return
        }
        sheet = nil
        show(L10n.Shell.sciotteConnectedDataReady(provider: row.card.displayName), tone: .success)
    }

    private func disconnect(_ row: SourceRow) async {
        disconnecting = nil
        guard await model.disconnect(row.card) else {
            failed(otherwise: L10n.Settings.changesFailed)
            return
        }
    }

    private func setAIConsent(_ granted: Bool, row: SourceRow) async {
        let name = row.card.displayName
        guard await model.setAIConsent(granted, for: row.card) else {
            failed(otherwise: L10n.Providers.AiConsent.failed)
            return
        }
        show(
            granted
                ? L10n.Providers.AiConsent.allowed(provider: name) : L10n.Providers.AiConsent.withdrawn(provider: name),
            tone: .success)
    }

    private func setTransferConsent(_ granted: Bool, row: SourceRow) async {
        let name = row.card.displayName
        guard await model.setTransferConsent(granted, for: row.card) else {
            failed(otherwise: L10n.Providers.TransferConsent.failed)
            return
        }
        show(
            granted
                ? L10n.Providers.TransferConsent.allowed(provider: name)
                : L10n.Providers.TransferConsent.withdrawn(provider: name),
            tone: .success)
    }

    private func show(_ sentence: LocalizedStringResource, tone: StatusTone) {
        notice = Notice(text: String(localized: sentence), tone: tone)
    }

    /// Shows why the last write failed, worded from its error.
    private func failed(otherwise fallback: LocalizedStringResource) {
        guard let error = model.action.error else {
            return
        }
        show(SettingsWording.failure(error, otherwise: fallback), tone: .error)
    }
}
