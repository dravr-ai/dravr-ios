// ABOUTME: The coach's shell: « Aujourd'hui » and « Athlètes » on the system tab bar, each a stack opening an athlete's room.
// ABOUTME: Holds the digest, the roster and the Athlètes badge's unread count; settings open from the avatar.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrStrings
import SwiftUI

/// The coach's two tabs.
enum CoachTab: Hashable {
    /// The morning digest.
    case today
    /// The roster.
    case athletes
}

/// The shell of an account that coaches. The tab bar is the system's, so its glass is too.
struct CoachShell: View {
    let app: AppModel
    let user: UserInfo
    let roster: CoachRosterModel
    @State private var today: CoachTodayModel
    @State private var unread: CoachUnreadModel
    /// Bumped each time the unread count must be read again; its task reads it, the first time on appear.
    @State private var unreadReads = 0
    @State private var tab = CoachTab.today
    @State private var todayPath: [CoachAthlete] = []
    @State private var athletesPath: [CoachAthlete] = []
    /// The account's one sheet (``RootSheetsPresenter``); the coach's own is Settings.
    @Binding var sheets: RootSheets<ShellSheet>
    @Environment(\.scenePhase) private var scenePhase

    init(app: AppModel, user: UserInfo, roster: CoachRosterModel, sheets: Binding<RootSheets<ShellSheet>>) {
        self.app = app
        self.user = user
        self.roster = roster
        _sheets = sheets
        _today = State(initialValue: app.makeCoachTodayModel())
        _unread = State(initialValue: app.makeCoachUnreadModel())
    }

    var body: some View {
        TabView(selection: $tab) {
            Tab(String(localized: L10n.Companion.Coach.tabToday), systemImage: "sun.max", value: CoachTab.today) {
                NavigationStack(path: $todayPath) {
                    CoachTodayScreen(model: today) { athleteUserID, name in
                        todayPath.append(athlete(athleteUserID, name: name))
                        Task { await today.opened(athleteUserID) }
                    }
                    .toolbar { profileItem }
                    .navigationDestination(for: CoachAthlete.self) { AthleteRoomScreen(app: app, athlete: $0) }
                }
            }
            Tab(String(localized: L10n.Companion.Coach.tabAthletes), systemImage: "person.2", value: CoachTab.athletes)
            {
                NavigationStack(path: $athletesPath) {
                    CoachAthletesScreen(roster: roster) { row in
                        athletesPath.append(
                            CoachAthlete(
                                userID: row.userID, name: row.name, groupIDs: row.groups.map(\.id),
                                unreadGroupID: unread.groupID(of: row.userID)))
                        // Opening an athlete acts on their item of the brief, whichever tab it came from.
                        Task { await today.opened(row.userID) }
                    }
                    .toolbar { profileItem }
                    .navigationDestination(for: CoachAthlete.self) { AthleteRoomScreen(app: app, athlete: $0) }
                }
            }
            // The server's count of athletes whose room words the coach has not read; 0 shows none.
            .badge(unread.badge)
            .accessibilityValue(L10n.Companion.Coach.Athletes.unread(count: unread.badge), isEnabled: unread.badge > 0)
        }
        .task { await today.load() }
        .onAppear { app.showCoachToday(today) }
        .onDisappear { app.hideCoachToday(today) }
        // A task SwiftUI owns, so a read in flight is cancelled with the shell (a sign-out).
        .task(id: unreadReads) { await unread.load() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else {
                return
            }
            Task { await today.load() }
            unreadReads += 1
        }
        // Coming back from an athlete's room reads the count again: reading the room moved the
        // coach's read marker past the athlete's words, which the server no longer counts.
        .onChange(of: todayPath.isEmpty) { _, isEmpty in
            if isEmpty {
                unreadReads += 1
            }
        }
        .onChange(of: athletesPath.isEmpty) { _, isEmpty in
            if isEmpty {
                unreadReads += 1
            }
        }
        // From the first value too: a decision push tapped before this shell existed.
        .onChange(of: app.destination, initial: true) { _, wanted in
            guard let wanted else {
                return
            }
            app.destination = nil
            switch wanted {
            case .coachToday:
                sheets.withdrawRequests()
                todayPath = []
                tab = .today
                // The digest the push announced may be newer than the one on screen.
                Task { await today.load() }
            case .thread:
                // This shell lists no conversation of its own: an athlete's room is reached from
                // Athlètes, whose badge counts the rooms with words the coach has not read.
                sheets.withdrawRequests()
                athletesPath = []
                tab = .athletes
                unreadReads += 1
            case .connect(let cardKey):
                // A coach's own data sources are in Settings too, so a connect link runs here as
                // it does for an athlete.
                sheets.replaceRequests(with: .reconnect(ConnectRequest(link: cardKey)))
            case .checkIn, .home:
                // A coach's account has no check-in of its own to answer here.
                break
            }
        }
        .rootSheets($sheets, user: user, app: app) { sheet, close in
            Self.sheet(sheet, app: app, user: user, close: close)
        }
    }

    /// What the coach's screens present for a requested sheet: Settings, and the data sources a
    /// connect link opens.
    @ViewBuilder static func sheet(
        _ sheet: ShellSheet, app: AppModel, user: UserInfo, close: @escaping () -> Void
    ) -> some View {
        switch sheet {
        case .settings:
            ShellSettingsSheet(app: app, email: user.email, dismiss: close)
        case .reconnect(let request):
            ReconnectSheet(app: app, request: request, dismiss: close)
        case .today, .checkIn:
            EmptyView()
        }
    }

    /// The athlete a row of the digest names, with their groups when the roster read so far lists
    /// them, and the room the unread count names for them.
    private func athlete(_ athleteUserID: String, name: String) -> CoachAthlete {
        let groups = roster.roster.value?.athletes.first { $0.userID == athleteUserID }?.groups.map(\.id) ?? []
        return CoachAthlete(
            userID: athleteUserID, name: name, groupIDs: groups, unreadGroupID: unread.groupID(of: athleteUserID))
    }

    /// The avatar at the leading edge of each tab's root, which opens profile and settings.
    @ToolbarContentBuilder private var profileItem: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            ProfileAvatarButton(name: user.displayName, email: user.email, label: L10n.Companion.Coach.openProfile) {
                sheets.request(.settings)
            }
        }
    }
}
