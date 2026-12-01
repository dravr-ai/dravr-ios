// ABOUTME: The check-in notification's four actions, and what tapping each does: answer in the background or open the app.
// ABOUTME: The action ids are the answer's wire spelling, as the session-sync question's button ids are.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import UserNotifications

/// The check-in notification's category and its actions.
public enum CheckInNotification {
    /// The `category` an APNs payload (or a local request) names to carry the four actions.
    public static let categoryIdentifier = "check_in"

    /// One action of the notification, in the order the system shows them. The first is the one a
    /// Watch's double tap sends.
    public enum Action: String, CaseIterable, Sendable {
        /// « Le plan me va ».
        case planOk = "plan_ok"
        /// « Fatigue : allège un peu ».
        case fatigue
        /// « Douleur ou malade »: opens the app.
        case painOrIll = "pain_or_ill"
        /// « Je précise… »: opens the app on the form.
        case detailed

        /// The answer a tap gives; the form's is given from the sheet.
        public var kind: CheckInAnswerKind {
            switch self {
            case .planOk: .planOk
            case .fatigue: .fatigue
            case .painOrIll: .painOrIll
            case .detailed: .detailed
            }
        }

        /// Whether the action brings the app to the front: pain or illness is a conversation, and
        /// the form needs the screen.
        public var opensApp: Bool {
            self == .painOrIll || self == .detailed
        }
    }
}

extension CheckInNotification {
    /// The category that carries the four actions, each titled by `title`. The first action is
    /// the plan, which a Watch's double tap sends; the two that open the app say so to the system,
    /// the other two are answered by the app in the background, which the lock screen allows
    /// without unlocking.
    public static func category(title: (Action) -> String) -> UNNotificationCategory {
        UNNotificationCategory(
            identifier: categoryIdentifier,
            actions: Action.allCases.map { action in
                UNNotificationAction(
                    identifier: action.rawValue, title: title(action), options: action.opensApp ? [.foreground] : [])
            },
            intentIdentifiers: [],
            options: [])
    }
}

/// What a tapped action of the check-in notification leads to.
public struct CheckInActionHandler: Sendable {
    /// What the app does next.
    public enum Result: Equatable, Sendable {
        /// Answered in the background, the app stays where it is.
        case answered(CheckInOutcome)
        /// The app opens on the check-in sheet. `sent` is the answer already given on the way
        /// (« Douleur ou malade » tells the coach at once, then lets the athlete say more); `nil`
        /// when the form is all that was asked.
        case opensSheet(sent: CheckInOutcome?)
        /// Not the check-in's action, or nobody is signed in to answer for.
        case ignored
    }

    /// Gives an answer for the athlete whose id it is passed, and says how that ended.
    public typealias Submit = @Sendable (CheckInAnswer, String) async -> CheckInOutcome

    private let userID: @Sendable () async -> String?
    private let submit: Submit

    /// Creates the handler over how an answer is given and the signed-in athlete's id, which is
    /// awaited when an action arrives: a launch the system made for the action has no session
    /// loaded yet, so the id may take the time the store needs to be read.
    public init(userID: @escaping @Sendable () async -> String?, submit: @escaping Submit) {
        self.userID = userID
        self.submit = submit
    }

    /// Creates the handler that gives the answer through `outbox`, as a launch with no screen
    /// does: there is no store of the check-in then to hand it to.
    public init(outbox: CheckInOutbox, userID: @escaping @Sendable () async -> String?) {
        self.init(userID: userID) { answer, user in
            await outbox.submit(answer, editing: nil, userID: user)
        }
    }

    /// Carries out the action `actionIdentifier` of a notification of `categoryIdentifier`.
    public func handle(categoryIdentifier: String, actionIdentifier: String) async -> Result {
        guard categoryIdentifier == CheckInNotification.categoryIdentifier,
            let action = CheckInNotification.Action(rawValue: actionIdentifier),
            let user = await userID()
        else {
            return .ignored
        }
        guard action != .detailed, let answer = try? CheckInAnswer.tap(action.kind) else {
            return .opensSheet(sent: nil)
        }
        let outcome = await submit(answer, user)
        return action.opensApp ? .opensSheet(sent: outcome) : .answered(outcome)
    }
}
