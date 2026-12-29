// ABOUTME: The bodies ScriptedCoach serves, in the shapes the live server answers them: the digest, roster, room and lane.
// ABOUTME: Held to those shapes by the wire contract (LiveTests/WireContractCoachTests.swift) against a real stack.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

extension ScriptedCoach {
    static let coachID = "c0a80000-0000-4000-8000-00000000c0a1"
    static let leaID = "6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a105"
    static let tomID = "6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a106"
    static let inesID = "6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a104"
    /// What Inès reported this morning, in the coach's words.
    static let inesReport = "Strong pain · Plan on pause"
    static let leaGroupID = "e3a7c9d2-1111-4c55-9a00-00000000a001"
    static let teamGroupID = "e3a7c9d2-1111-4c55-9a00-00000000a002"
    static let leaRoomID = "e3a7c9d2-2222-4c55-9a00-00000000b001"
    static let leaWorkThreadID = "e3a7c9d2-2222-4c55-9a00-00000000b002"
    static let tomWorkThreadID = "e3a7c9d2-2222-4c55-9a00-00000000b003"
    /// The group's agent, as the canvas names it.
    static let agentName = "Dravr"
    static let teamName = "Course — marathon"
    /// The agent's private note to the coach about Léa, in the coach's own thread about her.
    static let privateNoteText =
        "Troisième jeudi de suite sous 6 h de sommeil (Garmin). Le mercredi, Léa dort en moyenne 7 h 10."
    /// The agent's answer to every turn the coach sends.
    static let answer = "Noted. Wednesday threshold is ready to propose to Léa."

    /// One proposal waiting on the coach, for the athlete's today.
    struct Proposal: Sendable {
        let athlete: String
        let name: String
        let planned: String
        let proposed: String
        let evidence: String?
    }

    /// The coach's proposals of the morning.
    static let proposals = [
        Proposal(
            athlete: leaID, name: "Léa", planned: "4 × 8", proposed: "3 × 8",
            evidence: "Fatigue : allège un peu · nuit 5 h 40, Garmin"),
        Proposal(athlete: tomID, name: "Tom", planned: "1 h 15", proposed: "45 min", evidence: nil),
    ]

    /// The coach the session names: settled with the Terms, or in a notice period (`noticeOwed`).
    static func user(noticeOwed: Bool) -> [String: Any?] {
        [
            "id": coachID, "user_id": coachID, "email": "coach@scripted.invalid", "display_name": "Marc",
            "is_admin": false, "role": "user", "user_status": "active",
            "tenant_id": "c0a80000-0000-4000-8000-00000000c0e1", "email_verified": true, "activation": "active",
            "created_at": "2026-11-01T08:00:00Z", "locale": "en", "coaching_persona": "casual",
            "manages_roster": true, "analytics_consent": false, "analytics_consent_answered": true,
            "legal": noticeOwed ? ScriptedLegal.noticeStatus : ScriptedLegal.status(outstanding: false),
        ]
    }

    /// The athlete's today, as the decisions name it.
    static var today: String {
        ScriptedPierre.civil(.now)
    }

    /// 15:00 today on the device's clock: when the coach's plans stay.
    static var decideBy: String {
        let deadline = Calendar.current.date(bySettingHour: 15, minute: 0, second: 0, of: .now) ?? .now
        return ScriptedPierre.timestamp(deadline)
    }

    /// `hour`:`minute` today on the device's clock.
    static func todayAt(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
    }

    // MARK: - The desk

    /// The digest, with the proposals in `decided` gone.
    static func digest(decided: [String: String]) -> [String: Any?] {
        let waiting = ["Jade", "Noah", "Sami"].enumerated().map { index, name -> [String: Any?] in
            ["athlete_user_id": "6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a10\(index + 1)", "name": name]
        }
        let decisions = proposals.filter { decided[$0.athlete] == nil }.map { proposal -> [String: Any?] in
            var decision: [String: Any?] = [
                "athlete_user_id": proposal.athlete, "name": proposal.name,
                "dates": [["date": today, "today": true, "planned": proposal.planned, "proposed": proposal.proposed]],
                "check_in": proposal.evidence == nil ? "detailed" : "fatigue",
                "validate_label": "Valider \(proposal.proposed)", "keep_label": "Garder \(proposal.planned)",
                "decide_by": decideBy,
            ]
            decision["evidence"] = proposal.evidence
            return decision
        }
        return [
            "check_ins": [
                "sharing": 10, "answered": 7, "plan_ok": 4, "waiting": waiting,
                "alerted": [
                    [
                        "athlete_user_id": inesID, "name": "Inès", "report": Self.inesReport,
                        "alerted_at": "2026-11-26T12:52:00Z",
                    ]
                ],
            ] as [String: Any?],
            "decisions": decisions, "pending": decisions.count,
        ]
    }

