// ABOUTME: The app model's side of notifications: the categories, a tapped notification or action, and the APNs device.
// ABOUTME: Wires the package handlers to the system; what each answer means is decided in DravrChat and DravrAccount.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrChat
import DravrStrings
import Foundation

extension AppModel {
    /// Hands the system what it needs before it delivers anything: this model as the one that hears
    /// a tapped notification, and the categories with their actions (the check-in's four, the
    /// coach's « Valider » and « Garder »). Called once at launch.
    func activateNotifications() {
        let responder = NotificationResponder { [self] tap in
            await carryOut(tap)
        }
        self.responder = responder
        notifications.activate(
            responder: responder,
            categories: [
                CheckInNotification.category { CheckInWording.actionTitle($0) },
                CoachDecisionNotification.category { CoachWording.notificationAction($0) },
            ])
    }

    /// Carries out what the person did on a notification.
    ///
    /// A tap on the notification itself opens where it points. A check-in answer goes through the
    /// shell's check-in when one is on screen and through the outbox when the system launched the
    /// app only for the action; a coach's decision goes to the server once. What could not be done
    /// is said in a notice of the app's own.
    ///
    /// The athlete is read from the stored session, which a launch with no screen has not
    /// restored: ``SessionManager/restoredUser()``.
    func carryOut(_ tap: NotificationTap) async {
        switch tap.choice {
        case .open:
            destination = tap.destination
        case .dismiss:
            return
        case .button:
            if tap.category == CheckInNotification.categoryIdentifier {
                await answerCheckIn(tap)
            } else if tap.category == CoachDecisionNotification.categoryIdentifier {
                let result = await CoachDecisionActionHandler(session: manager).handle(tap)
                if result != .ignored {
                    await liveCoachToday?.load()
                }
                if let notice = CoachWording.notice(result) {
                    await notifications.notify(notice)
                }
            }
        }
    }

    private func answerCheckIn(_ tap: NotificationTap) async {
        let outbox = checkInOutbox
        let store = liveCheckIn
        let handler = CheckInActionHandler(
            actor: { [manager] in await CheckInActor.of(manager) },
            submit: { answer, user, day in
                if let store, store.userID == user {
                    return await store.submit(answer, forDate: day)
                }
                return await outbox.submit(answer, editing: nil, userID: user, forDate: day)
            })
        let result = await handler.handle(tap)
        if case .opensSheet = result {
            destination = .checkIn
        }
        if let notice = CheckInWording.notice(result) {
            await notifications.notify(notice)
        }
    }

    /// Makes `store` the check-in the notification actions answer through.
    func showCheckIn(_ store: CheckInStore) {
        liveCheckIn = store
    }

    /// Stops answering through `store`, unless a newer shell has made its own the one already: a
    /// shell that leaves can disappear after the next one appeared.
    func hideCheckIn(_ store: CheckInStore) {
        if liveCheckIn === store {
            liveCheckIn = nil
        }
    }

    /// Makes `model` the Aujourd'hui a decision push's action reads again.
    func showCoachToday(_ model: CoachTodayModel) {
        liveCoachToday = model
    }

    /// Stops reading `model` again, unless a newer shell's is the one already, as ``hideCheckIn(_:)``.
    func hideCoachToday(_ model: CoachTodayModel) {
        if liveCoachToday === model {
            liveCoachToday = nil
        }
    }

    /// Opens what a link of the app's own scheme names; anything else is not ours.
    func open(_ url: URL) {
        if CheckInLink.matches(url) {
            destination = .checkIn
        } else if let request = ConnectLink.request(of: url) {
            switch request {
            case .signIn(let target):
                destination = .connect(cardKey: target.cardKey)
            case .notOffered:
                destination = .connect(cardKey: nil)
            }
        }
    }

    /// Asks the system for this install's device token, which comes back through
    /// ``receivePushToken(_:)``. Called when an active account's shell appears and whenever the app
    /// returns to the foreground with one, so the server always holds the current token, account
    /// and alert permission.
    func registerForPush() {
        let registration = pushRegistration
        let remote = remote
        // The registration learns a token is wanted before the system is asked, so a sign-out in
        // between leaves the token that answers unregistered.
        Task {
            await registration.expectToken()
            remote.register()
        }
    }

    /// Registers the token the system just issued for the signed-in account.
    func receivePushToken(_ token: Data) {
        let registration = pushRegistration
        Task { await registration.receive(token: token) }
    }
}
