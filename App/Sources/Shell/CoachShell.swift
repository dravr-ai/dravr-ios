// ABOUTME: The coach's shell: « Athlètes » and « Moi », two pages a swipe apart under one bar, whose centre names them both.
// ABOUTME: Holds the digest, the roster's unread dots and the coach's own thread and training; athletes' rooms push over either page.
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

/// What the coach's stack opens over its two pages.
enum CoachPush: Hashable {
    /// An athlete's room.
    case athlete(CoachAthlete)
    /// A thread of the coach's own that a turn moved them to, such as a group they created.
    case thread(ThreadAddress)
}

/// The shell of an account that coaches.
///
/// The bar stays still while the pages slide under it: the avatar and the control « Athlètes · Moi ». A
/// coach who trains reaches their own Today from the strip on Moi. The app reopens on the page this
/// device showed last.
struct CoachShell: View {
    let app: AppModel
    let user: UserInfo
    let roster: CoachRosterModel
    @State private var today: CoachTodayModel
    @State private var unread: CoachUnreadModel
    /// Bumped each time the unread words must be read again; its task reads them, the first time on appear.
    @State private var unreadReads = 0
    /// The coach's own thread.
    @State private var thread: PersonalThreadStore
    /// The coach's own training, read while they train.
    @State private var stores: AthleteStores
    /// Whether they train, as the server says it.
    @State private var profile: ProfileModel
    @State private var page: CoachPage
    /// The page the shell opened on, which the pages are first laid out at.
    @State private var firstPage: CoachPage
    /// How far the pages have moved, in pages, which the bar's pill follows.
    @State private var position: CGFloat
    /// The pages whose content has scrolled under the bar, which the bar's edge effect is drawn over.
    @State private var scrolled: Set<CoachPage> = []
    @State private var path: [CoachPush] = []
    /// The account's one sheet (``RootSheetsPresenter``).
    @Binding var sheets: RootSheets<ShellSheet>
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(app: AppModel, user: UserInfo, roster: CoachRosterModel, sheets: Binding<RootSheets<ShellSheet>>) {
        self.app = app
        self.user = user
        self.roster = roster
        _sheets = sheets
        _today = State(initialValue: app.makeCoachTodayModel())
        _unread = State(initialValue: app.makeCoachUnreadModel())
        _thread = State(initialValue: app.makePersonalThreadStore())
        _stores = State(initialValue: AthleteStores(app: app, user: user))
        _profile = State(initialValue: app.makeProfileModel())
        let first = app.coachPages.lastPage() ?? .athletes
        _page = State(initialValue: first)
        _firstPage = State(initialValue: first)
        _position = State(initialValue: Self.place(of: first))
    }

    var body: some View {
        NavigationStack(path: $path) {
            pages
                // The control stands in the title's place; a room pushed over it names its way back by this.
                .navigationTitle(Text(Self.title(of: page)))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { bar }
                .navigationDestination(for: CoachPush.self, destination: destination)
        }
        .background {
            if trains {
                AthleteReads(stores: stores, app: app)
            }
        }
        .task { await today.load() }
        .task { await thread.load() }
        .task { await profile.load() }
        .onAppear { app.showCoachToday(today) }
        .onDisappear { app.hideCoachToday(today) }
        // A task SwiftUI owns, so a read in flight is cancelled with the shell (a sign-out).
        .task(id: unreadReads) { await unread.load() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else {
                return
            }
            Task { await today.load() }
            Task { await thread.refresh() }
            Task { await profile.load() }
            unreadReads += 1
        }
        // Coming back from an athlete's room reads the unread words again: reading the room moved the
        // coach's read marker past the athlete's, which the server no longer counts.
        .onChange(of: path.isEmpty) { _, isEmpty in
            if isEmpty {
                unreadReads += 1
            }
        }
        .onChange(of: page) { _, shown in
            app.coachPages.remember(shown)
        }
        // Whether the coach trains decides what Moi carries, and Settings is where they say it.
        .onChange(of: app.trainingAnswers) {
            Task { await profile.load() }
        }
        // From the first value too: a push tapped before this shell existed.
        .onChange(of: app.destination, initial: true) { _, wanted in
            guard let wanted else {
                return
            }
            app.destination = nil
            open(wanted)
        }
        .rootSheets($sheets, user: user, app: app) { sheet, close in
            ShellSheetContent(
                sheet: sheet, app: app, user: user, stores: stores,
                openCheckIn: { sheets.replaceRequests(with: .checkIn) }, close: close)
        }
    }

    // MARK: - Pages

