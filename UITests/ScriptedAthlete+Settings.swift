// ABOUTME: The scripted athlete's settings routes: profile facts, data sources and their connect, coach and deletion.
// ABOUTME: Bodies are a live server's recordings; a notice's answer clears it, a wrong deletion password is refused.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Synchronization

extension ScriptedAthlete {
    /// Where the athlete's Strava card stands.
    enum StravaCard: Sendable {
        /// Connected and healthy, as recorded.
        case connected
        /// Its connection died: the card asks for a reconnect, an authorization seat is free, and
        /// the sign-in service is down, so the sign-in cannot complete.
        case needsReconnect
        /// The authorization the reconnect fell back to went through.
        case reauthorized
    }

    /// The group whose human coach Settings names, as `GET /api/groups/mine` lists it.
    static var coachedGroupID: String {
        let groups = Recorded.object("groups-mine")["groups"] as? [[String: Any]] ?? []
        return groups.first?["id"] as? String ?? ""
    }

    /// The group's name and its coach, as Settings and the relationship screen show them.
    static var coachedGroupName: String {
        let groups = Recorded.object("groups-mine")["groups"] as? [[String: Any]] ?? []
        return groups.first?["name"] as? String ?? ""
    }

    static var coachName: String {
        let groups = Recorded.object("groups-mine")["groups"] as? [[String: Any]] ?? []
        return groups.first?["coach_display_name"] as? String ?? ""
    }

    /// The password the scripted account takes; any other is refused as the server refuses it.
    static let password = "scripted-password"

    /// Settings' reads and writes.
    func settings(_ request: ServedRequest) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("GET", "/api/me/onboarding-status"):
            return .json(200, Recorded.data("onboarding-status"))
        case ("GET", "/api/me/check-in"):
            return .json(200, Recorded.data("check-in"))
        case ("GET", "/api/notifications/preferences"):
            return .json(200, Data(#"{"preferences":[]}"#.utf8))
        case ("GET", "/api/providers"):
            return .json(200, providers())
        case ("GET", "/api/user/account-deletion"):
            var preview = Recorded.object("athlete.account-deletion-preview")
            preview["email"] = Self.email
            return .json(200, Recorded.encode(preview))
        case ("POST", "/api/user/account-deletion"):
            return deletion(request)
        default:
            return connect(request) ?? coach(request)
        }
    }

    /// The page Strava's authorization opens in the app's web authentication sheet, on this server.
    static let stravaAuthorizePath = "/scripted/strava-authorize"

    /// The routes a Strava reconnect reaches while the sign-in service is down: the credential
    /// sign-in is refused as one that could not complete, the provider's page cannot be found, and
    /// the authorization goes through. The refusals are the API's envelope with the `reason` the
    /// platform's sign-in routes write (`crates/pierre-routes-auth/src/sciotte.rs`).
    private func connect(_ request: ServedRequest) -> ServedResponse? {
        switch (request.method, request.path) {
        case ("POST", "/api/providers/sciotte/login"):
            return .json(400, Self.refusal(code: "InvalidInput", reason: "sign_in_unavailable"))
        case ("GET", "/api/providers/browser-signin"):
            guard offersProviderPage else {
                return .json(503, Self.refusal(code: "ResourceUnavailable", reason: nil))
            }
            return .json(200, providerPageCatalogue())
        case ("GET", Self.providerPagePath):
            return .html(200, Data(Self.providerPage.utf8))
        case ("GET", "/api/oauth/mobile/init/strava"):
            let start: [String: Any] = [
                "authorization_url": issuer + Self.stravaAuthorizePath, "provider": "strava", "state": "scripted-state",
            ]
            return .json(200, Recorded.encode(start))
        case ("GET", Self.stravaAuthorizePath):
            reauthorizeStrava()
            return .redirect("dravr://oauth-callback?provider=strava&success=true")
        default:
            return nil
        }
    }

    /// The recorded cards, the Strava one as ``stravaCard`` says: a dead connection asks for a
    /// reconnect with three authorization seats free.
    private func providers() -> Data {
        guard stravaCard == .needsReconnect else {
            return Recorded.data("providers-athlete")
        }
        var document = Recorded.object("providers-athlete")
        let cards = (document["providers"] as? [[String: Any]] ?? []).map { card -> [String: Any] in
            guard card["provider"] as? String == "sciotte" else {
                return card
            }
            var dead = card
            dead["needs_reauth"] = true
            dead["seats_left"] = 3
            return dead
        }
        document["providers"] = cards
        return Recorded.encode(document)
    }

