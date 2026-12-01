// ABOUTME: The roster rows the scripted coach serves: every field a live roster row carries, around the canvas's athletes.
// ABOUTME: Copied from a live GET /api/coach/roster (2026-11-28, coachhome@pierre.dev); only ids, names and groups are chosen.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

extension ScriptedCoach {
    /// The fields of a row for an athlete who shares, past its id, name, groups and status: the
    /// training, the plan, the coach's draft, the agent's replies, the season, and one attention
    /// reason of each kind the capture held, so the wire contract sees every key a live row sends.
    static let sharedRowFields = #"""
        {
          "training": {"form":{"band":"insufficient_history","as_of":"2026-11-28"},"ctl":18.0,"days_since_last_activity":8,"last_session":null,"last_activity_per_source":{"strava":"2026-11-20"},"needs_reconnect":["strava"],"stale":false},
          "plan": {"phase":"transition","week":2,"weeks_total":31,"goal_race":{"name":"Marathon de Montréal","date":"2027-06-25","priority":"A"},"races":[{"name":"Marathon de Philadelphie","date":"2026-11-20","priority":"A"},{"name":"10 km de Laval","date":"2026-12-08","priority":"C"}],"season_end":null,"ends":"2027-06-26","phases":[{"kind":"transition","start":"2026-11-21","end":"2026-12-05","weeks":2},{"kind":"base","start":"2026-12-05","end":"2027-04-03","weeks":17},{"kind":"build","start":"2027-04-03","end":"2027-05-15","weeks":6},{"kind":"specialty","start":"2027-05-15","end":"2027-06-12","weeks":4},{"kind":"taper","start":"2027-06-12","end":"2027-06-26","weeks":2}],"pushed_to":[]},
          "plan_thread": {"draft_updated_at":null,"draft_has_conflicts":false,"published_at":null,"draft_phases":[]},
          "agent_replies": {"count":0,"verified":0,"unmatched_figures":0,"capped":false},
          "season": {"state":"a_race_ahead","race":{"name":"Marathon de Montréal","date":"2027-06-25","a_race":true},"ends":"2027-06-26"},
          "attention": [
            {"id":"nothing_received","kind":"nothing_received","horizon":"week","rank":999987,"key":"coachHome.reason.nothingReceived","params":{"days":12},"evidence":[{"key":"coachHome.evidence.lastReceived","params":{"date":"2026-11-16","provider":"strava"},"source":{"kind":"provider","providers":["strava"]},"at":"2026-11-16T05:55:22.259369Z"},{"key":"coachHome.evidence.sourcesConnected","params":{},"source":{"kind":"connection","providers":["strava"]},"at":"2026-11-28T09:53:13.330447Z"}],"action":"write_to_athlete","target":{},"fingerprint":"quiet:2026-11-16T05:55:22.259369+00:00","dismissed_at":null},
            {"id":"planned_sessions_missed","kind":"planned_sessions_missed","horizon":"week","rank":599996,"key":"coachHome.reason.plannedSessionsMissed","params":{"count":3,"date":"2026-11-22","missed":3,"planned":3},"evidence":[{"key":"coachHome.evidence.plannedSessionsUnmatched","params":{"date":"2026-11-22","missed":3,"planned":3},"source":{"kind":"plan","providers":[]},"at":"2026-11-28T09:53:13.388193Z"},{"key":"coachHome.evidence.plannedSessionUnmatched","params":{"date":"2026-11-22","sport":"ride"},"source":{"kind":"plan","providers":[]},"at":"2026-11-28T09:53:13.388193Z"},{"key":"coachHome.evidence.plannedSessionUnmatched","params":{"date":"2026-11-24","sport":"ride"},"source":{"kind":"plan","providers":[]},"at":"2026-11-28T09:53:13.388193Z"},{"key":"coachHome.evidence.plannedSessionUnmatched","params":{"date":"2026-11-26","sport":"ride"},"source":{"kind":"plan","providers":[]},"at":"2026-11-28T09:53:13.388193Z"}],"action":"write_to_athlete","target":{},"fingerprint":"2026-11-26:3","dismissed_at":null},
            {"id":"provider_reconnect:strava","kind":"provider_reconnect","horizon":"today","rank":300000,"key":"coachHome.reason.providerReconnect","params":{"provider":"strava"},"evidence":[{"key":"coachHome.evidence.sourceRefusedSince","params":{"date":"2026-11-28","provider":"strava"},"source":{"kind":"connection","providers":["strava"]},"at":"2026-11-28T08:55:23.364024Z"},{"key":"coachHome.evidence.lastReceived","params":{"date":"2026-11-20","provider":"strava"},"source":{"kind":"provider","providers":["strava"]},"at":"2026-11-20T05:55:22.259369Z"}],"action":"write_to_athlete","target":{"provider":"strava"},"fingerprint":"2026-11-20T05:55:22.259369+00:00","dismissed_at":null},
            {"id":"unusual_break","kind":"unusual_break","horizon":"week","rank":599992,"key":"coachHome.reason.unusualBreak","params":{"days":7,"weeks":7},"evidence":[{"key":"coachHome.evidence.breakLongestBefore","params":{"days":1,"weeks":7},"source":{"kind":"provider","providers":[]},"at":"2026-11-28T09:53:13.386155Z"},{"key":"coachHome.evidence.trainingDaysPerWeek","params":{"count":4},"source":{"kind":"provider","providers":[]},"at":"2026-11-28T09:53:13.386155Z"},{"key":"coachHome.evidence.lastTrainingDay","params":{"date":"2026-11-20"},"source":{"kind":"provider","providers":[]},"at":"2026-11-28T09:53:13.386155Z"}],"action":"write_to_athlete","target":{},"fingerprint":"2026-11-20","dismissed_at":null},
            {"id":"new_member_no_plan","kind":"new_member_no_plan","horizon":"week","rank":700000,"key":"coachHome.reason.newMemberNoPlan","params":{"date":"2026-11-25"},"evidence":[{"key":"coachHome.evidence.joinedGroup","params":{"date":"2026-11-25","group":"Route — Gran Fondo"},"source":{"kind":"membership","providers":[]},"at":"2026-11-25T08:55:22.259369Z"}],"action":"create_plan","target":{"group_id":"e7eafbe0-daf2-5cda-bc43-55e8fd75afeb"},"fingerprint":"2026-11-25T08:55:22.259369+00:00","dismissed_at":null},
            {"id":"plan_ended","kind":"plan_ended","horizon":"week","rank":800000,"key":"coachHome.reason.planEnded","params":{"date":"2026-11-13"},"evidence":[{"key":"coachHome.evidence.planEndedAfterRace","params":{"date":"2026-11-13","race":"Marathon de Philadelphie"},"source":{"kind":"plan","providers":[]},"at":"2026-11-28T08:55:23Z"}],"action":"open_plan_thread","target":{},"fingerprint":"b6627b6b-30a7-4032-bf8b-fbc1d0932e4a:2026-11-13","dismissed_at":null},
            {"id":"unverified_figure:53b2bcbf-0d23-43a0-9ca2-4a7b54a5d8be","kind":"unverified_figure","horizon":"today","rank":200000,"key":"coachHome.reason.unverifiedFigure","params":{"count":1},"evidence":[{"key":"coachHome.evidence.figureUnmatched","params":{"figure":"ton seuil est à 285 W","group":"Route — Gran Fondo"},"source":{"kind":"verification","providers":[]},"at":"2026-11-28T08:55:22.511290Z"}],"action":"correct_reply","target":{"reply_id":"53b2bcbf-0d23-43a0-9ca2-4a7b54a5d8be","group_id":"e7eafbe0-daf2-5cda-bc43-55e8fd75afeb"},"fingerprint":"53b2bcbf-0d23-43a0-9ca2-4a7b54a5d8be:1","dismissed_at":null},
            {"id":"plan_draft_waiting","kind":"plan_draft_waiting","horizon":"week","rank":600000,"key":"coachHome.reason.planDraftWaiting","params":{},"evidence":[{"key":"coachHome.evidence.draftSaved","params":{"at":"2026-11-28T08:55:23+00:00"},"source":{"kind":"plan_thread","providers":[]},"at":"2026-11-28T08:55:23Z"}],"action":"review_draft","target":{},"fingerprint":"ec1342a9-281d-46e5-aea2-3b7718983595","dismissed_at":null},
            {"id":"deep_fatigue_streak","kind":"deep_fatigue_streak","horizon":"today","rank":499995,"key":"coachHome.reason.deepFatigueStreak","params":{"mornings":4},"evidence":[{"key":"coachHome.evidence.formMorning","params":{"date":"2026-11-28","form_pct":-33.0},"source":{"kind":"training_load","providers":["strava"]},"at":"2026-11-28T09:53:13.368065Z"},{"key":"coachHome.evidence.formMorning","params":{"date":"2026-11-27","form_pct":-33.0},"source":{"kind":"training_load","providers":["strava"]},"at":"2026-11-28T09:53:13.368065Z"},{"key":"coachHome.evidence.formMorning","params":{"date":"2026-11-26","form_pct":-32.0},"source":{"kind":"training_load","providers":["strava"]},"at":"2026-11-28T09:53:13.368065Z"},{"key":"coachHome.evidence.formMorning","params":{"date":"2026-11-25","form_pct":-31.0},"source":{"kind":"training_load","providers":["strava"]},"at":"2026-11-28T09:53:13.368065Z"},{"key":"coachHome.evidence.lastSession","params":{"date":"2026-11-28","duration_seconds":6000,"sport":"Ride"},"source":{"kind":"provider","providers":["strava"]},"at":"2026-11-28T05:55:22.259369Z"}],"action":"open_plan_thread","target":{},"fingerprint":"2026-11-25","dismissed_at":null},
            {"id":"consent_revoked","kind":"consent_revoked","horizon":"today","rank":100000,"key":"coachHome.reason.consentRevoked","params":{},"evidence":[{"key":"coachHome.evidence.sharingStopped","params":{"at":"2026-11-28T08:55:22.535538+00:00"},"source":{"kind":"consent","providers":[]},"at":"2026-11-28T08:55:22.535538Z"}],"action":"write_to_athlete","target":{},"fingerprint":"2026-11-28T08:55:22.535538+00:00","dismissed_at":null}
          ]
        }
        """#

    /// The fields of a row for an athlete who stopped sharing: when, and the one reason it carries.
    static let revokedRowFields = #"""
        {
          "sharing_stopped_at": "2026-11-28T08:55:22.535538Z",
          "attention": [
            {"id":"consent_revoked","kind":"consent_revoked","horizon":"today","rank":100000,"key":"coachHome.reason.consentRevoked","params":{},"evidence":[{"key":"coachHome.evidence.sharingStopped","params":{"at":"2026-11-28T08:55:22.535538+00:00"},"source":{"kind":"consent","providers":[]},"at":"2026-11-28T08:55:22.535538Z"}],"action":"write_to_athlete","target":{},"fingerprint":"2026-11-28T08:55:22.535538+00:00","dismissed_at":null}
          ]
        }
        """#

    /// The rows' fields, as a router copies them.
    static func fields(_ text: String) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] ?? [:]
    }
}