    /// The two pages side by side, each the size of the screen, in a scroll view that stops on one.
    ///
    /// A paged `TabView` draws the same swipe, but it ends its pages at the bars and cuts them there,
    /// and centres them between the bars when told to fill the screen. Here each page fills it and is
    /// handed the bars' insets as its own safe area: it scrolls under the glass, and its first and
    /// last lines stay clear of it and of the keyboard.
    private var pages: some View {
        GeometryReader { proxy in
            let clear = proxy.safeAreaInsets
            // Side insets too, which a phone on its side has: pages laid out between them would show the
            // edge of the one beside.
            let screen = CGSize(
                width: proxy.size.width + clear.leading + clear.trailing,
                height: proxy.size.height + clear.top + clear.bottom)
            pager(screen: screen, clear: clear)
        }
        .background(BorealTokens.Colors.surface)
    }

    private func pager(screen: CGSize, clear: EdgeInsets) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                CoachTodayScreen(model: today, roster: roster, unread: unread, open: openAthlete)
                    .pageOfCoach(.athletes, shown: page, screen: screen, clear: clear, scrolled: $scrolled)
                CoachOwnPage(
                    app: app, thread: thread,
                    strip: trains
                        ? TodayStripButton(store: stores.today, checkIn: stores.checkIn) { sheets.request(.today) }
                        : nil,
                    isShown: page == .own && path.isEmpty
                ) { follow($0, from: []) }
                .ownThreadActions(stores, hasCheckIn: trains, sheets: $sheets) { sheets.request(.week($0)) }
                .environment(\.openURL, OpenURLAction(handler: openLink))
                .pageOfCoach(.own, shown: page, screen: screen, clear: clear, scrolled: $scrolled)
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: shownPage)
        // The position alone moves the pages when it changes, not when they first appear.
        .defaultScrollAnchor(firstPage == .athletes ? .leading : .trailing, for: .initialOffset)
        // A phone turned on its side changes the pages' width under the one shown.
        .defaultScrollAnchor(page == .athletes ? .leading : .trailing, for: .sizeChanges)
        // The pager's own alone: the pages' lists keep theirs.
        .scrollIndicators(.hidden, axes: .horizontal)
        // The pages always lie under the bar, so the effect would be drawn over one at rest too.
        .scrollEdgeEffectHidden(!scrolled.contains(page), for: .top)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.x / max(geometry.containerSize.width, 1)
        } action: { _, moved in
            position = moved
        }
        .ignoresSafeArea()
    }

    /// The page as the scroll view follows it: it names none while it is laid out, which changes nothing.
    private var shownPage: Binding<CoachPage?> {
        Binding(get: { page }, set: { page = $0 ?? page })
    }

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            ProfileAvatarButton(name: user.displayName, email: user.email, label: L10n.Companion.Coach.openProfile) {
                sheets.request(.settings)
            }
        }
        ToolbarItem(placement: .principal) {
            PagesControl(
                CoachPage.allCases.map {
                    PagesControl.Item($0, title: String(localized: Self.title(of: $0)), mark: mark(of: $0))
                },
                selection: page, position: position
            ) { chosen in
                withAnimation(reduceMotion ? nil : .default) { page = chosen }
            }
        }
    }

    /// What « Athlètes » says while the digest holds an alert or a decision. « Moi » never carries a mark.
    private func mark(of page: CoachPage) -> String? {
        page == .athletes && today.digest.value?.waitsOnCoach == true
            ? String(localized: L10n.Companion.Coach.waiting) : nil
    }

    private static func title(of page: CoachPage) -> LocalizedStringResource {
        switch page {
        case .athletes: L10n.Companion.Coach.tabAthletes
        case .own: L10n.Companion.Coach.tabMe
        }
    }

    /// Where `page` lies among the pages.
    private static func place(of page: CoachPage) -> CGFloat {
        CGFloat(CoachPage.allCases.firstIndex(of: page) ?? 0)
    }

    /// Whether the coach trains, so whether Moi carries their own day, plan and check-in.
    private var trains: Bool {
        profile.servesTraining
    }

    private var ownThread: ThreadAddress? {
        guard case .loaded(let address) = thread.state else {
            return nil
        }
        return address
    }

    // MARK: - Going somewhere

    @ViewBuilder private func destination(_ push: CoachPush) -> some View {
        switch push {
        case .athlete(let athlete):
            AthleteRoomScreen(app: app, athlete: athlete)
        case .thread(let address):
            ThreadHost(app: app, address: address, strip: nil) { follow($0, from: [push]) }
                .id(address.id)
        }
    }

    /// Opens the room of an athlete of the digest or the roster, in the groups the roster read so far
    /// lists for them.
    private func openAthlete(_ athleteUserID: String, name: String) {
        let groups = roster.roster.value?.athletes.first { $0.userID == athleteUserID }?.groups ?? []
        openAthlete(athleteUserID, name: name, groups: groups)
    }

    private func openAthlete(_ athleteUserID: String, name: String, groups: [RosterGroup]) {
        path.append(
            .athlete(
                CoachAthlete(
                    userID: athleteUserID, name: name, groupIDs: groups.map(\.id),
                    unreadGroupID: unread.groupID(of: athleteUserID))))
        // Opening an athlete acts on their item of the brief, wherever it was opened from.
        Task { await today.opened(athleteUserID) }
    }

    /// A link tapped in the coach's thread: the morning brief's link to an athlete opens their room
    /// here, and every other link its page in the browser. So does the brief's link to someone the
    /// roster no longer lists as sharing, whose web page says where they stand.
    private func openLink(_ url: URL) -> OpenURLAction.Result {
        guard let athleteUserID = AthleteRoomLink.athleteUserID(in: url, server: app.server) else {
            return .systemAction
        }
        Task {
            guard let athlete = await roster.athlete(athleteUserID), athlete.status.sharesWithCoach else {
                openURL(url)
                return
            }
            // A second tap while the first was looked up opens nothing more.
            if path.isEmpty {
                openAthlete(athlete.userID, name: athlete.name, groups: athlete.groups)
            }
        }
        return .handled
    }

    /// Opens the room of the athlete a push is about, over « Athlètes ». One the roster no longer lists as
    /// sharing, or a roster that cannot be read, leaves the coach on that page.
    private func openSharingAthlete(_ athleteUserID: String) {
        Task {
            guard let athlete = await roster.athlete(athleteUserID), athlete.status.sharesWithCoach else {
                return
            }
            // A coach who went somewhere else while it was looked up stays there.
            if page == .athletes, path.isEmpty {
                openAthlete(athlete.userID, name: athlete.name, groups: athlete.groups)
            }
        }
    }

    /// Opens the conversation a turn moved the coach to, in place of the thread it ran in, which was on
    /// screen with `turnRanIn` pushed. A coach who went somewhere else while the reply was being written
    /// (the other page, an athlete's room) stays there: their own thread is read again all the same.
    private func follow(_ conversationID: String, from turnRanIn: [CoachPush]) {
        Task {
            let moved = await thread.follow(rotationTo: conversationID)
            guard page == .own, path == turnRanIn else {
                return
            }
            path = moved.map { [.thread($0)] } ?? []
        }
    }

    /// Shows `page` with nothing pushed over it.
    private func show(_ page: CoachPage) {
        path = []
        self.page = page
    }

    /// Goes where a notification or a link asked, on the page that holds it.
    private func open(_ destination: PushDestination) {
        switch destination {
        case .coachToday:
            sheets.withdrawRequests()
            show(.athletes)
            // The digest the push announced may be newer than the one on screen.
            Task { await today.load() }
        case .thread(let conversationID):
            sheets.withdrawRequests()
            openThread(conversationID)
        case .athlete(let athleteUserID):
            sheets.withdrawRequests()
            show(.athletes)
            openSharingAthlete(athleteUserID)
        case .ownPlan:
            sheets.withdrawRequests()
            show(.own)
            Task { await stores.today.refresh() }
        case .checkIn:
            show(.own)
            if trains, stores.checkIn.canAnswer {
                sheets.replaceRequests(with: .checkIn)
            } else {
                sheets.withdrawRequests()
            }
        case .connect(let cardKey):
            // A coach's own data sources are in Settings too, so a connect link runs here as it
            // does for an athlete.
            sheets.replaceRequests(with: .reconnect(ConnectRequest(link: cardKey)))
        case .home:
            break
        }
    }

    /// Opens the page a conversation is on: Moi for the coach's own thread, else Athlètes, where a dot
    /// marks the athlete whose room holds the words. A push that opened the app arrives before the
    /// own thread is found: Athlètes shows meanwhile, and gives way to Moi when the thread turns out
    /// to be the coach's, unless they have opened something since.
    private func openThread(_ conversationID: String) {
        if ownThread?.conversationID == conversationID {
            show(.own)
            return
        }
        show(.athletes)
        unreadReads += 1
        guard ownThread == nil else {
            return
        }
        Task {
            await thread.load()
            if ownThread?.conversationID == conversationID, page == .athletes, path.isEmpty {
                show(.own)
            }
        }
    }
}

extension View {
    /// Makes this one of the coach's pages: the size of the `screen`, with what it draws kept clear of
    /// the bars by `clear`, saying in `scrolled` whether it has moved under the top one. The page beside
    /// the one shown is out of VoiceOver's reach, as it is out of sight.
    fileprivate func pageOfCoach(
        _ page: CoachPage, shown: CoachPage, screen: CGSize, clear: EdgeInsets, scrolled: Binding<Set<CoachPage>>
    ) -> some View {
        safeAreaPadding(clear)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 1
            } action: { _, isUnderBar in
                if isUnderBar {
                    scrolled.wrappedValue.insert(page)
                } else {
                    scrolled.wrappedValue.remove(page)
                }
            }
            .frame(width: screen.width, height: screen.height)
            .accessibilityHidden(page != shown)
            .id(page)
    }
}
