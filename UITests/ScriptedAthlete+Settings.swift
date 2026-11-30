// ABOUTME: The scripted athlete's settings routes: profile facts, data sources, the coach relationship and deletion.
// ABOUTME: Every body is a live server's recording; the deletion refuses the first password, as the server words a wrong one.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

extension ScriptedAthlete {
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
        case ("GET", "/api/providers"):
            return .json(200, Recorded.data("providers-athlete"))
        case ("GET", "/api/user/account-deletion"):
            var preview = Recorded.object("athlete.account-deletion-preview")
            preview["email"] = Self.email
            return .json(200, Recorded.encode(preview))
        case ("POST", "/api/user/account-deletion"):
            return deletion(request)
        default:
            return coach(request)
        }
    }

    /// The member's groups and the coach relationship of the one with a human coach.
    private func coach(_ request: ServedRequest) -> ServedResponse? {
        let group = "/api/groups/\(Self.coachedGroupID)"
        switch (request.method, request.path) {
        case ("GET", "/api/groups/mine"):
            return .json(200, Recorded.data("groups-mine"))
        case ("GET", group):
            return .json(200, Recorded.encode(Self.coachedGroup()))
        case ("GET", group + "/members/me/coach-sharing"):
            return .json(200, Recorded.data("coach-sharing"))
        case ("GET", group + "/members/me/coach-consents"):
            return .json(200, Recorded.data("coach-consents"))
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
