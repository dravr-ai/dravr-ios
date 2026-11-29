// ABOUTME: Profile and settings, behind the avatar: the profile, data sources, what Dravr sends first, the coach, the account.
// ABOUTME: A system form in a sheet; each row pushes its own screen, and signing out asks once before it ends the session.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrChat
import DravrDesign
import DravrStrings
import SwiftUI

/// The screens Settings pushes.
enum SettingsRoute: Hashable {
    /// The display name.
    case profile
    /// The provider cards.
    case sources
    /// The notification categories.
    case notifications
    /// The check-in cadence.
    case checkIn
    /// The coach's morning brief.
    case brief
    /// The human coach of one group, by its id.
    case coach(String)
    /// The account deletion.
    case deletion
}

/// Settings: it reads the app's wiring from the environment and hands it to the list, which
/// makes its stores once. `home` is the shell's own, so opening Settings reads no room again.
struct SettingsScreen: View {
    let home: HomeStore
    let email: String
    let version: String
    let signOut: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        SettingsList(app: app, home: home, email: email, version: version, signOut: signOut)
    }
}

/// The settings list and the screens it pushes.
private struct SettingsList: View {
    let app: AppModel
    let home: HomeStore
    let email: String
    let version: String
    let signOut: () -> Void
    @State private var profile: ProfileModel
    @State private var checkIn: CheckInModel
    @State private var brief: CoachBriefModel
    @State private var coaches: [CoachEntry] = []
    @State private var isConfirmingSignOut = false
    @Environment(\.dismiss) private var dismiss

    init(app: AppModel, home: HomeStore, email: String, version: String, signOut: @escaping () -> Void) {
        self.app = app
        self.home = home
        self.email = email
        self.version = version
        self.signOut = signOut
        _profile = State(initialValue: app.makeProfileModel())
        _checkIn = State(initialValue: app.makeCheckInModel())
        _brief = State(initialValue: app.makeCoachBriefModel())
    }

    var body: some View {
        NavigationStack {
            Form {
                profileSection
                routinesSection
                coachSection
                languageSection
                accountSection
            }
            .settingsForm()
            .navigationTitle(Text(L10n.Common.settings))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
            .navigationDestination(for: SettingsRoute.self, destination: destination)
            .confirmationDialog(
                Text(L10n.Companion.Session.signOutConfirm), isPresented: $isConfirmingSignOut,
                titleVisibility: .visible
            ) {
                Button(role: .destructive, action: signOut) {
                    Text(L10n.Account.signOut)
                }
            }
            .task { await profile.load() }
            .task { await checkIn.load() }
            .task { await brief.load() }
            .task(id: home.state) { await loadCoaches() }
            .refreshable { await refresh() }
        }
        .tint(BorealTokens.Colors.primary)
    }

    /// The signed-in user as the session publishes it, which a rename republishes.
    private var user: UserInfo? {
        app.session.state.user
    }

    private var profileSection: some View {
        Section {
            NavigationLink(value: SettingsRoute.profile) {
                ProfileRow(name: user?.displayName, email: user?.email ?? email)
            }
        }
    }

    private var routinesSection: some View {
        Section {
            NavigationLink(value: SettingsRoute.sources) {
                SettingsRowLabel(
                    L10n.Companion.Sources.settingsRow, symbol: "arrow.triangle.2.circlepath",
                    detail: profile.onboarding.value?.needsProviderConnection == true
                        ? L10n.Shell.connectBannerTitle : nil)
            }
            NavigationLink(value: SettingsRoute.notifications) {
                SettingsRowLabel(L10n.NotifPrefs.title, symbol: "bell")
            }
            NavigationLink(value: SettingsRoute.checkIn) {
                SettingsRowLabel(
                    L10n.Settings.checkIn, symbol: "sun.max",
                    value: checkIn.checkIn.value.flatMap { SettingsWording.name(of: CheckInChoice.selected($0)) })
            }
            if let current = brief.brief.value {
                NavigationLink(value: SettingsRoute.brief) {
                    SettingsRowLabel(
                        L10n.Routines.Settings.Name.morningBrief, symbol: "sunrise",
                        value: current.isActive
                            ? L10n.Routines.Settings.State.active : L10n.Routines.Settings.State.paused)
                }
            }
        }
    }

