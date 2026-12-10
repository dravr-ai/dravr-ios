// ABOUTME: The check-in notification's four actions, and what tapping each does: answer in the background or open the app.
// ABOUTME: The action ids are the answer's wire spelling, as the session-sync question's button ids are.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI
public import DravrPlan
public import UserNotifications

/// The check-in notification's category and its actions.
public enum CheckInNotification {
    /// The `category` an APNs payload (or a local request) names to carry the four actions.
    public static let categoryIdentifier = NotificationTap.Category.checkIn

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

/// Who a check-in action is answered for, read when the action arrives.
public enum CheckInActor: Equatable, Sendable {
    /// The signed-in athlete, by id.
    case athlete(String)
    /// The session cannot be read: the phone has not been unlocked since it restarted, so the
    /// Keychain is closed and nobody can be answered for.
    case storageUnavailable
    /// Nobody is signed in.
    case nobody
}

extension CheckInActor {
    /// Who `session` answers for now, read from the stored session, which a launch the system made
    /// for an action has not restored yet (``SessionManager/restoredUser()``).
    public static func of(_ session: SessionManager) async -> CheckInActor {
        if let user = await session.restoredUser() {
            return .athlete(user.id)
        }
        return await session.state == .signedOut(.storageUnavailable) ? .storageUnavailable : .nobody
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
        /// when the form (« Je précise… ») is all that was tapped.
        case opensSheet(sent: CheckInOutcome?)
        /// Nothing was sent: the phone has not been unlocked since it restarted, so the session
        /// could not be read. The athlete is told to open the app.
        case storageUnavailable
        /// Not the check-in's action (a tap on the notification itself included), or nobody is
        /// signed in to answer for.
        case ignored
    }

    /// Gives an answer for the athlete whose id it is passed, for the day the push named, and
    /// says how that ended.
    public typealias Submit = @Sendable (CheckInAnswer, String, CivilDate?) async -> CheckInOutcome

    private let actor: @Sendable () async -> CheckInActor
    private let submit: Submit

    /// Creates the handler over how an answer is given and who it is given for, which is awaited
    /// when an action arrives: a launch the system made for the action has no session loaded yet,
    /// so reading it may take the time the store needs.
    public init(actor: @escaping @Sendable () async -> CheckInActor, submit: @escaping Submit) {
        self.actor = actor
        self.submit = submit
    }

    /// Creates the handler that gives the answer through `outbox`, as a launch with no screen
    /// does: there is no store of the check-in then to hand it to.
    public init(outbox: CheckInOutbox, actor: @escaping @Sendable () async -> CheckInActor) {
        self.init(actor: actor) { answer, user, day in
            await outbox.submit(answer, editing: nil, userID: user, forDate: day)
        }
    }

    /// Carries out `tap`, when it is the check-in's.
    ///
    /// Only the notification's actions are answered here. An answer goes with the day the push
    /// asked about (`dravr.check_in_date`), so one tapped after that day ended is refused by the
    /// server rather than taken as today's.
    public func handle(_ tap: NotificationTap) async -> Result {
        guard tap.category == CheckInNotification.categoryIdentifier else {
            return .ignored
        }
        let action: CheckInNotification.Action
        switch tap.choice {
        case .open, .dismiss:
            // A tap on the notification opens where it points (`NotificationTap.destination`),
            // which the app follows for every push alike; nothing is answered.
            return .ignored
        case .button(let identifier):
            guard let known = CheckInNotification.Action(rawValue: identifier) else {
                return .ignored
            }
            action = known
        }
        guard action != .detailed, let answer = try? CheckInAnswer.tap(action.kind) else {
            return .opensSheet(sent: nil)
        }
        let user: String
        switch await actor() {
        case .athlete(let id): user = id
        case .storageUnavailable: return .storageUnavailable
        case .nobody: return .ignored
        }
        var day: CivilDate?
        if let named = tap.routing?.checkInDate {
            // A day the push named but this build cannot read is not taken as today's: answering
            // it as today is exactly what `for_date` exists to prevent.
            guard let parsed = CivilDate(named) else {
                return .ignored
            }
            day = parsed
        }
        let outcome = await submit(answer, user, day)
        return action.opensApp ? .opensSheet(sent: outcome) : .answered(outcome)
    }
}
