// ABOUTME: The app's wiring: the session over the configured server, and the stores every screen of the shell reads.
// ABOUTME: Built once from the live boundaries at launch; screens receive it from the environment and ask it for their stores.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrChat
import DravrFoundation
import DravrPlan
import Foundation
import Observation

/// Owns the session and makes the stores the screens bind to.
///
/// It decides nothing: which screen shows is `AccountGate`'s answer (DravrAccount) and what home
/// is, `HomeStore`'s (DravrChat). A store is made by the view that holds it, in its `@State`, so
/// a signed-in person's stores are dropped with the view when they sign out and the next account
/// starts from fresh ones:
///
/// ```swift
/// @Environment(AppModel.self) private var app
/// ThreadScreen(store: app.makeThreadStore(for: address), ...)
/// ```
///
/// Every boundary is an initializer argument, so a test can build the model over doubles; the
/// app builds it with ``live(configuration:bundle:)``.
@Observable
final class AppModel {
    /// The session the root view renders from.
    let session: SessionModel
    /// The app's marketing version, as Settings shows it.
    let version: String

    private let manager: SessionManager
    private let chat: any ChatService
    private let plans: any PlanReading

    /// Creates the model over its boundaries.
    ///
    /// - Parameters:
    ///   - session: the observable session over `manager`.
    ///   - manager: the owner of the tokens, which every store's requests go through.
    ///   - chat: the chat routes.
    ///   - plans: the plan reads.
    ///   - version: the version Settings shows.
    init(
        session: SessionModel, manager: SessionManager, chat: any ChatService, plans: any PlanReading, version: String
    ) {
        self.session = session
        self.manager = manager
        self.chat = chat
        self.plans = plans
        self.version = version
    }

    /// The model over the live boundaries: `URLSession`, the Keychain, App Attest, and the
    /// languages the device and `bundle` prefer.
    static func live(configuration: AppConfiguration, bundle: Bundle) -> AppModel {
        let locale = ClientLocale(
            preferredLanguages: Locale.preferredLanguages, appLanguage: bundle.preferredLocalizations.first)
        let client = APIClient(configuration: configuration, locale: locale, transport: URLSessionTransport())
        let store = KeychainStore()
        let manager = SessionManager(
            client: client, store: store,
            evidence: DeviceEvidenceProvider(service: DeviceCheckAppAttest(), store: store))
        return AppModel(
            session: SessionModel(session: manager, configuration: configuration, locale: locale),
            manager: manager,
            chat: LiveChatService(session: manager),
            plans: PlanClient(session: manager, locale: locale.uiLocale),
            version: bundle.object(forInfoDictionaryKey: versionKey) as? String ?? "")
    }

    /// The Info.plist key of the marketing version, which `MARKETING_VERSION` fills.
    private static let versionKey = "CFBundleShortVersionString"

    /// A store of the signed-in person's home: their threads, and so the shell's root.
    func makeHomeStore() -> HomeStore {
        HomeStore(service: chat)
    }

    /// A store of the signed-in person's plan, read by the Today strip and the Today sheet.
    func makePlanStore() -> PlanStore {
        PlanStore(reader: plans)
    }

    /// A store of one thread.
    func makeThreadStore(for address: ThreadAddress) -> ThreadStore {
        ThreadStore(conversationID: address.conversationID, groupID: address.groupID, service: chat)
    }

    /// The group behind one room, which the room's header and rows name its coach and agent from.
    func makeRoomGroupModel(groupID: String) -> RoomGroupModel {
        RoomGroupModel(session: manager, groupID: groupID)
    }

    /// The "check again" of the waiting screen.
    func makeStandingCheck() -> StandingCheckModel {
        StandingCheckModel(session: manager)
    }

    /// The account's onboarding facts and the writes that change its profile, for Settings.
    func makeProfileModel() -> ProfileModel {
        ProfileModel(session: manager)
    }

    /// The provider cards and the connects this app runs, for Settings' data sources.
    func makeDataSourcesModel() -> DataSourcesModel {
        DataSourcesModel(session: manager)
    }

    /// The notification preferences, for Settings.
    func makeNotificationPreferencesModel() -> NotificationPreferencesModel {
        NotificationPreferencesModel(session: manager)
    }

    /// The check-in routine, for Settings.
    func makeCheckInModel() -> CheckInModel {
        CheckInModel(session: manager)
    }

    /// The coach's morning brief, for Settings; a person who coaches no one is refused its read.
    func makeCoachBriefModel() -> CoachBriefModel {
        CoachBriefModel(session: manager)
    }

    /// The groups the person is a live member of, which Settings lists their coaches from.
    func makeMemberGroupsModel() -> MemberGroupsModel {
        MemberGroupsModel(session: manager)
    }

    /// The human-coach relationship of one group, for Settings.
    func makeCoachRelationshipModel(groupID: String) -> CoachRelationshipModel {
        CoachRelationshipModel(session: manager, groupID: groupID)
    }

    /// The account deletion, for Settings.
    func makeAccountDeletionModel() -> AccountDeletionModel {
        AccountDeletionModel(session: manager)
    }
}