    @ViewBuilder private var coachSection: some View {
        let named = coaches.compactMap { entry in
            user.flatMap { entry.model.relationship.value?.coachName(viewerID: $0.id) }.map { (entry, $0) }
        }
        if !named.isEmpty {
            Section {
                ForEach(named, id: \.0.id) { entry, coach in
                    NavigationLink(value: SettingsRoute.coach(entry.id)) {
                        CoachRowLabel(coach: coach, group: entry.model.relationship.value?.group.name)
                    }
                }
            }
        }
    }

    private var languageSection: some View {
        Section {
            Text(L10n.Companion.Settings.languageHint)
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
        } header: {
            SectionHeader(String(localized: L10n.Settings.language))
        }
    }

    private var accountSection: some View {
        Section {
            NavigationLink(value: SettingsRoute.deletion) {
                Text(L10n.AccountDeletion.action)
                    .borealText(.body)
                    .foregroundStyle(BorealTokens.Colors.error)
            }
            Button(role: .destructive) {
                isConfirmingSignOut = true
            } label: {
                Text(L10n.Account.signOut)
                    .borealText(.body)
                    .foregroundStyle(BorealTokens.Colors.error)
            }
            .accessibilityHint(Text(L10n.Account.signOutHint))
        } header: {
            SectionHeader(String(localized: L10n.Settings.account))
        } footer: {
            if !version.isEmpty {
                Text(L10n.Companion.Settings.version(version: version))
                    .borealText(.caption)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
            }
        }
    }

    @ViewBuilder private func destination(_ route: SettingsRoute) -> some View {
        switch route {
        case .profile:
            ProfileNameScreen(profile: profile, current: user?.displayName ?? "")
        case .sources:
            DataSourcesScreen(app: app)
        case .notifications:
            NotificationsScreen(app: app)
        case .checkIn:
            CheckInScreen(model: checkIn)
        case .brief:
            BriefScreen(model: brief)
        case .coach(let groupID):
            if let entry = coaches.first(where: { $0.id == groupID }) {
                CoachRelationshipScreen(model: entry.model, viewerID: user?.id ?? "")
            }
        case .deletion:
            AccountDeletionScreen(app: app)
        }
    }

    /// Rebuilds the coach rows from the rooms the shell read, keeping the model of a group still
    /// listed, then reads each group's coach relationship.
    /// LIMITATION(registre#1890): `loadCoaches` finds a group only through the member's room row,
    /// which the server files on the room's first open; no route lists the groups a member is in.
    private func loadCoaches() async {
        guard case .loaded(let layout) = home.state else {
            return
        }
        var seen = Set<String>()
        let groupIDs = layout.rooms.compactMap(\.groupID).filter { seen.insert($0).inserted }
        coaches = groupIDs.map { id in
            coaches.first { $0.id == id } ?? CoachEntry(id: id, model: app.makeCoachRelationshipModel(groupID: id))
        }
        for entry in coaches {
            await entry.model.load()
        }
    }

    private func refresh() async {
        async let profileRead: Void = profile.load()
        async let checkInRead: Void = checkIn.load()
        async let briefRead: Void = brief.load()
        _ = await (profileRead, checkInRead, briefRead)
        await home.refresh()
        await loadCoaches()
    }
}

/// One room's coach relationship, kept by the list so the screen it pushes reads the same model.
private struct CoachEntry: Identifiable {
    /// The group's id.
    let id: String
    let model: CoachRelationshipModel
}

#if DEBUG
    #Preview("Profile row") {
        Form {
            ProfileRow(name: "Léa Tremblay", email: "athlete@example.invalid")
            CoachRowLabel(coach: "Marc", group: "Tri — longue distance")
        }
        .settingsForm()
    }
#endif
