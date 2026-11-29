// ABOUTME: Sample threads and room rows in the wire's own shape, decoded the way the app decodes the server, for previews.
// ABOUTME: Debug builds only: the list and the room lines preview with content instead of an empty screen.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

#if DEBUG
    import DravrAPI
    import DravrChat
    import Foundation

    /// What the rooms previews draw: rows of the conversation list and entries of a room's
    /// transcript, written as the server sends them and decoded with the wire's rules, so a preview
    /// shows what a real answer produces.
    enum RoomPreviewSamples {
        /// The group's human coach in ``roomRows``.
        static let coachID = "user-coach"

        /// A room with an unread reply, and a personal thread.
        static let threads: [ConversationSummary] =
            decode(
                [ConversationSummary].self,
                """
                [
                  {"id": "c-room", "title": "Tri — longue distance", "model": "m", "message_count": 3,
                   "total_tokens": 0, "agent_id": null, "agent_handle": null, "agent_title": null,
                   "group_id": "g-tri", "group_name": "Tri — longue distance", "channel_type": "web",
                   "archived_at": null, "personal": false, "subject_user_id": null, "subject_group_id": null,
                   "subject_display_name": null,
                   "last_message": {"preview": "Keep Sunday's long ride at two hours.", "role": "assistant",
                                    "created_at": "2026-11-28T09:57:43Z"},
                   "unread_count": 1, "created_at": "2026-11-27T08:00:00Z", "updated_at": "2026-11-28T09:57:43Z"},
                  {"id": "c-personal", "title": "Ultra-Trail Agent", "model": "m", "message_count": 4,
                   "total_tokens": 0, "agent_id": "a-1", "agent_handle": "ultra-trail-agent",
                   "agent_title": "Ultra-Trail Agent", "group_id": null, "group_name": null, "channel_type": "web",
                   "archived_at": null, "personal": true, "subject_user_id": null, "subject_group_id": null,
                   "subject_display_name": null,
                   "last_message": {"preview": "How did the intervals feel?", "role": "user",
                                    "created_at": "2026-11-26T18:20:00Z"},
                   "unread_count": 0, "created_at": "2026-11-20T08:00:00Z", "updated_at": "2026-11-26T18:20:00Z"}
                ]
                """) ?? []

        /// One room row of each voice: a member's words, the coach's line, the agent's reply to a
        /// member, a correction, and an entry withheld by its author's sharing settings.
        static let roomRows: [ThreadRow] = RoomThread.compose(
            own: [],
            room: decode(
                [TranscriptEntry].self,
                """
                [
                  {"id": "e-1", "speaker": "member", "withheld": false, "own": false,
                   "author_user_id": "user-bob", "author_display_name": "Bob Tremblay",
                   "content": "Long ride Sunday, who's in?", "message_id": null, "corrects": null,
                   "corrector": null, "created_at": "2026-11-28T09:00:00Z"},
                  {"id": "e-2", "speaker": "member", "withheld": false, "own": false,
                   "author_user_id": "user-coach", "author_display_name": "Coach Home",
                   "content": "Two hours, easy, nothing above zone 2.", "message_id": null, "corrects": null,
                   "corrector": null, "created_at": "2026-11-28T09:05:00Z"},
                  {"id": "e-3", "speaker": "agent", "withheld": false, "own": false,
                   "author_user_id": "user-bob", "author_display_name": "Bob Tremblay",
                   "content": "Keep it at **2h**, Bob: your load is up this week.", "message_id": "m-3",
                   "corrects": null, "corrector": null, "created_at": "2026-11-28T09:06:00Z"},
                  {"id": "e-4", "speaker": "correction", "withheld": false, "own": false,
                   "author_user_id": "user-bob", "author_display_name": "Bob Tremblay",
                   "content": "Make it 90 minutes.", "message_id": null,
                   "corrects": {"entry_id": "e-3", "message_id": "m-3", "excerpt": "Keep it at 2h, Bob"},
                   "corrector": {"user_id": "user-coach", "display_name": "Coach Home"},
                   "created_at": "2026-11-28T09:10:00Z"},
                  {"id": "e-5", "speaker": "member", "withheld": true, "own": false,
                   "author_user_id": null, "author_display_name": null, "content": null, "message_id": null,
                   "corrects": null, "corrector": null, "created_at": "2026-11-28T09:12:00Z"}
                ]
                """) ?? [])

        /// `json` decoded as the app decodes a response. A sample that does not decode previews as
        /// empty, which shows the mistake on the canvas without stopping the preview build.
        private static func decode<Value: Decodable>(_ type: Value.Type, _ json: String) -> Value? {
            do {
                return try WireCoding.makeDecoder().decode(type, from: Data(json.utf8))
            } catch {
                return nil
            }
        }
    }
#endif
