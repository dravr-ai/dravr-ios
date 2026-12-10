// ABOUTME: The coach's decision notification: « Valider » and « Garder » on the one proposal a digest push names.
// ABOUTME: Each answers in the background behind the device's authentication, on the proposal version the push named.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import UserNotifications

/// The coach's decision category and its two actions.
///
/// The server attaches it to a morning digest push only when exactly one proposal waits, with the
/// athlete and the proposal's version as routing fields; the push's words stay the count, never
/// the athlete's name. Each action is answered in the background, behind Face ID or the passcode,
/// so the device is unlocked (and its Keychain readable) when the call is made.
public enum CoachDecisionNotification {
    /// The `category` an APNs payload names to carry the two actions.
    public static let categoryIdentifier = NotificationTap.Category.coachDecision

    /// The category with « Valider » (`validate`) and « Garder » (`keep`), each titled by `title`.
    /// The action ids are the decision's wire spelling.
    public static func category(title: (DigestCall) -> String) -> UNNotificationCategory {
        UNNotificationCategory(
            identifier: categoryIdentifier,
            actions: [DigestCall.validate, .keep].map { call in
                UNNotificationAction(identifier: call.rawValue, title: title(call), options: [.authenticationRequired])
            },
            intentIdentifiers: [],
            options: [])
    }
}

/// What a tapped « Valider » or « Garder » of a decision push leads to.
///
/// The call goes straight to the server with the version the push named, so a proposal the coach
/// saved again since is refused rather than decided unseen, and one decided elsewhere is the
/// server's own `404 nothing_pending`. What the coach is told afterwards can sit on the lock
/// screen, so no result carries the athlete's name. Nothing is retried or sent later: a decision is
/// the coach's, made once.
public struct CoachDecisionActionHandler: Sendable {
    /// What became of the call, for the notice the app posts.
    public enum Result: Equatable, Sendable {
        /// The server applied the call.
        case decided(DigestCall)
        /// The proposal changed since the push, or the athlete's plan moved under it: nothing was
        /// decided, and the coach decides in the app.
        case conflict
        /// The coach may no longer act for the athlete.
        case notCoached
        /// The call did not reach the server, or the server failed it; the coach decides in the app.
        case failed
        /// Nothing waits on the coach for the athlete any more: decided elsewhere, or past its hour.
        case nothingPending
        /// Not a decision action, or a push without the athlete or the proposal version it is about.
        case ignored
    }

    private let endpoints: CoachDeskEndpoints

    /// Creates the handler over the signed-in session.
    public init(session: SessionManager) {
        endpoints = CoachDeskEndpoints(session: session)
    }

    /// Carries out `tap`, when it is a decision action.
    public func handle(_ tap: NotificationTap) async -> Result {
        guard tap.category == CoachDecisionNotification.categoryIdentifier,
            let button = tap.button, let call = DigestCall(rawValue: button),
            let athleteUserID = tap.routing?.athleteUserID,
            // Without the version the push named, the call would decide whatever waits now,
            // which the coach never saw from this notification.
            let proposal = tap.routing?.proposal, !proposal.isEmpty
        else {
            return .ignored
        }
        do {
            _ = try await endpoints.decide(call, for: athleteUserID, proposal: proposal)
            return .decided(call)
        } catch {
            switch CoachTodayModel.refusal(of: error) {
            case .conflict: return .conflict
            case .nothingPending: return .nothingPending
            case .notCoached: return .notCoached
            case .other: return .failed
            }
        }
    }
}
