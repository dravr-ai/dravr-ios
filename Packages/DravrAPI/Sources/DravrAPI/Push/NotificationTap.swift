// ABOUTME: What the person did on a delivered notification, with the routing fields a Dravr push carries under `dravr`.
// ABOUTME: Mirrors dravr-commere push.rs (v, notification_id) and the platform triggers (event, route, day, proposal).
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The routing fields of a Dravr push: one object under ``payloadKey`` beside `aps`, every value
/// a string.
///
/// The server sets `v`, `notification_id` and `event` on every push, the route keys `screen`,
/// `action` and `id` when the notification opens somewhere, `check_in_date` on the day's check-in
/// and `athlete_user_id` with `proposal` on a coach's digest that waits on one decision. Nothing
/// health-related is ever in it: a lock screen shows only `aps.alert`.
///
/// ```swift
/// if let routing = PushRouting(userInfo: response.notification.request.content.userInfo) {
///     log(routing.event)
/// }
/// ```
public struct PushRouting: Equatable, Sendable {
    /// The `userInfo` key the routing object sits under.
    public static let payloadKey = "dravr"
    /// The one version of the object this build reads. Another version is ignored whole, so a
    /// field whose meaning changed is never acted on.
    public static let supportedVersion = "1"

    /// The stored notification the push was made from.
    public let notificationID: String
    /// The event's wire name: `check_in`, `coach_digest`, `agent_message`, …
    public let event: String
    /// Where a tap opens, as the notification feed's own `data` names it: `coach`, `activity`, …
    public let screen: String?
    /// What the screen does with it: `chat` opens the conversation ``id`` names.
    public let action: String?
    /// The thing the screen opens: a conversation id for `chat`.
    public let id: String?
    /// The athlete's local day a check-in push asks about, `YYYY-MM-DD`: the answer's `for_date`.
    public let checkInDate: String?
    /// The athlete a coach's push is about: the one whose proposal a decision push waits on, or who
    /// changed their own plan.
    public let athleteUserID: String?
    /// The version of that proposal: the decision's `proposal`.
    public let proposal: String?

    /// The wire names of the fields.
    private enum Field {
        static let version = "v"
        static let notificationID = "notification_id"
        static let event = "event"
        static let screen = "screen"
        static let action = "action"
        static let id = "id"
        static let checkInDate = "check_in_date"
        static let athleteUserID = "athlete_user_id"
        static let proposal = "proposal"
    }

    /// Reads the routing fields of a delivered notification's `userInfo`, or `nil` when it carries
    /// none, an object of another version, or one without the fields every push sets.
    public init?(userInfo: [AnyHashable: Any]) {
        guard let object = userInfo[Self.payloadKey] as? [String: Any] else {
            return nil
        }
        // Every value is a string on the wire; anything else is not ours to read.
        self.init(fields: object.compactMapValues { $0 as? String })
    }

    /// Reads the routing fields from the object's string values, or `nil` as
    /// ``init(userInfo:)`` says.
    public init?(fields: [String: String]) {
        guard fields[Field.version] == Self.supportedVersion,
            let notificationID = fields[Field.notificationID], !notificationID.isEmpty,
            let event = fields[Field.event], !event.isEmpty
        else {
            return nil
        }
        self.notificationID = notificationID
        self.event = event
        screen = fields[Field.screen]
        action = fields[Field.action]
        id = fields[Field.id]
        checkInDate = fields[Field.checkInDate]
        athleteUserID = fields[Field.athleteUserID]
        proposal = fields[Field.proposal]
    }
}

/// One response of the person to a delivered notification: which category it was, what they
/// chose, and the routing fields the push carried.
///
/// The app's notification delegate builds it from the system's response; the handlers of each
/// category and the shell's routing read it.
public struct NotificationTap: Equatable, Sendable {
    /// What the person chose.
    public enum Choice: Equatable, Sendable {
        /// The notification itself, which opens the app.
        case open
        /// The system's dismiss, which only a category asking for it reports.
        case dismiss
        /// One of the category's buttons, by its identifier.
        case button(String)
    }

    /// The category the notification named (`aps.category`), empty when it named none.
    public let category: String
    /// What the person chose.
    public let choice: Choice
    /// The routing fields, `nil` for a notification that carries none this build reads.
    public let routing: PushRouting?

    /// Creates a tap.
    public init(category: String, choice: Choice, routing: PushRouting?) {
        self.category = category
        self.choice = choice
        self.routing = routing
    }

    /// The button the person chose, `nil` for a tap on the notification or a dismiss.
    public var button: String? {
        guard case .button(let identifier) = choice else {
            return nil
        }
        return identifier
    }

    /// Where tapping the notification itself opens the app.
    ///
    /// The category or the event decides first: the day's check-in and the coach's digest both
    /// name the conversation they landed in, but the check-in opens its sheet and the digest the
    /// coach's Aujourd'hui. A plan a human coach published is the person's own, whatever screen the
    /// push names for the web. Any other push that names a conversation opens it, and one about an
    /// athlete (their own change to their plan, a session their watch missed) opens them. Everything else
    /// (another screen, another version, no routing at all) opens the app where it is.
    public var destination: PushDestination {
        if category == Category.checkIn || routing?.event == Event.checkIn {
            return .checkIn
        }
        if category == Category.coachDecision || routing?.event == Event.coachDigest {
            return .coachToday
        }
        if routing?.event == Event.coachPlanPublished {
            return .ownPlan
        }
        if let routing, routing.action == Route.chatAction, let conversation = routing.id, !conversation.isEmpty {
            return .thread(conversationID: conversation)
        }
        if let athlete = routing?.athleteUserID, !athlete.isEmpty {
            return .athlete(userID: athlete)
        }
        return .home
    }

    /// The categories the app registers, as the server names them in `aps.category`.
    public enum Category {
        /// The day's check-in, with its four answers.
        public static let checkIn = "check_in"
        /// The coach's one waiting proposal, with « Valider » and « Garder ».
        public static let coachDecision = "coach_decision"
    }

    /// The event names the routing reads.
    private enum Event {
        static let checkIn = "check_in"
        static let coachDigest = "coach_digest"
        static let coachPlanPublished = "coach_plan_published"
    }

    /// The route values the routing reads.
    private enum Route {
        static let chatAction = "chat"
    }
}

/// Where a tapped notification or a link of the app's scheme opens the app.
public enum PushDestination: Equatable, Sendable {
    /// The check-in sheet.
    case checkIn
    /// The coach's Aujourd'hui, where the digest's decisions are.
    case coachToday
    /// The person's own plan, which their human coach published.
    case ownPlan
    /// The conversation the push named.
    case thread(conversationID: String)
    /// The room of the athlete the push is about, whom the person coaches.
    case athlete(userID: String)
    /// The data sources, running the connect of the card `cardKey` names: what a connect link
    /// (`dravr://connect/<provider>`, `ConnectLink` in DravrAccount) asks for; `nil` when the link
    /// names no sign-in the app runs, which the data sources say. A push never names it.
    case connect(cardKey: String?)
    /// Wherever the app is: the push names nothing this build opens.
    case home
}
