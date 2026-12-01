// ABOUTME: The account the scripted server signs in: its user, no thread until home opens one, and a week with a plan or none.
// ABOUTME: Bodies keep the shapes recorded from a live server (DravrPlan's Captures); only names and dates are chosen.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Synchronization

/// What the scripted server answers for its one athlete, logging each request for the assertions.
///
/// The week is Monday 2026-11-23 to Sunday 2026-11-29 and the athlete's today is the Sunday,
/// whatever day the test runs on: the server, not the device, decides today, and the app reads
/// the week holding the server's today. Workouts are kept from Tuesday on, so Monday is before
/// the history. With a plan, the week holds a run on Tuesday and Thursday, rest on Saturday, and
/// on Sunday a threshold run with a warm-up, a set of 3 x (8 min, 4 min) and a cool-down. A ride
/// was recorded on Sunday either way.
final class ScriptedAccount: Sendable {
    /// Whether the athlete has a plan.
    enum Plan: Sendable {
        /// The week above.
        case week
        /// No active plan: only the recorded ride.
        case none
    }

    private let plan: Plan
    private let issuer: String
    private let log = Mutex<[String]>([])

    /// Creates the account with `plan`; `issuer` is the base URL the app was built against.
    init(plan: Plan, issuer: String) {
        self.plan = plan
        self.issuer = issuer
    }

    /// Every request answered so far, as `METHOD /path`, oldest first.
    var requests: [String] {
        log.withLock { $0 }
    }

