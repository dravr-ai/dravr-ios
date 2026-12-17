// ABOUTME: The signed-in app: home is the one thread, or the list of threads when there are several, Today one tap away.
// ABOUTME: Holds home and the athlete's own training; opens settings, Today, the check-in and a reply's reconnect.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrChat
import DravrDesign
import DravrPlan
import DravrStrings
import SwiftUI

/// The shell. It follows the design's adaptive rule: one thread is the root itself, with no
/// list and no tab bar; several make the list of threads the root, and a thread is pushed from it.
struct SignedInShell: View {
    let app: AppModel
    let user: UserInfo
    @State private var home: HomeStore
    /// The person's own training.
    @State private var stores: AthleteStores
    /// The account's one sheet (``RootSheetsPresenter``).
    @Binding var sheets: RootSheets<ShellSheet>
    /// The threads pushed over home: one opened from the list, or the one a turn moved the person to.
    @State private var path: [ThreadAddress] = []
    @Environment(\.scenePhase) private var scenePhase

    init(app: AppModel, user: UserInfo, sheets: Binding<RootSheets<ShellSheet>>) {
        self.app = app
        self.user = user
        _sheets = sheets
        _home = State(initialValue: app.makeHomeStore())
        _stores = State(initialValue: AthleteStores(app: app, user: user))
    }

    var body: some View {
        NavigationStack(path: $path) {
            root
                .toolbar { profileItem }
                .navigationDestination(for: ThreadAddress.self) { address in
                    ThreadHost(app: app, address: address, strip: strip, follow: follow)
                        .toolbar { planItem }
                        .id(address.id)
                }
        }
        .ownThreadActions(stores, hasCheckIn: true, sheets: $sheets)
        .background { AthleteReads(stores: stores, app: app) }
        .task { await home.load() }
        // From the first value too: a notification that opened the app asked for its place
        // before this shell existed.
        .onChange(of: app.destination, initial: true) { _, wanted in
            guard let wanted else {
                return
            }
            app.destination = nil
            open(wanted)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else {
                return
            }
            Task { await home.refresh() }
        }
        .rootSheets($sheets, user: user, app: app) { presented, close in
            ShellSheetContent(
                sheet: presented, app: app, user: user, stores: stores, agentTitle: agentTitle, close: close)
        }
    }

    @ViewBuilder private var root: some View {
        switch home.state {
        case .idle, .loading:
            LoadingState(String(localized: L10n.Common.loading))
                .background(BorealTokens.Colors.surface)
        case .failed:
            ContentState(
                .failure, symbol: "exclamationmark.bubble", title: String(localized: L10n.Companion.Rooms.loadFailed)
            ) {
                Button(String(localized: L10n.Common.retry)) {
                    Task { await home.load() }
                }
            }
            .background(BorealTokens.Colors.surface)
        case .loaded(.thread(let address)):
            ThreadHost(app: app, address: address, strip: strip, follow: follow)
                .toolbar { planItem }
                .id(address.id)
        case .loaded(.threads(let threads)):
            RoomsScreen(threads: threads, refreshError: home.refreshError) { await home.refresh() }
                .safeAreaInset(edge: .bottom) { stripDock }
        }
    }

    /// Opens the conversation a turn moved the person to (`/reset`, a group created) in place of
    /// the thread it ran in: home is read again, and the new thread becomes the root when home is
    /// that one thread, else the one thread pushed over the list. When home does not list it, the
    /// stack goes back to home.
    private func follow(_ conversationID: String) {
        show(conversationID, popsWhenMissing: true)
    }

    /// Opens `conversationID` as ``follow(_:)`` does; when home does not list it, the stack goes
    /// back to home only if `popsWhenMissing`. A push's route leaves the athlete where they are,
    /// and closes the sheets the shell asked for (`closesSheet`) only once the conversation is
    /// found and opens under them; the legal notice stays (``RootSheets/withdrawRequests()``).
    private func show(_ conversationID: String, popsWhenMissing: Bool, closesSheet: Bool = false) {
        Task {
            guard let address = await home.follow(rotationTo: conversationID) else {
                if popsWhenMissing {
                    path = []
                }
                return
            }
            if closesSheet {
                sheets.withdrawRequests()
            }
            if case .loaded(.thread(let root)) = home.state, root.id == address.id {
                path = []
            } else {
                path = [address]
            }
        }
    }

    /// Goes where a notification or a link asked: the check-in's sheet while the day can still be
    /// answered, the data sources running a connect link's sign-in, or the conversation the push
    /// named. The coach's Aujourd'hui is not in this shell, and a published plan is already on its home.
    private func open(_ destination: PushDestination) {
        switch destination {
        case .checkIn:
            if stores.checkIn.canAnswer {
                sheets.replaceRequests(with: .checkIn)
            }
        case .connect(let cardKey):
            // The data sources start the link's sign-in on the provider's page once the cards are
            // read; a card already connected, or a link naming no card offered, is said in their
            // notice line.
            sheets.replaceRequests(with: .reconnect(ConnectRequest(link: cardKey)))
        case .thread(let conversationID):
            // A push's conversation that cannot be found now (offline, or past the first page)
            // leaves the athlete where they are, the thread they read and an open sheet included.
            show(conversationID, popsWhenMissing: false, closesSheet: true)
        case .coachToday, .ownPlan, .home:
            break
        }
    }

    /// The title of the agent bound to the athlete's own thread, once home is read.
    private var agentTitle: String? {
        guard case .loaded(let layout) = home.state else {
            return nil
        }
        return layout.personalThread?.agentTitle
    }

    /// The Today strip, which opens the Today sheet.
    private var strip: TodayStripButton {
        TodayStripButton(store: stores.today) { sheets.request(.today) }
    }

    /// The strip on its own at the foot of a screen with no composer.
    private var stripDock: some View {
        strip
            .padding(.horizontal, BorealTokens.Spacing.smMd)
            .padding(.bottom, BorealTokens.Spacing.small)
    }

    /// The avatar at the leading edge of home, which opens profile and settings.
    @ToolbarContentBuilder private var profileItem: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            ProfileAvatarButton(name: user.displayName, email: user.email, label: L10n.Companion.Rooms.openProfile) {
                sheets.request(.settings)
            }
        }
    }

    /// The plan button at the trailing edge of the one thread, which opens Today and the week.
    @ToolbarContentBuilder private var planItem: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            PlanButton { sheets.request(.today) }
        }
    }
}