    /// Where the providers' own sign-in pages are served, in place of `sso.garmin.com` and Strava's.
    static let providerPagePath = "/scripted/provider-sign-in"
    /// What the scripted provider page shows.
    static let providerPageHeading = "Provider sign-in, scripted"
    private static let providerPage = """
        <!doctype html><html lang="en"><head><meta name="viewport" content="width=device-width">\
        <title>Sign in</title></head><body><h1>\(providerPageHeading)</h1></body></html>
        """

    /// The sign-in catalogue, the recorded Garmin entry and a Strava one, each page on this server.
    /// Garmin's names the cookie its "Remember Me" box sets, as the platform does for it alone.
    private func providerPageCatalogue() -> Data {
        var document = Recorded.object("browser-signin")
        let recorded = document["providers"] as? [[String: Any]] ?? []
        let entries = recorded.flatMap { entry -> [[String: Any]] in
            var garmin = entry
            garmin["login_url"] = issuer + Self.providerPagePath
            var strava = garmin
            garmin["remember_cookie"] = "CASRMC"
            strava["provider"] = "strava"
            strava["cookie_domain"] = "strava.com"
            return [garmin, strava]
        }
        document["providers"] = entries
        return Recorded.encode(document)
    }

    /// A refusal in the API's envelope, with `details.reason` when there is one.
    private static func refusal(code: String, reason: String?) -> Data {
        var body: [String: Any] = [
            "code": code, "message": "The sign-in service is unavailable", "timestamp": "2026-12-04T15:00:00Z",
        ]
        if let reason {
            body["details"] = ["reason": reason]
        }
        return Recorded.encode(body)
    }

    /// The member's groups and the coach relationship of the one with a human coach.
    private func coach(_ request: ServedRequest) -> ServedResponse? {
        let group = "/api/groups/\(Self.coachedGroupID)"
        switch (request.method, request.path) {
        case ("GET", "/api/groups/mine"):
            return .json(200, Recorded.data("groups-mine"))
        case ("GET", group):
            return .json(200, Recorded.encode(Self.coachedGroup()))
        case ("GET", group + ScriptedCoachNotices.sharingPath):
            return .json(200, coachNotices.sharing())
        case ("GET", group + ScriptedCoachNotices.consentsPath):
            return .json(200, coachNotices.consents())
        case ("PUT", group + ScriptedCoachNotices.sharingPath):
            return coachNotices.answerSharing(request)
        case ("PUT", group + ScriptedCoachNotices.consentsPath):
            return coachNotices.answerConsents(request)
        case ("GET", group + "/members/me/coach-reads"):
            return .json(200, Recorded.data("coach-reads"))
        default:
            return nil
        }
    }

    /// The account is deleted when the request carries the scripted email and password; a wrong
    /// password is refused with the server's recorded `password_incorrect`.
    private func deletion(_ request: ServedRequest) -> ServedResponse {
        let body = request.json
        guard body["password"] as? String == Self.password,
            (body["confirm_email"] as? String ?? body["email"] as? String) == Self.email
        else {
            return .json(403, Recorded.data("deletion-password-incorrect"))
        }
        return .json(200, Recorded.data("account-deletion-result"))
    }

    /// The recorded group read, under the id and name `GET /api/groups/mine` lists it with.
    private static func coachedGroup() -> [String: Any] {
        var group = Recorded.object("group")
        let mine = (Recorded.object("groups-mine")["groups"] as? [[String: Any]])?.first ?? [:]
        group["id"] = mine["id"]
        group["name"] = mine["name"]
        group["coach_user_id"] = mine["coach_user_id"]
        group["coach_display_name"] = mine["coach_display_name"]
        return group
    }
}

