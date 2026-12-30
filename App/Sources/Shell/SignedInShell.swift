// ABOUTME: The signed-in athlete's app: Today, their plan, and Dravr, which is their one thread or the list of several.
// ABOUTME: Holds the threads and the athlete's own training; opens settings, the check-in and a reply's reconnect over them.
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

/// The shell: three tabs, open on Today. The Dravr tab follows the design's adaptive rule: one
/// thread is its root, with no list; several make the list of threads its root, and a thread is
/// pushed from it. Its badge counts the unread messages while another tab is on screen.
struct SignedInShell: View {
    let app: AppModel
    let user: UserInfo
    @State private var home: HomeStore
    /// The person's own training.
    @State private var stores: AthleteStores
    /// The account's one sheet (``RootSheetsPresenter``).
    @Binding var sheets: RootSheets<ShellSheet>
    @State private var tab = AthleteTab.today
    /// The Monday of the week the plan shows; `nil` for the week holding today. Kept here, so a
    /// plan card can open its week, and a change of tab finds the week the athlete paged to.
    @State private var week: CivilDate?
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
        TabView(selection: $tab) {
            Tab(value: .today) {
                todayPage
            } label: {
                Label(String(localized: L10n.Companion.Today.tabToday), systemImage: "sun.max")
            }
            Tab(value: .plan) {
                planPage
            } label: {
                Label(String(localized: L10n.Nav.plan), systemImage: "calendar")
            }
            Tab(value: .dravr) {
                threads
            } label: {
                Label(String(localized: "brand.name"), systemImage: "bubble.left.and.text.bubble.right")
            }
            .badge(tab == .dravr ? 0 : home.unreadCount)
        }
        .ownThreadActions(stores, hasCheckIn: true, sheets: $sheets) { monday in
            week = monday
            tab = .plan
        }
        // Reading a thread moved its read marker, so the count the badge shows is read again.
        .onChange(of: tab) { left, _ in
            if left == .dravr {
                Task { await home.refresh() }
            }
        }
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
                sheet: presented, app: app, user: user, stores: stores, openCheckIn: openCheckIn, close: close)
        }
    }

    private var todayPage: some View {
        NavigationStack {
            TrainingPage(
                title: L10n.Companion.Today.tabToday, refresh: { [today = stores.today] in await today.refresh() },
                content: {
                    TodayContent(
                        store: stores.today, plan: stores.plan, edits: stores.edits, checkIn: stores.checkIn,
                        openCheckIn: openCheckIn)
                }
            )
            .toolbar { profileItem }
        }
    }

    private var planPage: some View {
        NavigationStack {
            TrainingPage(
                title: L10n.Nav.plan, refresh: { [plan = stores.plan] in await plan.refresh() },
                content: { WeekContent(store: stores.plan, today: stores.today, edits: stores.edits, week: $week) }
            )
            .toolbar { profileItem }
        }
    }

    private var threads: some View {
        NavigationStack(path: $path) {
            root
                .toolbar { profileItem }
                .navigationDestination(for: ThreadAddress.self) { address in
                    ThreadHost(app: app, address: address, strip: nil, follow: follow)
                        .id(address.id)
                }
        }
        .environment(\.isPageShown, tab == .dravr)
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
            ThreadHost(app: app, address: address, strip: nil, follow: follow)
                .id(address.id)
        case .loaded(.threads(let threads)):
            RoomsScreen(threads: threads, refreshError: home.refreshError, refresh: { await home.refresh() })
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
            tab = .dravr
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
    /// named, or the plan their coach published, on the week holding today. The coach's Aujourd'hui
    /// is not in this shell.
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
        case .ownPlan:
            sheets.withdrawRequests()
            week = nil
            tab = .plan
        case .coachToday, .athlete, .home:
            break
        }
    }

    /// Opens the check-in from its row on Today, in place of any sheet on screen. Sent, it closes
    /// onto the tab it was opened over.
    private func openCheckIn() {
        sheets.replaceRequests(with: .checkIn)
    }

    /// The avatar at the leading edge of home, which opens profile and settings.
    @ToolbarContentBuilder private var profileItem: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            ProfileAvatarButton(name: user.displayName, email: user.email, label: L10n.Companion.Rooms.openProfile) {
                sheets.request(.settings)
            }
        }
    }
}