    /// `GET /api/coach/unread`: the athletes in `unread`, each with the room holding their unread words.
    static func unread(_ unread: [String: String]) -> [String: Any?] {
        let athletes = unread.sorted { $0.key < $1.key }.map { athlete, group -> [String: Any?] in
            ["user_id": athlete, "group_id": group]
        }
        return ["unread_athletes": athletes.count, "athletes": athletes]
    }

    /// The version of Léa's proposal waiting, as a lock-screen push names it (`draft:<saved ms>`).
    static let leaProposal = "5b1f6c2e-0d4a-4e8b-9c71-3a2f1e0d9c11:1795000000000"

    /// The 409 of a decision naming a proposal version that no longer waits, as
    /// `handle_decision` writes it: nothing is decided.
    static var proposalChanged: [String: Any?] {
        [
            "code": "ResourceLocked",
            "message": "This proposal changed since you were notified; open the brief to see it",
            "details": ["reason": "proposal_changed"], "request_id": "coach-proposal-changed",
            "timestamp": "2026-11-26T14:02:00Z",
        ]
    }

    /// The 404 of a decision on a proposal that no longer waits.
    static var nothingPending: [String: Any?] {
        [
            "code": "ResourceNotFound", "message": "A proposal waiting on you for this athlete not found",
            "details": ["reason": "nothing_pending"], "request_id": "coach-nothing-pending",
            "timestamp": "2026-11-26T14:02:00Z",
        ]
    }

    /// The 403 of a roster read by an account that coaches no group.
    static var notACoach: [String: Any?] {
        [
            "code": "PermissionDenied", "message": "Only a coach attached to a group can read a roster",
            "request_id": "coach-not-a-coach", "timestamp": "2026-11-26T14:02:00Z",
        ]
    }

    /// The roster: everyone of the digest, then Maude, who stopped sharing, and Elsa, who has not
    /// agreed to Dravr's Terms. Neither row carries training, as the server sends them.
    static var roster: [String: Any?] {
        let sharing: [[String]] = [
            [leaID, "Léa", leaGroupID], [tomID, "Tom", teamGroupID], [inesID, "Inès", teamGroupID],
            [jadeID, "Jade", teamGroupID],
            ["6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a102", "Noah", teamGroupID],
            ["6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a103", "Sami", teamGroupID],
        ]
        var athletes = sharing.map { athlete -> Any? in
            var shared = fields(sharedRowFields)
            if calmIDs.contains(athlete[0]) {
                shared["attention"] = [Any]()
            }
            return row(shared, id: athlete[0], name: athlete[1], group: athlete[2], status: "shared")
        }
        athletes.append(
            row(
                fields(revokedRowFields), id: maudeID, name: "Maude", group: teamGroupID,
                status: "no_coach_consent"))
        athletes.append(
            row(["attention": [Any]()], id: elsaID, name: "Elsa", group: teamGroupID, status: "terms_pending"))
        return [
            "scope": ["visible_members": sharing.count, "roster_members": sharing.count + 2] as [String: Any?],
            "groups": [
                ["id": leaGroupID, "name": "Léa", "athlete_count": 1],
                ["id": teamGroupID, "name": teamName, "athlete_count": sharing.count],
            ],
            "athletes": athletes, "next_offset": nil,
        ]
    }

    /// The heading of the coach's home: Inès, Léa, Tom, Jade and Maude have something waiting.
    static let queueTitle = "5 need you"
    /// Jade, whose row gives reasons to look at her and who has no proposal waiting.
    static let jadeID = "6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a101"

    /// The athletes nothing waits on the coach about: Noah and Sami.
    static let calmIDs: Set<String> = [
        "6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a102", "6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a103",
    ]

    /// The athlete of the team who stopped sharing.
    static let maudeID = "6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a107"
    /// The athlete of the team who has not agreed to the Terms.
    static let elsaID = "6a0c55f1-6f0e-4c5b-9a3e-2f61b1c0a108"

    private static func row(_ fields: [String: Any], id: String, name: String, group: String, status: String)
        -> [String: Any]
    {
        var row = fields
        row["user_id"] = id
        row["name"] = name
        row["status"] = status
        row["groups"] = [["id": group, "name": group == leaGroupID ? "Léa" : teamName]]
        return row
    }

    // MARK: - Léa's room and the lanes

    /// The coach's row of Léa's room, which names her as its one athlete.
    static var leaRoomRow: [String: Any?] {
        [
            "id": leaRoomID, "title": "Léa", "model": "scripted", "message_count": 0, "total_tokens": 0,
            "agent_id": "c0a80000-0000-4000-8000-0000000000b1", "agent_handle": nil, "agent_title": agentName,
            "group_id": leaGroupID, "group_name": "Léa", "channel_type": "mobile", "archived_at": nil,
            "personal": false, "subject_user_id": nil, "subject_group_id": nil, "subject_display_name": nil,
            "solo_athlete": ["user_id": leaID, "display_name": "Léa"], "plan_thread": false, "unread_count": 0,
            "last_message": nil,
            "created_at": "2026-11-01T08:00:00Z", "updated_at": ScriptedPierre.timestamp(todayAt(8, 41)),
        ]
    }