/// The member's coach sharing and consents as the server keeps the answers written to them, and
/// the documents it then serves.
///
/// A test double. It exists because a real server answers each notice once per member and keeps
/// the answer: a seeded member is due the notices only until a first run answers them, and it
/// refuses a write only for an account it has a reason to refuse. The double gives every UI test a
/// member who never answered, and a refusal on demand (``refuseConsents()``). It starts from the
/// recordings (`coach-sharing`, `coach-consents`: a member who shares and never answered, so all
/// three notices are due) and applies the server's rules (`pierre-services/src/coach_consents.rs`):
/// every answer is stamped, which clears its notice, and none is due to a member who stopped
/// sharing. Only values change, never a field's shape. The live suite writes to a real server
/// (`LiveCoachedAthleteTests`).
final class ScriptedCoachNotices: Sendable {
    static let sharingPath = "/members/me/coach-sharing"
    static let consentsPath = "/members/me/coach-consents"
    /// When an answer is stamped.
    private static let answeredAt = "2026-12-04T15:00:00Z"

    /// The body of the server's refusal of a consent grant: `require_app_for_grant` in
    /// `pierre-services/src/coach_consents.rs`, an `AppError` with `PermissionDenied`, its message
    /// and `details.reason` as written there, serialized as `ErrorResponse`.
    private static var refusal: Data {
        Recorded.encode([
            "code": "PermissionDenied",
            "message": "Grant what your human coach may do in the Dravr app; from here it can only be revoked",
            "details": ["reason": "consent_grant_needs_app"],
            "request_id": "req-scripted-consents", "timestamp": "2026-12-04T15:00:00Z",
        ])
    }

    private struct Answers: Sendable {
        var sharing: Bool?
        var assistantRead: Bool?
        var missedSessionCheck: Bool?
        var routineDetection: Bool?
        var refusesConsents = false
    }

    private let answers = Mutex(Answers())

    /// Refuses every later `PUT …/coach-consents` that grants a consent with the server's 403,
    /// storing nothing, as the server refuses a grant made outside Dravr's own app; a revoke still
    /// passes, as it does there.
    func refuseConsents() {
        answers.withLock { $0.refusesConsents = true }
    }

    /// The coach sharing, as `GET` and `PUT …/coach-sharing` answer it.
    func sharing() -> Data {
        let answered = answers.withLock { $0.sharing }
        var body = Recorded.object("coach-sharing")
        body["consent"] = answered ?? true
        body["assistant_notice_due"] = answered == nil
        return Recorded.encode(body)
    }

    /// The coach consents, as `GET` and `PUT …/coach-consents` answer them.
    func consents() -> Data {
        let current = answers.withLock { $0 }
        let shares = current.sharing ?? true
        var body = Recorded.object("coach-consents")
        if let assistant = current.assistantRead {
            body["assistant_read"] = assistant
            body["assistant_read_at"] = Self.stamp(assistant)
        }
        body["missed_session_check"] = current.missedSessionCheck ?? true
        body["missed_session_check_at"] = Self.stamp(current.missedSessionCheck)
        body["missed_session_notice_due"] = shares && current.missedSessionCheck == nil
        body["routine_detection"] = current.routineDetection ?? false
        body["routine_detection_at"] = Self.stamp(current.routineDetection)
        body["routine_detection_notice_due"] = shares && current.routineDetection == nil
        return Recorded.encode(body)
    }

    /// Stores a `PUT …/coach-sharing`; a body with no `consent` is refused, as the server's JSON
    /// extractor refuses it.
    func answerSharing(_ request: ServedRequest) -> ServedResponse {
        guard let consent = request.json["consent"] as? Bool else {
            return .json(422, Data("{}".utf8))
        }
        answers.withLock { $0.sharing = consent }
        return .json(200, sharing())
    }

    /// Stores a `PUT …/coach-consents`; a consent the body leaves out stays as it stands.
    func answerConsents(_ request: ServedRequest) -> ServedResponse {
        let body = request.json
        let grants = ["assistant_read", "missed_session_check", "routine_detection"].contains {
            body[$0] as? Bool == true
        }
        let refused = answers.withLock { stored in
            guard !(stored.refusesConsents && grants) else {
                return true
            }
            if let assistant = body["assistant_read"] as? Bool {
                stored.assistantRead = assistant
            }
            if let missed = body["missed_session_check"] as? Bool {
                stored.missedSessionCheck = missed
            }
            if let routine = body["routine_detection"] as? Bool {
                stored.routineDetection = routine
            }
            return false
        }
        if refused {
            return .json(403, Self.refusal)
        }
        return .json(200, consents())
    }

    /// An answer's stamp as the document carries it: `null` while there is none.
    private static func stamp(_ answer: Bool?) -> Any {
        if answer == nil {
            return NSNull()
        }
        return answeredAt
    }
}
