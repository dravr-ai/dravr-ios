// ABOUTME: The signed-in app: home is the one thread, or the list of threads when there are several, Today one tap away.
// ABOUTME: Holds home, Today, plan and check-in stores; opens settings, Today, the check-in and a reply's reconnect.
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

/// What the shell asks the root to present over home (``RootSheets``, which orders it after the
/// legal notice and never over a sheet already open). Nonisolated, so the package's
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

/// The shell. It follows the design's adaptive rule: one thread is the root itself, with no
/// list and no tab bar; several make the list of threads the root, and a thread is pushed from it.
struct SignedInShell: View {
    let app: AppModel
    let user: UserInfo
    @State private var home: HomeStore
    @State private var plan: PlanStore
    @State private var today: TodayStore
    @State private var checkIn: CheckInStore
    @State private var groups: MemberGroupsModel
    @State private var sources: DataSourcesModel
    /// The account's one sheet (``RootSheetsPresenter``).
    @Binding var sheets: RootSheets<ShellSheet>
    /// The threads pushed over home: one opened from the list, or the one a turn moved the person to.
    @State private var path: [ThreadAddress] = []
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    init(app: AppModel, user: UserInfo, sheets: Binding<RootSheets<ShellSheet>>) {
        self.app = app
        self.user = user
        _sheets = sheets
        _home = State(initialValue: app.makeHomeStore())
        _plan = State(initialValue: app.makePlanStore())
        _today = State(initialValue: app.makeTodayStore())
        _checkIn = State(initialValue: app.makeCheckInStore(userID: user.id))
        _groups = State(initialValue: app.makeMemberGroupsModel())
        _sources = State(initialValue: app.makeDataSourcesModel())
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
        .environment(checkIn)
        .onAppear { app.showCheckIn(checkIn) }
        .onDisappear { app.hideCheckIn(checkIn) }
        .environment(\.editCheckIn, EditCheckInAction { sheets.request(.checkIn) })
        .environment(\.readerReconnect, ReconnectAction { prompt in Task { await reconnect(prompt) } })
        .task { await home.load() }
        .task { await today.load() }
        .task(id: today.timeZone) { await today.followDayChange() }
        // A read that failed offline is not left until the next foreground.
        .task {
            await NetworkReturn.follow(app.networkPath.statuses()) {
                Task { await today.refresh() }
            }
        }
        .task { await checkIn.load() }
        .task { await checkIn.follow(app.networkPath.statuses()) }
        .task { await groups.load() }
        .task { await sources.load() }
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
            Task { await today.refresh() }
            Task { await checkIn.load() }
        }
        .rootSheets($sheets, user: user, app: app) { presented, close in
            switch presented {
            case .settings:
                ShellSettingsSheet(app: app, email: user.email, dismiss: close)
            case .today:
                TodaySheet(today: today, plan: plan)
            case .checkIn:
                CheckInSheet(store: checkIn, recipients: recipients, cards: sources.cards.value ?? [], close: close)
            case .reconnect(let request):
                ReconnectSheet(app: app, request: request, dismiss: close)
            }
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
    /// named. The coach's Aujourd'hui is not in this shell.
    private func open(_ destination: PushDestination) {
        switch destination {
        case .checkIn:
            if checkIn.canAnswer {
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
        case .coachToday, .home:
            break
        }
    }

    /// Opens a reply's reconnect in the app, in the order Settings runs a connect, when the freshly
    /// read cards know the provider and the card asks for it; the link the server sent otherwise,
    /// whose hosted page runs the connect for a provider this build does not know.
    private func reconnect(_ prompt: ReconnectPrompt) async {
        await sources.load()
        if let row = SourceRow.reconnecting(slug: prompt.provider, in: sources.cards.value ?? []) {
            sheets.request(.reconnect(ConnectRequest(reconnecting: row.id)))
        } else if let url = URL(string: prompt.url) {
            openURL(url)
        }
    }

    /// Who a check-in answer goes to: the coach of the first group that has one, and the agent
    /// bound to the athlete's own thread, which the thread names the same way (the product's name
    /// before home is read or when none is bound).
    private var recipients: CheckInRecipients {
        var bound: String?
        if case .loaded(let layout) = home.state {
            bound = ThreadAgent.title(
                groupAgentTitle: nil, conversationAgentTitle: layout.personalThread?.agentTitle)
        }
        return CheckInRecipients(
            coach: groups.groups.value?.coached(viewerID: user.userID).first?.coach,
            agent: bound ?? String(localized: "brand.name"))
    }

    /// The Today strip, which opens the Today sheet.
    private var strip: TodayStripButton {
        TodayStripButton(store: today) { sheets.request(.today) }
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
            Button {
                sheets.request(.today)
            } label: {
                Image(systemName: "calendar")
            }
            .accessibilityLabel(Text(L10n.Companion.Thread.openPlan))
        }
    }
}

/// One thread on screen: makes its store, and its group's model when it is a room, once, and
/// draws it with the strip in its dock. A turn that moved the person to another conversation is
/// handed to `follow`, which opens it in this thread's place.
struct ThreadHost: View {
    @State private var store: ThreadStore
    @State private var group: RoomGroupModel?
    private let address: ThreadAddress
    private let strip: TodayStripButton
    private let follow: (_ conversationID: String) -> Void

    init(
        app: AppModel, address: ThreadAddress, strip: TodayStripButton,
        follow: @escaping (_ conversationID: String) -> Void
    ) {
        _store = State(initialValue: app.makeThreadStore(for: address))
        _group = State(initialValue: address.groupID.map { app.makeRoomGroupModel(groupID: $0) })
        self.address = address
        self.strip = strip
        self.follow = follow
    }

    var body: some View {
        ThreadScreen(store: store, group: group, address: address) { strip }
            .onChange(of: store.rotatedToConversationID) { _, rotated in
                guard let rotated, rotated != address.conversationID else {
                    return
                }
                follow(rotated)
            }
    }
}