    /// The coach's own thread about Léa, which the list names beside her room.
    static var leaWorkThreadRow: [String: Any?] {
        [
            "id": leaWorkThreadID, "title": "Léa", "model": "scripted", "message_count": 1, "total_tokens": 0,
            "agent_id": "c0a80000-0000-4000-8000-0000000000b1", "agent_handle": nil, "agent_title": agentName,
            "group_id": nil, "group_name": nil, "channel_type": "mobile", "archived_at": nil, "personal": false,
            "subject_user_id": leaID, "subject_group_id": leaGroupID, "subject_display_name": "Léa",
            "solo_athlete": ["user_id": leaID, "display_name": "Léa"], "plan_thread": false, "unread_count": 0,
            "last_message": ScriptedPierre.lastMessage(privateNote),
            "created_at": "2026-11-01T08:00:00Z", "updated_at": ScriptedPierre.timestamp(todayAt(8, 42)),
        ]
    }

    /// The coach's own thread about an athlete of the roster, as `POST /api/chat/athletes/{id}/thread`
    /// answers it, and its id; `nil` for an athlete the roster does not hold.
    static func workThread(of athleteID: String) -> (id: String, body: [String: Any?])? {
        guard
            let athlete = (roster["athletes"] as? [[String: Any]])?.first(where: {
                $0["user_id"] as? String == athleteID
            }),
            let name = athlete["name"] as? String,
            let group = (athlete["groups"] as? [[String: Any]])?.first?["id"] as? String
        else {
            return nil
        }
        let id = athleteID == tomID ? tomWorkThreadID : "work-" + athleteID
        let body: [String: Any?] = [
            "id": id, "title": name, "model": "scripted", "agent_id": "c0a80000-0000-4000-8000-0000000000b2",
            "group_id": nil, "total_tokens": 0, "created_at": "2026-11-01T08:00:00Z",
            "updated_at": "2026-11-01T08:00:00Z", "personal": false, "subject_user_id": athleteID,
            "subject_group_id": group, "subject_display_name": name,
        ]
        return (id, body)
    }

    /// Léa's group as its coach reads it, naming her as the room's one athlete.
    static var leaGroup: [String: Any?] {
        [
            "id": leaGroupID, "tenant_id": "c0a80000-0000-4000-8000-00000000c0e1", "name": "Léa",
            "description": nil, "agent_id": "c0a80000-0000-4000-8000-0000000000b1", "agent_title": agentName,
            "agent_handle": nil, "owner_id": coachID, "coach_user_id": coachID, "coach_display_name": "Marc",
            "peer_data_sharing": false, "respond_mode": "all", "digest_mode": "off", "max_members": 30,
            "is_active": true, "solo_athlete": ["user_id": leaID, "display_name": "Léa"],
            "created_at": "2026-11-01T08:00:00Z", "updated_at": "2026-11-01T08:00:00Z",
        ]
    }

    /// The ids of Léa's room entries, oldest first: her check-in, then the agent's change.
    static let leaEntryIDs = ["c0e10000-0000-4000-8000-000000000001", "c0e10000-0000-4000-8000-000000000002"]
    /// Where Léa's newest words of her own are among ``leaEntryIDs``: a read marker at or past it reads her.
    static let leaNewestWordsIndex = 0

    /// Léa's room: her check-in, then the agent's change the coach validated.
    static var leaTranscript: [String: Any?] {
        [
            "group_id": leaGroupID,
            "members": [["user_id": leaID, "display_name": "Léa", "role": "member", "peer_sharing_consent": false]],
            "entries": [
                entry(leaEntryIDs[0], speaker: "member", content: "Fatigue : allège un peu", at: (8, 5)),
                entry(
                    leaEntryIDs[1], speaker: "coach", content: "Seuil · 3 × 8 min au lieu de 4 × 8, validé par Marc.",
                    at: (8, 41)),
            ],
        ]
    }

    private static func entry(_ id: String, speaker: String, content: String, at time: (Int, Int)) -> [String: Any?] {
        [
            "id": id, "speaker": speaker, "withheld": false, "own": false, "author_user_id": leaID,
            "author_display_name": "Léa", "content": content, "message_id": nil, "corrects": nil, "corrector": nil,
            "created_at": ScriptedPierre.timestamp(todayAt(time.0, time.1)),
        ]
    }

    /// The agent's private note in the coach's thread about Léa.
    static var privateNote: ScriptedPierre.Row {
        ScriptedPierre.Row(
            id: "c0e10000-0000-4000-8000-000000000003", role: "assistant", content: privateNoteText,
            createdAt: todayAt(8, 42), turnAttemptedWrite: false)
    }
}
