// ABOUTME: Profile and settings, behind the avatar: the profile, data sources, what Dravr sends first, the coach, the legal documents, the account.
// ABOUTME: A system form in a sheet; each row pushes its own screen, and signing out asks once before it ends the session.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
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
/// makes its stores once.
struct SettingsScreen: View {
    let email: String
    let version: String
    let signOut: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        SettingsList(app: app, email: email, version: version, signOut: signOut)
    }
}

/// The settings list and the screens it pushes.
private struct SettingsList: View {
    let app: AppModel
    let email: String
    let version: String
    let signOut: () -> Void
    @State private var profile: ProfileModel
    @State private var checkIn: CheckInModel
    @State private var brief: CoachBriefModel
    @State private var groups: MemberGroupsModel
    @State private var isConfirmingSignOut = false
    /// Whether the health check is on screen: once a coach says they train, or opens it themselves.
    @State private var isCheckingHealth = false
    @Environment(\.dismiss) private var dismiss

    init(app: AppModel, email: String, version: String, signOut: @escaping () -> Void) {
        self.app = app
        self.email = email
        self.version = version
        self.signOut = signOut
        _profile = State(initialValue: app.makeProfileModel())
        _checkIn = State(initialValue: app.makeCheckInModel())
        _brief = State(initialValue: app.makeCoachBriefModel())
        _groups = State(initialValue: app.makeMemberGroupsModel())
    }

    var body: some View {
        NavigationStack {
            Form {
                profileSection
                trainingSection
                routinesSection
                coachSection
                languageSection
                LegalSection()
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
            .sheet(isPresented: $isCheckingHealth) {
                HealthCheckSheet(app: app) { stored in
                    isCheckingHealth = false
                    if stored {
                        Task { await profile.load() }
                    }
                }
            }
            .task { await profile.load() }
            .task { await checkIn.load() }
            .task { await brief.load() }
            .task { await groups.load() }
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

    /// A coach's own training. The account coaches by its access or by the role the person stated,
    /// which are the two the server takes the setting from.
    @ViewBuilder private var trainingSection: some View {
        if let status = profile.onboarding.value, user?.managesRoster == true || status.coachesOthers {
            TrainingSection(profile: profile, status: status) {
                app.trainingAnswers += 1
            } openHealthCheck: {
                isCheckingHealth = true
            }
        }
    }

    private var routinesSection: some View {
        Section {
            NavigationLink(value: SettingsRoute.sources) {
                SymbolRowLabel(
                    String(localized: L10n.Companion.Sources.settingsRow), symbol: "arrow.triangle.2.circlepath",
                    detail: profile.onboarding.value?.needsProviderConnection == true
                        ? String(localized: L10n.Shell.connectBannerTitle) : nil)
            }
            NavigationLink(value: SettingsRoute.notifications) {
                SymbolRowLabel(String(localized: L10n.NotifPrefs.title), symbol: "bell")
            }
            NavigationLink(value: SettingsRoute.checkIn) {
                SymbolRowLabel(
                    String(localized: L10n.Settings.checkIn), symbol: "sun.max",
                    value: checkIn.checkIn.value.flatMap { SettingsWording.name(of: CheckInChoice.selected($0)) }
                        .map { String(localized: $0) })
            }
            if let current = brief.brief.value {
                NavigationLink(value: SettingsRoute.brief) {
                    SymbolRowLabel(
                        String(localized: L10n.Routines.Settings.Name.morningBrief), symbol: "sunrise",
                        value: String(
                            localized: current.isActive
                                ? L10n.Routines.Settings.State.active : L10n.Routines.Settings.State.paused))
                }
            }
        }
    }

    /// One row per group whose human coach is someone else, in the server's order.
    @ViewBuilder private var coachSection: some View {
        let coached = user.flatMap { viewer in groups.groups.value?.coached(viewerID: viewer.id) } ?? []
        if !coached.isEmpty {
            Section {
                ForEach(coached, id: \.group.id) { group, coach in
                    NavigationLink(value: SettingsRoute.coach(group.id)) {
                        CoachRowLabel(coach: coach, group: group.name)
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
            CoachRelationshipDestination(app: app, groupID: groupID, viewerID: user?.id ?? "")
        case .deletion:
            AccountDeletionScreen(app: app)
        }
    }

    private func refresh() async {
        async let profileRead: Void = profile.load()
        async let checkInRead: Void = checkIn.load()
        async let briefRead: Void = brief.load()
        async let groupsRead: Void = groups.load()
        _ = await (profileRead, checkInRead, briefRead, groupsRead)
    }
}

/// The coach screen of one group: makes the group's relationship model once and reads it.
private struct CoachRelationshipDestination: View {
    let viewerID: String
    @State private var model: CoachRelationshipModel

    init(app: AppModel, groupID: String, viewerID: String) {
        self.viewerID = viewerID
        _model = State(initialValue: app.makeCoachRelationshipModel(groupID: groupID))
    }

    var body: some View {
        CoachRelationshipScreen(model: model, viewerID: viewerID)
            .task { await model.load() }
    }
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
