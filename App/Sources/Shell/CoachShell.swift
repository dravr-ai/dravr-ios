// ABOUTME: The coach's shell: « Aujourd'hui » and « Athlètes » on the system tab bar, each a stack opening an athlete's room.
// ABOUTME: Holds the digest and the roster; settings open from the avatar, as in the athlete's shell.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrDesign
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
    @State private var tab = CoachTab.today
    @State private var todayPath: [CoachAthlete] = []
    @State private var athletesPath: [CoachAthlete] = []
    @State private var showsSettings = false
    @Environment(\.scenePhase) private var scenePhase

    init(app: AppModel, user: UserInfo, roster: CoachRosterModel) {
        self.app = app
        self.user = user
        self.roster = roster
        _today = State(initialValue: app.makeCoachTodayModel())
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
                            CoachAthlete(userID: row.userID, name: row.name, groupIDs: row.groups.map(\.id)))
                        // Opening an athlete acts on their item of the brief, whichever tab it came from.
                        Task { await today.opened(row.userID) }
                    }
                    .toolbar { profileItem }
                    .navigationDestination(for: CoachAthlete.self) { AthleteRoomScreen(app: app, athlete: $0) }
                }
            }
        }
        .task { await today.load() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else {
                return
            }
            Task { await today.load() }
        }
        .sheet(isPresented: $showsSettings) {
            SettingsScreen(email: user.email, version: app.version) {
                showsSettings = false
                Task { await app.session.signOut() }
            }
        }
    }

    /// The athlete a row of the digest names, with their groups when the roster read so far lists them.
    private func athlete(_ athleteUserID: String, name: String) -> CoachAthlete {
        let groups = roster.roster.value?.athletes.first { $0.userID == athleteUserID }?.groups.map(\.id) ?? []
        return CoachAthlete(userID: athleteUserID, name: name, groupIDs: groups)
    }

    /// The avatar at the leading edge of each tab's root, which opens profile and settings.
    @ToolbarContentBuilder private var profileItem: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                showsSettings = true
            } label: {
                Text(verbatim: Initial.of(user.displayName.flatMap { $0.isEmpty ? nil : $0 } ?? user.email))
                    .borealText(.subheadline)
                    .fontWeight(BorealTokens.Weight.semibold)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
            .accessibilityLabel(Text(L10n.Companion.Coach.openProfile))
        }
    }
}