    /// The answer to `request`. A route this account does not script answers 404 in the API's
    /// error envelope.
    @Sendable func answer(_ request: ServedRequest) async -> ServedResponse {
        log.withLock { $0.append("\(request.method) \(request.path)") }
        switch (request.method, request.path) {
        case ("GET", "/oauth2/authorize"):
            return .redirect(Self.callback(state: request.query["state"] ?? "", issuer: issuer))
        case ("POST", "/oauth/token"):
            return Self.json(
                #"{"access_token": "scripted-access", "token_type": "Bearer", "expires_in": 3600, "#
                    + #""refresh_token": "scripted-refresh", "scope": "read write", "user": \#(Self.user), "#
                    + #""csrf_token": "scripted-csrf"}"#)
        case ("GET", "/api/auth/session"):
            return Self.json(
                #"{"user": \#(Self.user), "access_token": "scripted-access", "csrf_token": "scripted-csrf"}"#)
        case ("POST", "/api/auth/logout"):
            return Self.json(#"{"message": "Logged out successfully"}"#)
        case ("GET", ScriptedToday.path):
            return ScriptedToday.answer(today, to: request)
        case ("GET", "/api/me/training-plan"):
            return Self.json(plan == .week ? Self.trainingPlanWithWeek : Self.trainingPlanWithout)
        case ("GET", "/api/me/calendar"):
            return Self.json(Self.calendar(planWeeks: plan == .week ? "[\(Self.week)]" : "null"))
        default:
            return thread(request)
                ?? .json(404, Data(#"{"error": {"code": "not_found", "message": "not scripted"}}"#.utf8))
        }
    }

    /// Home and the thread: no thread until the app opens a topic, then that empty personal thread.
    private func thread(_ request: ServedRequest) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("GET", "/api/chat/conversations"):
            Self.json(#"{"conversations": [], "total": 0}"#)
        case ("GET", "/api/chat/personal"):
            Self.json(#"{"conversation": null}"#)
        case ("POST", "/api/chat/personal/topics"):
            .json(201, Data(#"{"conversation": \#(Self.personalThread), "divider": null}"#.utf8))
        case ("GET", "/api/chat/conversations/\(Self.personalThreadID)/messages"):
            Self.json(#"{"messages": [], "feedback": [], "has_more": false, "awaiting_reply": null}"#)
        case ("POST", "/api/chat/conversations/\(Self.personalThreadID)/read"):
            .noContent
        default:
            nil
        }
    }

    /// The day the strip and the sheet read: Sunday in Toronto, 08:42 being 13:42Z. With a plan, the
    /// check-in, the coach's publish, the session on Garmin and the ride; without one, the check-in
    /// and the ride, and nothing the plan could say.
    private var today: [String: Any] {
        let hasPlan = plan == .week
        let ride = ScriptedToday.ride(startingAt: "2026-11-29T14:05:00+00:00")
        let checkIn: [String: Any] = [
            "kind": "check_in", "at": "2026-11-29T13:00:00+00:00", "cadence": "daily", "local_hour": 8,
        ]
        let published: [String: Any] = [
            "kind": "plan_published", "at": "2026-11-29T13:41:00+00:00", "coach": "Marc",
        ]
        let session: [String: Any] = ["kind": "session", "position": 0]
        return [
            "time_zone": "America/Toronto", "today": "2026-11-29",
            "day": ["date": "2026-11-29", "shows": "today"], "has_plan": hasPlan, "rest_day": false,
            "sessions": hasPlan ? [ScriptedToday.thresholdSession(placed: "2026-11-29T13:42:00+00:00")] : [],
            "timeline": hasPlan ? [checkIn, published, session, ride] : [checkIn, ride],
            "sync": ScriptedToday.sync(failed: false, asOf: "2026-11-29T13:30:00+00:00"),
        ]
    }

    private static func json(_ text: String) -> ServedResponse {
        .json(200, Data(text.utf8))
    }

    /// The app's callback, as the hosted page redirects to it once the person has signed in.
    private static func callback(state: String, issuer: String) -> String {
        var components = URLComponents()
        components.scheme = "dravr"
        components.host = "auth"
        components.path = "/callback"
        components.queryItems = [
            URLQueryItem(name: "code", value: "scripted-code"), URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "iss", value: issuer),
        ]
        return components.string ?? ""
    }

    /// The personal thread a topic opens for the athlete, who has no thread until then.
    private static let personalThreadID = "fa372346-0544-47d7-a27f-e335f4e53656"

    /// That thread, in the shape `POST /api/chat/personal/topics` answers it.
    private static let personalThread = """
        {"id": "\(personalThreadID)", "title": "Chat 29 Nov 05:46", "model": "sonnet", "agent_id": null,
         "group_id": null, "total_tokens": 0, "created_at": "2026-11-29T05:46:29.279411+00:00",
         "updated_at": "2026-11-29T05:46:29.279411+00:00", "personal": true, "subject_user_id": null,
         "subject_group_id": null, "subject_display_name": null}
        """

    private static let user = """
        {"id": "7d0c7a52-5e0b-4c8a-9a51-0f7d6b1f2e10", "user_id": "7d0c7a52-5e0b-4c8a-9a51-0f7d6b1f2e10",
         "email": "athlete@scripted.invalid", "display_name": "Scripted Athlete", "is_admin": false,
         "role": "user", "user_status": "active", "tenant_id": "4b5e8f0e-2a63-4c1e-8f43-6c1d2f9a7b31",
         "email_verified": true, "activation": "active", "created_at": "2026-11-01T08:00:00+00:00",
         "locale": "en", "coaching_persona": "casual", "manages_roster": false,
         "analytics_consent": false, "analytics_consent_answered": true}
        """

    private static let week = """
        {"week_start": "2026-11-23", "focus": "Threshold block", "current": true, "days": [
          {"date": "2026-11-24", "sport": "run", "workout": "Steady run", "duration_min": 50,
           "intensity": "Z2", "rest": false, "family_sport": "run", "position": 0},
          {"date": "2026-11-26", "sport": "run", "workout": "Easy run", "duration_min": 40,
           "intensity": "Z2", "rest": false, "family_sport": "run", "position": 0},
          {"date": "2026-11-28", "sport": "rest", "workout": "Rest", "intensity": "", "rest": true,
           "position": 0},
          {"date": "2026-11-29", "sport": "run", "workout": "Threshold run", "duration_min": 61,
           "intensity": "Z4", "rest": false, "family_sport": "run", "position": 0, "steps": [
            {"label": "Warm-up", "duration_seconds": 900, "target_zone": "Z2", "repeat": 1},
            {"label": "Interval", "duration_seconds": 480, "target_zone": "Threshold", "repeat": 3,
             "repeat_group": 1},
            {"label": "Recovery", "duration_seconds": 240, "target_zone": "Z1", "repeat": 3,
             "repeat_group": 1},
            {"label": "Cool-down", "duration_seconds": 600, "target_zone": "Z1", "repeat": 1}]}]}
        """

    private static let trainingPlanWithWeek = """
        {"plan": {"goal_race": {"name": "Spring Half Marathon", "date": "2027-03-28", "discipline": "road",
         "priority": "A"}, "phases": [], "weeks": [\(week)], "weeks_deferred": 0}, "today": "2026-11-29"}
        """

    private static let trainingPlanWithout = #"{"plan": null, "today": "2026-11-29"}"#

    private static func calendar(planWeeks: String) -> String {
        """
        {"today": "2026-11-29", "time_zone": "America/Toronto", "from": "2026-11-23", "to": "2026-11-29", "history_start": "2026-11-24",
         "activities": [{"date": "2026-11-29", "activity": {"id": "4815162342", "provider": "strava",
           "name": "Morning ride", "sport_type": "ride", "start_date": "2026-11-29T14:05:00Z",
           "duration_seconds": 3600, "distance_meters": 30000.0, "elevation_gain_meters": null,
           "has_gps": true, "summary_polyline": null, "attribution": null}}],
         "plan_weeks": \(planWeeks), "garmin_contribution": null}
        """
    }
}
