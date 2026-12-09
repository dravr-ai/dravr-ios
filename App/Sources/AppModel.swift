// ABOUTME: The app's wiring: the session over the configured server, and the stores every screen of the shell reads.
// ABOUTME: Built once from the live boundaries at launch; screens receive it from the environment and ask it for their stores.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrChat
import DravrDesign
import DravrFoundation
import DravrPlan
import Foundation
import Observation
import UserNotifications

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

    /// Set when the person asked for the check-in (a notification action, a link): the shell
    /// opens its sheet and clears it.
    var wantsCheckIn = false
    /// The system's notification center, which asks for the person's permission.
    let notifications: any NotificationCentering
    /// What the check-in sheet and the lock-screen actions send through.
    let networkPath: any NetworkPathWatching

    private let manager: SessionManager
    private let uiLocale: String?
    private let chat: any ChatService
    private let plans: any PlanReading
    private let drafts: any PlanDrafting
    private let checkIn: any CheckInService
    private let checkInOutbox: CheckInOutbox
    /// The check-in of the shell on screen, which a notification action answers through so the
    /// thread shows the answer at once. Weak: the shell owns it, and none exists before sign-in.
    @ObservationIgnored private weak var liveCheckIn: CheckInStore?
    /// Kept: the system holds its delegate weakly.
    private var responder: NotificationResponder?

    /// Creates the model over its boundaries.
    ///
    /// - Parameters:
    ///   - session: the observable session over `manager`.
    ///   - manager: the owner of the tokens, which every store's requests go through.
    ///   - chat: the chat routes.
    ///   - plans: the plan reads.
    ///   - drafts: a coach's draft of an athlete's plan: read and publish.
    ///   - checkIn: the check-in routes.
    ///   - checkInStorage: where an answer that has not reached the server waits.
    ///   - notifications: the system's notification center.
    ///   - networkPath: the device's network path.
    ///   - version: the version Settings shows.
    ///   - uiLocale: the language the app is displayed in, which an acceptance of the Terms records.
    init(
        session: SessionModel, manager: SessionManager, chat: any ChatService, plans: any PlanReading,
        drafts: any PlanDrafting, checkIn: any CheckInService, checkInStorage: any CheckInOutboxStorage,
        notifications: any NotificationCentering, networkPath: any NetworkPathWatching, version: String,
        uiLocale: String?
    ) {
        self.uiLocale = uiLocale
        self.session = session
        self.manager = manager
        self.chat = chat
        self.plans = plans
        self.drafts = drafts
        self.checkIn = checkIn
        self.checkInOutbox = CheckInOutbox(service: checkIn, storage: checkInStorage)
        self.notifications = notifications
        self.networkPath = networkPath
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
            drafts: PlanDraftClient(session: manager, locale: locale.uiLocale),
            checkIn: LiveCheckInService(session: manager),
            checkInStorage: FileCheckInOutboxStorage(url: checkInOutboxURL),
            notifications: SystemNotificationCenter(), networkPath: NWPathMonitorWatcher(),
            version: bundle.object(forInfoDictionaryKey: versionKey) as? String ?? "",
            uiLocale: locale.uiLocale)
    }

    /// The file the answer that has not reached the server is kept in.
    private static var checkInOutboxURL: URL {
        URL.applicationSupportDirectory.appending(path: "check-in-outbox.json")
    }

    /// Hands the system what it needs before it delivers anything: this model as the one that hears
    /// a tapped action, and the check-in's category with its four actions. Called once at launch.
    func activateNotifications() {
        let responder = NotificationResponder { [self] category, action in
            await carryOut(category: category, action: action)
        }
        self.responder = responder
        notifications.activate(
            responder: responder,
            categories: [CheckInNotification.category { CheckInWording.actionTitle($0) }])
    }

    /// Carries out a tapped action of a notification: a check-in answer goes through the shell's
    /// check-in when one is on screen and through the outbox when the system launched the app only
    /// for the action, and the ones that open the app ask the shell for the sheet.
    ///
    /// The athlete is read from the stored session, which a launch with no screen has not
    /// restored: ``SessionManager/restoredUser()``.
    func carryOut(category: String, action: String) async {
        let outbox = checkInOutbox
        let store = liveCheckIn
        let handler = CheckInActionHandler(
            userID: { [manager] in await manager.restoredUser()?.id },
            submit: { answer, user in
                if let store, store.userID == user {
                    return await store.submit(answer)
                }
                return await outbox.submit(answer, editing: nil, userID: user)
            })
        if case .opensSheet = await handler.handle(categoryIdentifier: category, actionIdentifier: action) {
            wantsCheckIn = true
        }
    }

    /// Makes `store` the check-in the notification actions answer through, or none when `nil`.
    func showCheckIn(_ store: CheckInStore?) {
        liveCheckIn = store
    }

    /// Opens what a link of the app's own scheme names; anything else is not ours.
    func open(_ url: URL) {
        if CheckInLink.matches(url) {
            wantsCheckIn = true
        }
    }

    /// The Info.plist key of the marketing version, which `MARKETING_VERSION` fills.
    private static let versionKey = "CFBundleShortVersionString"

    /// A store of the signed-in person's home: their threads, and so the shell's root, with the
    /// room opened in every group they are a member of and hold no room row in.
    func makeHomeStore() -> HomeStore {
        let groups = CoachEndpoints(session: manager)
        return HomeStore(service: chat) { () async throws(APIError) -> [String] in
            do throws(AccountError) {
                return try await groups.memberGroups().groups.map(\.id)
            } catch {
                // The shell holds a home only for an active account, whose reads are always sent;
                // one the route would not be sent for is in no group home can open.
                guard let sent = error.apiError else {
                    return []
                }
                throw sent
            }
        }
    }

    /// A store of the signed-in person's plan, read by the week of the Today sheet.
    func makePlanStore() -> PlanStore {
        PlanStore(reader: plans)
    }

    /// A store of the signed-in person's Today, read by the Today strip and the Today sheet.
    func makeTodayStore() -> TodayStore {
        TodayStore(reader: plans)
    }

    /// A store of one thread; `lane` is the coach's private lane in a room of one athlete.
    func makeThreadStore(for address: ThreadAddress, lane: PrivateLane? = nil) -> ThreadStore {
        ThreadStore(conversationID: address.conversationID, groupID: address.groupID, privateLane: lane, service: chat)
    }

    /// The coach's draft card in a private lane: the dates the draft changes, Proposer and Plus tard.
    func makePlanDraftModel() -> PlanDraftModel {
        PlanDraftModel(drafts: drafts)
    }

    /// The coach's roster, which also says whether the account coaches at all.
    func makeCoachRosterModel() -> CoachRosterModel {
        CoachRosterModel(session: manager)
    }

    /// The coach's morning digest and its Valider / Garder.
    func makeCoachTodayModel() -> CoachTodayModel {
        CoachTodayModel(session: manager)
    }

    /// The athletes whose room words the coach has not read: the Athlètes tab's badge.
    func makeCoachUnreadModel() -> CoachUnreadModel {
        CoachUnreadModel(session: manager)
    }

    /// The opening of one athlete's room or of the coach's own thread about them.
    func makeAthleteRoomModel(for athlete: CoachAthlete) -> AthleteRoomModel {
        AthleteRoomModel(
            athleteUserID: athlete.userID, athleteName: athlete.name, groupIDs: athlete.groupIDs,
            unreadGroupID: athlete.unreadGroupID, service: chat)
    }

    /// The group behind one room, which the room's header and rows name its coach and agent from.
    func makeRoomGroupModel(groupID: String) -> RoomGroupModel {
        RoomGroupModel(session: manager, groupID: groupID)
    }

    /// The check-in of the signed-in athlete `userID`: the day, and the answer waiting to be sent.
    func makeCheckInStore(userID: String) -> CheckInStore {
        CheckInStore(userID: userID, service: checkIn, outbox: checkInOutbox)
    }

    /// The "check again" of the waiting screen.
    func makeStandingCheck() -> StandingCheckModel {
        StandingCheckModel(session: manager)
    }

    /// The box and the write of the Terms and Privacy Policy accept screen.
    func makeLegalAcceptance() -> LegalAcceptanceModel {
        LegalAcceptanceModel(session: manager, locale: uiLocale)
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
