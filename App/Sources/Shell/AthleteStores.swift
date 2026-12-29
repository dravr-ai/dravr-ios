// ABOUTME: What a person's own training is read through in either shell: Today, the plan, the check-in, their groups and data sources.
// ABOUTME: The athlete's shell and the coach's page « Moi » hold one each and read it the same way, so neither copies the other.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrChat
import DravrDesign
import DravrPlan
import SwiftUI

/// The stores behind a person's own training, made once by the shell that holds them.
struct AthleteStores {
    let today: TodayStore
    let plan: PlanStore
    /// Their edits to that plan.
    let edits: OwnPlanModel
    let checkIn: CheckInStore
    let groups: MemberGroupsModel
    let sources: DataSourcesModel

    /// Makes the stores of `user`.
    init(app: AppModel, user: UserInfo) {
        today = app.makeTodayStore()
        plan = app.makePlanStore()
        edits = app.makeOwnPlanModel()
        checkIn = app.makeCheckInStore(userID: user.id)
        groups = app.makeMemberGroupsModel()
        sources = app.makeDataSourcesModel()
    }

    /// Who a check-in answer goes to: the coach of the first group `viewerID` is coached in, and the
    /// agent of their own thread, which the answer's card lands in. That agent speaks as the product
    /// there (``AgentNaming``), so the answer goes to the product's name, whichever specialist reads it.
    func recipients(viewerID: String) -> CheckInRecipients {
        CheckInRecipients(
            coach: groups.groups.value?.coached(viewerID: viewerID).first?.coach,
            agent: String(localized: "brand.name"))
    }

    /// The human coach a check-in answer tells at once, as the check-in sheet names them; `nil`
    /// for a person with none.
    var checkInCoach: String? {
        recipients(viewerID: checkIn.userID).coach
    }
}

/// Reads a person's own training while it is on screen: at first, when the day changes, when the
/// network returns and when the app does. It also makes their check-in the one a notification's
/// actions answer through.
///
/// A view of its own, drawing nothing, so a shell whose person may not train (a coach) holds it or
/// leaves it out without redrawing the screens over it.
struct AthleteReads: View {
    let stores: AthleteStores
    let app: AppModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let today = stores.today
        let checkIn = stores.checkIn
        Color.clear
            .accessibilityHidden(true)
            .onAppear { app.showCheckIn(checkIn) }
            .onDisappear { app.hideCheckIn(checkIn) }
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
            .task { await stores.groups.load() }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else {
                    return
                }
                Task { await today.refresh() }
                Task { await checkIn.load() }
            }
    }
}

extension View {
    /// Gives this thread its owner's actions: « Modifier » on a check-in card and the coach its
    /// lines name, and a plan card's later weeks, which opens the Week view on them, when they have
    /// a check-in (they train), and a reply's reconnect, which opens the data sources on the card it
    /// names.
    func ownThreadActions(
        _ stores: AthleteStores, hasCheckIn: Bool, sheets: Binding<RootSheets<ShellSheet>>
    ) -> some View {
        modifier(OwnThreadActions(stores: stores, hasCheckIn: hasCheckIn, sheets: sheets))
    }
}

private struct OwnThreadActions: ViewModifier {
    let stores: AthleteStores
    let hasCheckIn: Bool
    @Binding var sheets: RootSheets<ShellSheet>
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .environment(hasCheckIn ? stores.checkIn : nil)
            .environment(\.checkInCoach, hasCheckIn ? stores.checkInCoach : nil)
            .environment(\.editCheckIn, EditCheckInAction { sheets.request(.checkIn) })
            .environment(\.readerReconnect, ReconnectAction { prompt in Task { await reconnect(prompt) } })
            .environment(\.readerOpenPlanWeek, hasCheckIn ? openWeek : OpenPlanWeekAction())
            .task { await stores.sources.load() }
    }

    /// Opens the Today sheet on its Week view, at the week starting on the Monday a plan card names.
    private var openWeek: OpenPlanWeekAction {
        OpenPlanWeekAction { monday in sheets.request(.week(monday)) }
    }

    /// Opens a reply's reconnect in the app, in the order Settings runs a connect, when the freshly
    /// read cards know the provider and the card asks for it; the link the server sent otherwise,
    /// whose hosted page runs the connect for a provider this build does not know.
    private func reconnect(_ prompt: ReconnectPrompt) async {
        let sources = stores.sources
        await sources.load()
        if let row = SourceRow.reconnecting(slug: prompt.provider, in: sources.cards.value ?? []) {
            sheets.request(.reconnect(ConnectRequest(reconnecting: row.id)))
        } else if let url = URL(string: prompt.url) {
            openURL(url)
        }
    }
}
