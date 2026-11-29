// ABOUTME: Reads a running turn's progress into the step its indicator names, the steps taken and the elapsed line.
// ABOUTME: Mirrors turn-trail.test.ts in dravr-platform: a step's words are the server's key, never a tool name.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrChat

/// A tool frame as the server writes it since it names each step (dravr-platform fd013c0c9,
/// `crates/pierre-server/src/routes/chat/turn_response.rs`).
private let toolFrames = """
    event: progress
    data: {"kind":"stage","id":"prompt_assembly","title":"prompt_assembly","status":"started"}

    event: progress
    data: {"kind":"tool","id":"call-1","title":"get_training_plan","status":"InProgress","step":"chat.turn.step.readPlan"}

    event: progress
    data: {"kind":"tool","id":"call-2","title":"get_activities","status":"InProgress"}


    """

private func stage(_ id: String, _ status: String) -> TurnProgress {
    TurnProgress(kind: .stage, id: id, title: id, status: status, step: nil)
}

private func tool(_ id: String, _ status: String, step: String? = nil) -> TurnProgress {
    TurnProgress(kind: .tool, id: id, title: "get_training_plan", status: status, step: step)
}

@Suite("A running turn reads as its steps")
struct TurnTrailTests {
    @Test("the stream's tool frames decode with their step, beside the tool id in the title")
    func streamedToolFrames() async throws {
        var iterator = TurnEvents(byteStream(Data(toolFrames.utf8))).makeAsyncIterator()
        var progress: [TurnProgress] = []
        // The frames end without a terminal one, so the read ends on the error that says so.
        while let event = try? await iterator.next() {
            if case .progress(let update) = event {
                progress.append(update)
            }
        }
        #expect(progress.map(\.step) == [nil, "chat.turn.step.readPlan", nil])
        #expect(progress.map(\.title) == ["prompt_assembly", "get_training_plan", "get_activities"])
    }

    @Test("before anything is reported the turn is thinking")
    func startsThinking() {
        let trail = TurnTrail(progress: [], hasProse: false)
        #expect(trail.phase == .thinking)
        #expect(trail.currentKey == TurnTrail.Key.thinking)
        #expect(trail.steps.isEmpty)
    }

    @Test("while the prompt is assembled the question is being read; once it is left, thinking")
    func readingQuestion() {
        #expect(TurnTrail(progress: [stage("prompt_assembly", "started")], hasProse: false).phase == .readingQuestion)
        let left = [stage("prompt_assembly", "finished"), stage("dispatch", "started")]
        #expect(TurnTrail(progress: left, hasProse: false).phase == .thinking)
    }

    @Test("a running tool call names its step; once it ends the phase speaks again")
    func runningToolNamesItsStep() {
        let running = TurnTrail(
            progress: [tool("call-1", "InProgress", step: "chat.turn.step.readPlan")], hasProse: false)
        #expect(running.currentKey == "chat.turn.step.readPlan")
        #expect(running.steps == [TurnTrail.Step(id: "call-1", key: "chat.turn.step.readPlan", isDone: false)])

        let ended = TurnTrail(progress: [tool("call-1", "Completed", step: "chat.turn.step.readPlan")], hasProse: false)
        #expect(ended.currentKey == TurnTrail.Key.thinking)
        #expect(ended.steps.map(\.isDone) == [true])
    }

    @Test("a step key that is missing, outside the namespace or empty reads as looking things up")
    func unusableStepKeys() {
        #expect(TurnTrail.stepKey(nil) == TurnTrail.Key.lookingUp)
        #expect(TurnTrail.stepKey("get_training_plan") == TurnTrail.Key.lookingUp)
        #expect(TurnTrail.stepKey("chat.turn.step.") == TurnTrail.Key.lookingUp)
        #expect(TurnTrail.stepKey("chat.turn.step.readPlan") == "chat.turn.step.readPlan")
        #expect(TurnTrail(progress: [tool("call-1", "Pending")], hasProse: false).currentKey == TurnTrail.Key.lookingUp)
    }

    @Test("a call that never ran leaves the trail; a failed one is checked off")
    func notRunLeaves() {
        let trail = TurnTrail(
            progress: [tool("call-1", "NotRun"), tool("call-2", "Failed", step: "chat.turn.step.readHistory")],
            hasProse: false)
        #expect(trail.steps.map(\.id) == ["call-2"])
        #expect(trail.steps.map(\.isDone) == [true])
    }

    @Test("the newest running call names the line when several run")
    func newestRunningCall() {
        let trail = TurnTrail(
            progress: [
                tool("call-1", "InProgress", step: "chat.turn.step.readPlan"),
                tool("call-2", "InProgress", step: "chat.turn.step.readRecovery"),
            ],
            hasProse: false)
        #expect(trail.currentKey == "chat.turn.step.readRecovery")
    }

    @Test("the reply's first words make the turn write, unless a tool call still runs")
    func writing() {
        #expect(TurnTrail(progress: [stage("dispatch", "started")], hasProse: true).currentKey == TurnTrail.Key.writing)
        let busy = TurnTrail(progress: [tool("call-1", "InProgress", step: "chat.turn.step.readPlan")], hasProse: true)
        #expect(busy.currentKey == "chat.turn.step.readPlan")
    }

    @Test("the elapsed line waits ten seconds, then names the largest unit and the one under it")
    func elapsed() throws {
        let start = try instant("2026-11-28T10:00:00Z")
        #expect(TurnTrail.elapsed(since: start, now: start.addingTimeInterval(9)) == nil)
        #expect(TurnTrail.elapsed(since: start, now: start.addingTimeInterval(10)) == .seconds(10))
        #expect(TurnTrail.elapsed(since: start, now: start.addingTimeInterval(125)) == .minutes(2, seconds: 5))
        #expect(TurnTrail.elapsed(since: start, now: start.addingTimeInterval(3_725)) == .hours(1, minutes: 2))
    }

    @Test("the athlete is told they may leave after forty-five seconds")
    func safeToLeave() throws {
        let start = try instant("2026-11-28T10:00:00Z")
        #expect(!TurnTrail.isSafeToLeave(since: start, now: start.addingTimeInterval(44)))
        #expect(TurnTrail.isSafeToLeave(since: start, now: start.addingTimeInterval(45)))
    }
}
